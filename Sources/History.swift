import AppKit
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

typealias PasteType = NSPasteboard.PasteboardType

/// A snapshot owns the data, never a promise from another application's pasteboard.
struct Snapshot {
    var text: String?
    var extras: [PasteType: Data] = [:]
    var image: (type: PasteType, data: Data)?

    static func read(_ board: NSPasteboard, policy: CapturePolicy = CapturePolicy()) -> Snapshot? {
        guard policy.enabled else { return nil }
        guard let item = board.pasteboardItems?.first else { return nil }
        let types = Set(item.types)
        guard !types.contains(.fileURL) else { return nil }

        let string = item.string(forType: .string) ?? item.string(forType: .URL)
        let imageTypes = [GIFHandoff.gif, PasteType.png, PasteType("public.jpeg"), PasteType("public.heic"),
                          PasteType.tiff, PasteType("org.webmproject.webp")]
        // Some browsers include an image URL when copying an image.
        if string?.isEmpty != false || string == item.string(forType: .URL) {
            for type in imageTypes where types.contains(type) {
                guard policy.images else { return nil }
                if let bytes = item.data(forType: type), !bytes.isEmpty {
                    if type == GIFHandoff.gif {
                        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
                              CGImageSourceGetType(source) as String? == UTType.gif.identifier else { continue }
                    }
                    return Snapshot(image: (type, bytes))
                }
            }
        }
        guard policy.text || policy.links else { return nil }
        var formats = [PasteType: Data]()
        for type: PasteType in [.rtf, .html, .URL, .init("public.url-name")] where types.contains(type) {
            formats[type] = item.data(forType: type)
        }
        let plain = string ?? formats[.rtf].flatMap { NSAttributedString(rtf: $0, documentAttributes: nil)?.string }
        guard let plain, !plain.isEmpty else { return nil }
        return Snapshot(text: plain, extras: formats)
    }

    @discardableResult
    func write(_ board: NSPasteboard, plain: Bool) -> Bool {
        let item = NSPasteboardItem()
        if let text {
            guard item.setString(text, forType: .string) else { return false }
            if !plain {
                for (type, bytes) in extras { item.setData(bytes, forType: type) }
            }
        } else if let image {
            guard item.setData(image.data, forType: image.type) else { return false }
        } else { return false }
        board.clearContents()
        return board.writeObjects([item])
    }
}

final class Entry {
    let data: Snapshot
    let transient: Bool
    let key: SHA256.Digest
    fileprivate var sequence = 0
    let thumbnail: CGImage?
    let isLink: Bool
    let preview: String
    let details: String
    let copiedAt: Date

    init?(_ data: Snapshot, copiedAt: Date = Date(), transient: Bool = false) {
        self.transient = transient
        self.data = data
        self.copiedAt = copiedAt
        if let text = data.text, !text.isEmpty {
            key = SHA256.hash(data: Data(text.utf8))
            thumbnail = nil
            isLink = text.prefix(8).lowercased().hasPrefix("https://") || text.prefix(7).lowercased() == "http://"
            // Bound layout work for collapsed cards, even for multi-megabyte copies.
            let prefix = String(text.prefix(1025))
            preview = prefix.count > 1024 ? String(prefix.prefix(1024)) + "…" : prefix
            if isLink, let host = URLComponents(string: preview)?.host, !host.isEmpty {
                details = host
            } else {
                let count = text.count
                details = count == 1 ? "1 character" : "\(count) characters"
            }
        } else if let image = data.image,
                  let source = CGImageSourceCreateWithData(image.data as CFData, nil),
                  let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: 640
                  ] as CFDictionary) {
            key = SHA256.hash(data: image.data)
            thumbnail = thumb
            isLink = false
            preview = ""
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            if let w = properties?[kCGImagePropertyPixelWidth] as? Int,
               let h = properties?[kCGImagePropertyPixelHeight] as? Int {
                details = "\(w) × \(h)"
            } else {
                details = "Image"
            }
        } else { return nil }
    }

    func age(at now: Date = Date()) -> String {
        let elapsed = max(0, Int(now.timeIntervalSince(copiedAt)))
        if elapsed < 60 { return "Just now" }
        if elapsed < 3600 { return "\(elapsed / 60) min ago" }
        if elapsed < 86400 { return "\(elapsed / 3600) hr ago" }
        return "\(elapsed / 86400) d ago"
    }
}

enum ClipFilter: String, CaseIterable {
    case all = "All"
    case text = "Text"
    case links = "Links"
    case images = "Images"

    func accepts(_ entry: Entry) -> Bool {
        switch self {
        case .all: return true
        case .text: return entry.data.text != nil && !entry.isLink
        case .links: return entry.isLink
        case .images: return entry.thumbnail != nil
        }
    }
}

final class History {
    private(set) var entries: [Entry] = []
    var changed: (() -> Void)?
    private let worker = DispatchQueue(label: "clip.prepare", qos: .userInitiated)
    private let board: NSPasteboard
    let gifHandoff = GIFHandoff()
    private(set) var limit = 100
    private var policy = CapturePolicy()
    private var serial = 0
    private var generation = 0
    private var lastChange = -1
    private var timer: Timer?

    init(board: NSPasteboard = .general) {
        self.board = board
        lastChange = board.changeCount
    }

    func configure(_ preferences: ClipPreferences) {
        if policy != preferences.capture {
            generation += 1
            // Never backfill a disabled interval after capture is turned back on.
            lastChange = board.changeCount
            policy = preferences.capture
        }
        limit = max(1, min(500, preferences.limit))
        if entries.count > limit {
            entries.removeLast(entries.count - limit)
            changed?()
        }
    }

    func start() {
        // Quitting and relaunching starts a new session, even if the OS still holds a copy.
        lastChange = board.changeCount
        let poll = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.capture() }
        poll.tolerance = 0.015
        RunLoop.main.add(poll, forMode: .common)
        timer = poll
    }

    func capture() {
        let count = board.changeCount
        guard count != lastChange else { return }
        lastChange = count
        guard policy.enabled else { return }
        let epoch = generation
        let copiedAt = Date()
        guard let data = Snapshot.read(board, policy: policy), board.changeCount == count else { return }
        serial += 1
        let order = serial
        // Immediate text copies must already be selectable on the very next hotkey event.
        if let text = data.text, text.utf8.count <= 32_768 {
            if let entry = Entry(data, copiedAt: copiedAt), policy.includes(entry) { accept(entry, order: order) }
            return
        }
        worker.async {
            autoreleasepool {
                guard let entry = Entry(data, copiedAt: copiedAt) else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == epoch, self.policy.includes(entry) else { return }
                    self.accept(entry, order: order)
                }
            }
        }
    }

    func insert(_ entry: Entry) {
        serial += 1
        accept(entry, order: serial)
    }

    // A large image may finish preparing after a more recent text copy or paste.
    private func accept(_ entry: Entry, order: Int) {
        if let old = entries.firstIndex(where: { $0.key == entry.key && ($0.data.text == nil) == (entry.data.text == nil) }) {
            guard entries[old].sequence < order else { return }
            entries.remove(at: old)
        }
        entry.sequence = order
        let position = entries.firstIndex { $0.sequence < order } ?? entries.endIndex
        guard position < limit else { return }
        entries.insert(entry, at: position)
        if entries.count > limit { entries.removeLast() }
        changed?()
    }

    func remove(_ entry: Entry) {
        entries.removeAll { $0 === entry }
        changed?()
    }

    func clear() {
        generation += 1
        entries.removeAll()
        changed?()
    }

    func select(_ entry: Entry, plain: Bool, destinationID: String? = nil) -> Bool {
        if let image = entry.data.image, image.type == GIFHandoff.gif,
           GIFHandoff.acceptsFiles(destinationID) {
            guard gifHandoff.write(image.data, to: board) else { return false }
        } else {
            guard entry.data.write(board, plain: plain) else { return false }
        }
        lastChange = board.changeCount
        // Keep the original rich version, including after a one-off plain paste.
        if !entry.transient { insert(entry) }
        return true
    }

    func search(_ query: String, scope: ClipFilter = .all) -> [Entry] {
        if query.isEmpty && scope == .all { return entries }
        return entries.filter { entry in
            scope.accepts(entry) && (query.isEmpty || entry.data.text?.localizedCaseInsensitiveContains(query) == true)
        }
    }
}
