import AppKit

class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

private final class PreviewText: NSTextView {
    // Let the card receive clicks while the enclosing scroll view handles the wheel.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class PreviewScroll: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        let visible = documentVisibleRect
        let atTop = visible.minY <= 0 && event.scrollingDeltaY > 0
        let atBottom = visible.maxY >= (documentView?.bounds.maxY ?? 0) - 1 && event.scrollingDeltaY < 0
        if atTop || atBottom {
            enclosingScrollView?.scrollWheel(with: event)
        } else {
            super.scrollWheel(with: event)
        }
    }
}

final class Card: FlippedView {
    private static let line: CGFloat = 19
    private static let font = NSFont.systemFont(ofSize: 14)
    private static let style: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = line
        style.maximumLineHeight = line
        style.lineBreakMode = .byWordWrapping
        return style
    }()

    let entry: Entry
    var selected = false {
        didSet {
            guard selected != oldValue else { return }
            needsDisplay = true
            if let text = inner?.documentView as? NSTextView { text.textColor = foreground }
        }
    }
    private var inner: NSScrollView?
    private var lines = 1
    private var image: NSImage?
    private var expanded = false
    private(set) var totalPreviewLines = 0
    var canExpand: Bool { totalPreviewLines > 4 }
    var scrollable: Bool { inner != nil }
    var visibleLines: Int { lines }
    var isExpanded: Bool { expanded }
    private var textX: CGFloat { entry.isLink ? 38 : 13 }
    private var textWidth: CGFloat { bounds.width - textX - 13 }
    private var textRect: NSRect {
        NSRect(x: textX, y: 11, width: textWidth, height: CGFloat(lines) * Self.line)
    }
    private var dark: Bool { effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
    private var foreground: NSColor {
        if selected { return .white }
        if entry.isLink {
            return dark ? NSColor(srgbRed: 0.54, green: 0.76, blue: 1, alpha: 1) : .systemBlue
        }
        return .labelColor
    }

    init(entry: Entry, width: CGFloat) {
        self.entry = entry
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 1))
        if let thumb = entry.thumbnail {
            let size = NSSize(width: thumb.width, height: thumb.height)
            image = NSImage(cgImage: thumb, size: size)
            setFrameSize(NSSize(width: width, height: 138))
            setAccessibilityLabel("Copied image")
        } else {
            measure()
            setAccessibilityLabel(entry.preview)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func attributes() -> [NSAttributedString.Key: Any] {
        [.font: Self.font, .paragraphStyle: Self.style, .foregroundColor: foreground]
    }

    private func measure() {
        // Only distinguish 1...10 lines and overflow. Never measure all the copied text here.
        let size = NSSize(width: textWidth, height: 12 * Self.line)
        let rect = (entry.preview as NSString).boundingRect(with: size, options: .usesLineFragmentOrigin,
                                                           attributes: attributes())
        totalPreviewLines = min(11, max(1, Int(ceil(rect.height / Self.line))))
        if entry.preview.count >= 1024 { totalPreviewLines = 11 }
        resize()
    }

    private func resize() {
        lines = min(expanded ? 10 : 4, totalPreviewLines)
        setFrameSize(NSSize(width: bounds.width, height: CGFloat(lines) * Self.line + 22))
        needsDisplay = true
    }

    func expand(_ value: Bool) {
        guard canExpand, expanded != value else { return }
        expanded = value
        inner?.removeFromSuperview()
        inner = nil
        resize()
        guard expanded, totalPreviewLines > 10, let string = entry.data.text else { return }

        let scroll = PreviewScroll(frame: textRect)
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.scrollerKnobStyle = .light
        let text = PreviewText(frame: NSRect(origin: .zero, size: scroll.contentSize))
        text.isEditable = false
        text.isSelectable = false
        text.isRichText = false
        text.drawsBackground = false
        text.textContainerInset = .zero
        text.textContainer?.lineFragmentPadding = 0
        text.textContainer?.widthTracksTextView = true
        text.isHorizontallyResizable = false
        text.isVerticallyResizable = true
        text.autoresizingMask = [.width]
        text.minSize = scroll.contentSize
        text.maxSize = NSSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude)
        text.layoutManager?.allowsNonContiguousLayout = true
        text.textStorage?.setAttributedString(NSAttributedString(string: string, attributes: attributes()))
        scroll.documentView = text
        addSubview(scroll)
        inner = scroll
        text.scrollToBeginningOfDocument(nil)
    }

    func scrollText(down: Bool) {
        guard let inner else { return }
        let delta = (down ? 1 : -1) * Self.line * 8
        let clip = inner.contentView
        var next = clip.bounds
        next.origin.y += delta
        clip.scroll(to: clip.constrainBoundsRect(next).origin)
        inner.reflectScrolledClipView(clip)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        let blue = NSColor(srgbRed: 0.035, green: 0.36, blue: 0.90, alpha: 1)
        let base = dark ? NSColor(white: 1, alpha: 0.082) : NSColor(white: 1, alpha: 0.88)
        (selected ? blue : base).setFill()
        path.fill()
        if let image {
            let box = bounds.insetBy(dx: 7, dy: 7)
            let scale = min(box.width / image.size.width, box.height / image.size.height)
            let w = image.size.width * scale
            let h = image.size.height * scale
            let rect = NSRect(x: box.midX - w/2, y: box.midY - h/2, width: w, height: h)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).addClip()
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                       hints: [.interpolation: NSImageInterpolation.high])
            NSGraphicsContext.restoreGraphicsState()
        } else {
            if entry.isLink {
                let icon = NSImage(systemSymbolName: "link", accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(paletteColors: [foreground]))
                icon?.draw(in: NSRect(x: 12, y: 12, width: 18, height: 17), from: .zero,
                           operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            if inner == nil {
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(rect: textRect).addClip()
                let text = NSAttributedString(string: entry.preview, attributes: attributes())
                text.draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
                NSGraphicsContext.restoreGraphicsState()
            }
        }
        (dark || selected ? NSColor.white : NSColor.black).withAlphaComponent(dark ? 0.13 : 0.10).setStroke()
        path.lineWidth = 1
        path.stroke()
    }
}
