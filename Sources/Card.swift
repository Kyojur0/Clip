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

final class SelectionView: FlippedView {
    var accent = ClipAccent.blue { didSet { needsDisplay = true } }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 9, yRadius: 9)
        NSColor.labelColor.withAlphaComponent(0.09).setFill()
        outline.fill()
        NSColor.labelColor.withAlphaComponent(0.045).setStroke()
        outline.stroke()
        accent.tint(dark: dark).setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 9, width: 3, height: max(0, bounds.height - 18)),
                     xRadius: 1.5, yRadius: 1.5).fill()
    }
}

final class Card: FlippedView {
    let pointSize: Int
    var accent: ClipAccent { didSet { updateColors() } }
    private let font: NSFont
    private let style: NSParagraphStyle
    private let line: CGFloat

    let entry: Entry
    let compact: Bool
    private let singleLine: String
    private var collapsedLines: Int { compact ? 1 : 4 }
    private var inset: CGFloat { compact ? 15 : 17 }
    private(set) var shortcut: Int?

    func showShortcut(_ number: Int?) {
        guard shortcut != number else { return }
        shortcut = number
        enter.isHidden = gallery || selectionOrder != nil || !selected || number != nil
        setAccessibilityHelp(number.map { "Press Command-\($0) to paste" })
        needsDisplay = true
    }
    private let icon = NSImageView()
    private let enter = NSImageView()
    private let animation = LayoutMotion()
    private(set) var gallery = false
    func layoutImage(gallery: Bool, width: CGFloat) {
        guard image != nil, self.gallery != gallery || frame.width != width else { return }
        self.gallery = gallery
        setFrameSize(NSSize(width: width, height: frame.height))
        icon.isHidden = gallery || selectionOrder != nil
        resize()
    }
    private var progress: CGFloat = 0
    private var inner: NSScrollView?
    private var image: NSImage?
    private(set) var isExpanded = false
    private(set) var totalPreviewLines = 0
    var canExpand: Bool { image != nil || totalPreviewLines > collapsedLines }
    var scrollable: Bool { inner != nil }
    var visibleLines: Int { min(isExpanded ? 10 : collapsedLines, totalPreviewLines) }
    var selected = false {
        didSet {
            guard oldValue != selected else { return }
            enter.isHidden = gallery || selectionOrder != nil || !selected || shortcut != nil
            updateColors()
        }
    }
    var selectionOrder: Int? {
        didSet {
            icon.isHidden = gallery || selectionOrder != nil
            enter.isHidden = gallery || selectionOrder != nil || !selected || shortcut != nil
            needsDisplay = true
        }
    }
    var transformRect: NSRect {
        NSRect(x: bounds.width - 87, y: bounds.midY - 17, width: 32, height: 34)
    }
    private var textWidth: CGFloat { max(1, bounds.width - (entry.data.text == nil ? 106 : 135)) }
    private var textRect: NSRect { NSRect(x: 44, y: inset, width: textWidth, height: bounds.height - 2 * inset) }
    private var dark: Bool { effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
    private var foreground: NSColor { entry.isLink ? accent.tint(dark: dark) : .labelColor }

    init(entry: Entry, width: CGFloat, compact: Bool = false, pointSize: Int = 16, accent: ClipAccent = .blue) {
        self.pointSize = pointSize
        self.accent = accent
        font = NSFont.systemFont(ofSize: CGFloat(pointSize))
        let paragraph = NSMutableParagraphStyle()
        let spacing = ceil(CGFloat(pointSize) * 1.375)
        paragraph.minimumLineHeight = spacing
        paragraph.maximumLineHeight = spacing
        paragraph.lineBreakMode = .byWordWrapping
        line = spacing
        style = paragraph
        self.entry = entry
        self.compact = compact
        singleLine = compact ? entry.preview.split(whereSeparator: \.isNewline).joined(separator: " ") : entry.preview
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 42))
        clipsToBounds = true
        let name = entry.thumbnail != nil ? "photo" : entry.isLink ? "link" : "text.alignleft"
        icon.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        enter.image = NSImage(systemSymbolName: "return", accessibilityDescription: nil)
        for view in [icon, enter] {
            view.imageScaling = .scaleProportionallyUpOrDown
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        enter.wantsLayer = true
        enter.isHidden = true
        if let thumb = entry.thumbnail {
            image = NSImage(cgImage: thumb, size: NSSize(width: thumb.width, height: thumb.height))
            setAccessibilityLabel("Copied image, " + entry.details)
        } else {
            measure()
            setAccessibilityLabel(entry.preview)
        }
        updateColors()
        resize()
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    func updateColors() {
        let secondary = dark ? NSColor(srgbRed: 0.68, green: 0.68, blue: 0.73, alpha: 1)
                             : NSColor(white: 0.34, alpha: 1)
        icon.contentTintColor = selected || entry.isLink ? accent.tint(dark: dark) : secondary
        enter.contentTintColor = secondary
        inner?.scrollerKnobStyle = dark ? .light : .dark
        needsDisplay = true
    }

    func showReturnKey(_ motion: Motion) { motion.reveal(enter) }

    private func attributes() -> [NSAttributedString.Key: Any] {
        [.font: font, .paragraphStyle: style, .foregroundColor: foreground]
    }

    private func measure() {
        let size = NSSize(width: textWidth, height: 12 * line)
        let rect = (entry.preview as NSString).boundingRect(with: size, options: .usesLineFragmentOrigin,
                                                           attributes: attributes())
        totalPreviewLines = min(11, max(1, Int(ceil(rect.height / line))))
        if entry.preview.count >= 1024 { totalPreviewLines = 11 }
    }

    private func imageSize(_ image: NSImage) -> NSSize {
        let start = min(textWidth, compact ? 124 : 168)
        let width = start + (textWidth - start) * progress
        let limit: CGFloat = compact ? 70 : 96
        let height = limit + (206 - limit) * progress
        let scale = min(width / image.size.width, height / image.size.height, 1)
        return NSSize(width: round(image.size.width * scale), height: round(image.size.height * scale))
    }

    private func resize() {
        if gallery {
            setFrameSize(NSSize(width: bounds.width, height: round(bounds.width * 0.61)))
            enter.isHidden = true
            needsDisplay = true
            return
        }
        let low = CGFloat(min(collapsedLines, totalPreviewLines))
        let high = CGFloat(min(10, totalPreviewLines))
        let height = image.map { imageSize($0).height } ?? ((low + (high - low) * progress) * line)
        setFrameSize(NSSize(width: bounds.width, height: max(compact ? 52 : 56, round(height) + 2 * inset)))
        icon.frame = NSRect(x: 14, y: floor(bounds.midY - 9), width: 18, height: 18)
        enter.frame = NSRect(x: bounds.width - 33, y: floor(bounds.midY - 8), width: 16, height: 16)
        needsDisplay = true
    }

    func expand(_ value: Bool, duration: Double = 0, layout: @escaping () -> Void = {}) {
        guard canExpand, value != isExpanded || animation.active else { return }
        isExpanded = value
        inner?.removeFromSuperview()
        inner = nil
        let start = progress
        let end: CGFloat = value ? 1 : 0
        animation.run(in: self, for: duration * Double(abs(end - start))) { [weak self] fraction in
            guard let self else { return }
            self.progress = start + (end - start) * fraction
            self.resize()
            if fraction == 1 && value { self.installScrollableText() }
            layout()
        }
    }

    func settle() {
        if isExpanded || animation.active { expand(false) }
    }

    private func installScrollableText() {
        guard totalPreviewLines > 10, let string = entry.data.text else { return }
        let scroll = PreviewScroll(frame: textRect)
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.scrollerKnobStyle = dark ? .light : .dark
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
        let delta = (down ? 1 : -1) * line * 8
        let clip = inner.contentView
        var next = clip.bounds
        next.origin.y += delta
        clip.scroll(to: clip.constrainBoundsRect(next).origin)
        inner.reflectScrolledClipView(clip)
    }

    private func drawShortcut(_ number: Int) {
        let badge = NSRect(x: bounds.width - 51, y: floor(bounds.midY - 12), width: 36, height: 24)
        let path = NSBezierPath(roundedRect: badge, xRadius: 5, yRadius: 5)
        let tint = selected ? accent.tint(dark: dark) : NSColor.labelColor
        tint.withAlphaComponent(selected ? 0.10 : 0.04).setFill()
        path.fill()
        tint.withAlphaComponent(selected ? 0.24 : 0.11).setStroke()
        path.stroke()
        let label = NSAttributedString(string: "⌘\(number)", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular),
            .foregroundColor: selected ? tint : NSColor.labelColor.withAlphaComponent(0.8)
        ])
        let size = label.size()
        label.draw(at: NSPoint(x: round(badge.midX - size.width / 2), y: round(badge.midY - size.height / 2)))
    }

    private func drawGallery(_ image: NSImage) {
        NSGraphicsContext.saveGraphicsState()
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx:1,dy:1), xRadius:11, yRadius:11)
        edge.addClip()
        let scale = max(bounds.width/image.size.width, bounds.height/image.size.height) * (1 + 0.1 * progress)
        let size = NSSize(width:image.size.width*scale, height:image.size.height*scale)
        let rect = NSRect(x:bounds.midX-size.width/2,y:bounds.midY-size.height/2,width:size.width,height:size.height)
        image.draw(in:rect,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high])
        NSGradient(starting:.clear,ending:NSColor.black.withAlphaComponent(0.78))?.draw(
            in:NSRect(x:0,y:bounds.height-44,width:bounds.width,height:44),angle:90)
        let attrs: [NSAttributedString.Key:Any] = [.foregroundColor:NSColor.white,.font:NSFont.systemFont(ofSize:12,weight:.medium)]
        (entry.details as NSString).draw(at:NSPoint(x:11,y:bounds.height-26),withAttributes:attrs)
        let badge = selectionOrder.map { $0 == 0 ? "○" : String($0) } ?? shortcut.map { "⌘"+String($0) }
        if let badge {
            let box = NSRect(x:bounds.width-45,y:8,width:36,height:23)
            NSColor.black.withAlphaComponent(0.65).setFill()
            NSBezierPath(roundedRect:box,xRadius:7,yRadius:7).fill()
            let text = NSAttributedString(string:badge,attributes:attrs)
            text.draw(at:NSPoint(x:box.midX-text.size().width/2,y:box.midY-text.size().height/2))
        }
        NSGraphicsContext.restoreGraphicsState()
        if selected || (selectionOrder ?? 0)>0 {
            accent.tint(dark:dark).setStroke()
            edge.lineWidth = 2
            edge.stroke()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        if gallery, let image { drawGallery(image); return }
        NSColor.labelColor.withAlphaComponent(dark ? 0.055 : 0.05).setFill()
        NSBezierPath(roundedRect:bounds,xRadius:11,yRadius:11).fill()
        if let n = selectionOrder {
            let tint = accent.tint(dark: dark)
            let path = NSBezierPath(ovalIn: NSRect(x:10,y:bounds.midY-12,width:24,height:24))
            if n > 0 {
                tint.withAlphaComponent(0.13).setFill()
                NSBezierPath(roundedRect: bounds, xRadius:9,yRadius:9).fill()
                tint.setFill()
                path.fill()
                let value = NSAttributedString(string:String(n), attributes:[
                    .font:NSFont.systemFont(ofSize:n > 99 ? 10 : 12, weight:.semibold),
                    .foregroundColor: dark ? NSColor.black : NSColor.white])
                value.draw(at:NSPoint(x:22-value.size().width/2,y:bounds.midY-value.size().height/2))
            } else {
                NSColor.secondaryLabelColor.setStroke()
                path.stroke()
            }
        } else {
            if let shortcut { drawShortcut(shortcut) }
            if entry.data.text != nil {
                let aa = NSAttributedString(string:"Aa",attributes:[.font:NSFont.systemFont(ofSize:13),
                    .foregroundColor: selected ? accent.tint(dark:dark) : NSColor.secondaryLabelColor])
                aa.draw(at:NSPoint(x:transformRect.midX-aa.size().width/2,y:bounds.midY-aa.size().height/2))
            }
        }
        if let image {
            let size = imageSize(image)
            let rect = NSRect(x: 44, y: round(bounds.midY - size.height/2), width: size.width, height: size.height)
            let clip = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
            NSGraphicsContext.saveGraphicsState()
            clip.addClip()
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                       hints: [.interpolation: NSImageInterpolation.high])
            NSColor.white.withAlphaComponent(0.16).setStroke()
            clip.stroke()
            NSGraphicsContext.restoreGraphicsState()
        } else if inner == nil {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: textRect).addClip()
            let text = NSAttributedString(string: progress == 0 ? singleLine : entry.preview, attributes: attributes())
            var rect = textRect
            if animation.active { rect.size.height = 10 * line }
            text.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
