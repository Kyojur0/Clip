import AppKit
import UniformTypeIdentifiers

/// Discord can rasterize clipboard images. Hand it a single file URL as Finder
/// does, so the upload gets the original GIF stream and extension.
final class GIFHandoff {
    static let gif = PasteType(UTType.gif.identifier)
    private var outstanding = Set<URL>()

    static func prefersLink(_ bundleID: String?) -> Bool {
        bundleID?.lowercased() == "com.openai.codex"
    }

    static func acceptsFiles(_ bundleID: String?) -> Bool {
        if prefersLink(bundleID) { return true }
        switch bundleID?.lowercased() {
        case "com.hnc.discord", "com.hnc.discordptb", "com.hnc.discordcanary": return true
        default: return false
        }
    }

    func write(_ data: Data, to board: NSPasteboard) -> Bool {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent("Clip-GIF-" + UUID().uuidString, isDirectory: true)
        let file = directory.appendingPathComponent("Clip.gif")
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            outstanding.insert(directory)
            try data.write(to: file, options: .withoutOverwriting)
            board.clearContents()
            guard board.writeObjects([file as NSURL]) else {
                remove(directory)
                return false
            }
            // Discord may read the attachment after a later copy. Leave time for
            // that handoff, but do not keep a persistent library of downloads.
            DispatchQueue.main.asyncAfter(deadline: .now() + 600) { [weak self] in self?.remove(directory) }
            return true
        } catch {
            remove(directory)
            return false
        }
    }

    private func remove(_ directory: URL) {
        guard outstanding.contains(directory) else { return }
        do {
            try FileManager.default.removeItem(at: directory)
            outstanding.remove(directory)
        } catch {
            if !FileManager.default.fileExists(atPath: directory.path) { outstanding.remove(directory) }
        }
    }

    func cleanUp() {
        for directory in outstanding { remove(directory) }
    }

    deinit { cleanUp() }
}
