import AppKit

enum TextConversion: String, CaseIterable {
    case upper = "UPPERCASE"
    case lower = "lowercase"
    case title = "Title Case"
    case plain = "Plain text"

    func convert(_ text: String) -> String {
        switch self {
        case .upper: return text.uppercased()
        case .lower: return text.lowercased()
        case .title: return text.capitalized
        case .plain: return text
        }
    }
}

enum ClipJoin: Int, CaseIterable {
    case line, space, comma
    var separator: String { ["\n", " ", ", "][rawValue] }

    // A single rich document preserves ordering in editors that only read the
    // first pasteboard item. Also offer real text to plain-text destinations.
    func compose(_ entries: [Entry], plain: Bool) -> Entry? {
        guard let first = entries.first else { return nil }
        if entries.count == 1 { return first }
        let result = NSMutableAttributedString()
        let images = entries.contains { $0.data.image != nil }
        let strings = entries.compactMap { $0.data.text }
        let fallback = strings.joined(separator: separator)
        for (i, entry) in entries.enumerated() {
            if i > 0 { result.append(NSAttributedString(string: separator)) }
            if let image = entry.data.image {
                let attachment = NSTextAttachment(data: image.data, ofType: image.type.rawValue)
                result.append(NSAttributedString(attachment: attachment))
            } else if !plain, let data = entry.data.extras[.rtf],
                let rich = NSAttributedString(rtf: data, documentAttributes: nil)
            {
                result.append(rich)
            } else {
                result.append(NSAttributedString(string: entry.data.text ?? ""))
            }
        }
        var snapshot = Snapshot(text: fallback.isEmpty ? result.string : fallback)
        let range = NSRange(location: 0, length: result.length)
        if images {
            guard let data = result.rtfd(from: range, documentAttributes: [:]) else { return nil }
            snapshot.extras[.rtfd] = data
        } else if !plain {
            snapshot.extras[.rtf] = result.rtf(from: range, documentAttributes: [:])
        }
        return Entry(snapshot, transient: true)
    }
}

final class TransformSheet: FlippedView {
    let source: Entry
    private let panel = FlippedView()
    private let tint: NSColor
    private var options = [NSButton]()
    private var index = 2
    var finish: ((Entry?) -> Void)?

    init(frame: NSRect, entry: Entry, tint: NSColor, dark: Bool, paste: Bool) {
        self.source = entry
        self.tint = tint
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.45).cgColor
        panel.frame = NSRect(x: 0, y: bounds.height - 316, width: bounds.width, height: 316)
        panel.wantsLayer = true
        panel.layer?.cornerRadius = 17
        panel.layer?.backgroundColor = NSColor(white: dark ? 0.14 : 0.985, alpha: 1).cgColor
        addSubview(panel)
        let title = NSTextField(labelWithString: paste ? "Paste as" : "Copy as")
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.frame = NSRect(x: 24, y: 18, width: 200, height: 24)
        panel.addSubview(title)
        let close = NSButton(
            image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Cancel")!,
            target: self, action: #selector(cancel))
        close.isBordered = false
        close.frame = NSRect(x: bounds.width - 56, y: 11, width: 36, height: 36)
        panel.addSubview(close)
        for (i, mode) in TextConversion.allCases.enumerated() {
            let b = NSButton(title: "", target: self, action: #selector(highlightOption(_:)))
            b.frame = NSRect(x: 18, y: 55 + i * 49, width: Int(bounds.width) - 36, height: 45)
            b.tag = i
            b.isBordered = false
            b.wantsLayer = true
            b.layer?.cornerRadius = 9
            let name = NSTextField(labelWithString: mode.rawValue)
            name.frame = NSRect(x: 10, y: 12, width: 100, height: 20)
            name.font = .systemFont(ofSize: 13, weight: .medium)
            let sample = NSTextField(
                labelWithString: mode.convert(entry.preview).replacingOccurrences(of: "\n", with: " "))
            sample.lineBreakMode = .byTruncatingTail
            sample.textColor = .secondaryLabelColor
            sample.frame = NSRect(x: 120, y: 12, width: b.bounds.width - 130, height: 20)
            b.addSubview(name)
            b.addSubview(sample)
            b.setAccessibilityLabel(mode.rawValue + " " + sample.stringValue)
            panel.addSubview(b)
            options.append(b)
        }
        let apply = NSButton(title: paste ? "Paste" : "Copy", target: self, action: #selector(commit))
        apply.frame = NSRect(x: 18, y: 257, width: bounds.width - 36, height: 39)
        apply.wantsLayer = true
        apply.layer?.backgroundColor = tint.cgColor
        apply.layer?.cornerRadius = 9
        apply.isBordered = false
        apply.contentTintColor = dark ? .black : .white
        panel.addSubview(apply)
        highlightOption(options[index])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? {
        var v = super.hitTest(point)
        while let child = v, child !== self, !(child is NSButton) { v = child.superview }
        return v
    }
    override func mouseDown(with event: NSEvent) {
        if !panel.frame.contains(convert(event.locationInWindow, from: nil)) { cancel() }
    }
    @objc private func highlightOption(_ sender: NSButton) {
        index = sender.tag
        for b in options {
            b.layer?.backgroundColor = tint.withAlphaComponent(b === sender ? 0.17 : 0).cgColor
            b.setAccessibilityValue(b === sender ? "Selected" : "")
        }
    }
    @objc private func cancel() { finish?(nil) }
    @objc private func commit() {
        guard let text = source.data.text else { return }
        let converted = TextConversion.allCases[index].convert(text)
        finish?(Entry(Snapshot(text: converted), transient: true))
    }
    func handle(_ key: UInt16) {
        switch key {
        case 53: cancel()
        case 125, 126: highlightOption(options[(index + (key == 125 ? 1 : 3)) % 4])
        case 36, 76: commit()
        default: break
        }
    }
}
