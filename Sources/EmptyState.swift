import AppKit
import QuartzCore

/// Empty results are distinct from an empty history. Never put the user's
/// query or any clipboard content into the illustration or its description.
enum EmptyState: Equatable {
    case history, text, links, images, noMatches

    init(scope: ClipFilter, hasQuery: Bool) {
        if hasQuery { self = .noMatches; return }
        switch scope {
        case .all: self = .history
        case .text: self = .text
        case .links: self = .links
        case .images: self = .images
        }
    }

    var title: String {
        switch self {
        case .history: return "Nothing copied yet"
        case .text: return "No text yet"
        case .links: return "No links yet"
        case .images: return "No images yet"
        case .noMatches: return "No matches"
        }
    }

    var message: String {
        switch self {
        case .history: return "Copy text, a link or an image with ⌘ C\nand it’ll appear here."
        case .text: return "Copy a few words with ⌘ C\nand they’ll appear here."
        case .links: return "Copy a web address with ⌘ C\nand it’ll appear here."
        case .images: return "Copy an image or screenshot\nto see it here."
        case .noMatches: return "Try another search or choose All."
        }
    }

    var symbol: String? {
        switch self {
        case .history: return nil
        case .text: return "text.alignleft"
        case .links: return "link"
        case .images: return "photo"
        case .noMatches: return "magnifyingglass"
        }
    }
}

final class EmptyStateView: FlippedView {
    private let artwork = ClipboardIllustration()
    private let heading = NSTextField(labelWithString: "")
    private let caption = NSTextField(wrappingLabelWithString: "")
    private(set) var state = EmptyState.history

    override init(frame: NSRect) {
        super.init(frame: frame)
        artwork.wantsLayer = true
        artwork.setAccessibilityElement(false)
        addSubview(artwork)
        heading.font = .systemFont(ofSize: 19, weight: .semibold)
        heading.wantsLayer = true
        caption.font = .systemFont(ofSize: 14)
        for field in [heading, caption] {
            field.alignment = .center
            field.isSelectable = false
            addSubview(field)
        }
        updateText()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        // Reserve the same two caption lines for every state so the artwork
        // stays in place even for a one-line search message.
        let height = min(158, max(0, bounds.height - 98))
        let y = floor(max(0, (bounds.height - height - 89) / 2))
        artwork.frame = NSRect(x: 0, y: y, width: bounds.width, height: height)
        artwork.isHidden = height < 50
        heading.frame = NSRect(x: 10, y: y + height + 10, width: bounds.width - 20, height: 26)
        caption.frame = NSRect(x: 12, y: heading.frame.maxY + 6, width: bounds.width - 24, height: 52)
    }

    func updateColors(_ muted: NSColor) {
        caption.textColor = muted
        artwork.needsDisplay = true
    }

    private func updateText() {
        heading.stringValue = state.title
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.minimumLineHeight = 22
        let message = NSMutableAttributedString(string: state.message, attributes: [
            .font: NSFont.systemFont(ofSize: 14), .paragraphStyle: style
        ])
        let key = (state.message as NSString).range(of: "⌘ C")
        if key.location != NSNotFound {
            message.addAttributes([.backgroundColor: NSColor.labelColor.withAlphaComponent(0.09),
                                   .font: NSFont.systemFont(ofSize: 13, weight: .medium)], range: key)
        }
        caption.attributedStringValue = message
        artwork.state = state
    }

    func display(_ next: EmptyState?, motion: Motion) {
        let wasHidden = isHidden
        isHidden = next == nil
        guard let next else {
            artwork.reset()
            return
        }
        guard state != next || wasHidden else { return }
        state = next
        updateText()
        if window?.isVisible == true && motion.factor > 0 {
            motion.reveal(heading)
            artwork.appear(duration: 0.325 * motion.factor)
        }
    }

    func resetMotion() { artwork.reset() }

    func hover(_ inside: Bool, motion: Motion) {
        if !isHidden { artwork.spread(inside, duration: motion.preview) }
    }
}

/// Small, resolution-independent AppKit illustration. Coordinates use a
/// 218-by-158 point canvas with a top-left origin.
private final class ClipboardIllustration: FlippedView {
    var state = EmptyState.history { didSet { needsDisplay = true } }
    private let animation = LayoutMotion()
    private var amount: CGFloat = 0
    private var hovering = false

    func reset() {
        animation.stop()
        hovering = false
        amount = 0
        layer?.removeAnimation(forKey: "clip.illustration")
        needsDisplay = true
    }

    func appear(duration: Double) {
        let pop = CAKeyframeAnimation(keyPath: "transform.scale")
        pop.values = [0.92, 1.015, 1]
        pop.keyTimes = [0, 0.78, 1]
        pop.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        pop.duration = duration
        layer?.add(pop, forKey: "clip.illustration")
    }

    func spread(_ value: Bool, duration: Double) {
        guard hovering != value else { return }
        hovering = value
        let start = amount
        let target: CGFloat = value ? 1 : 0
        animation.run(in: self, for: duration) { [weak self] t in
            self?.amount = start + (target - start) * t
            self?.needsDisplay = true
        }
    }

    private func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    private func tile(_ rect: NSRect, _ radius: CGFloat, _ colors: [Int], angle: CGFloat = 90) {
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        if let gradient = NSGradient(colors: colors.map({ color($0) })) {
            gradient.draw(in: path, angle: angle)
        }
        color(0xffffff, 0.47).setStroke()
        path.lineWidth = 0.9
        path.stroke()
    }

    private func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ fill: NSColor) {
        fill.setFill()
        NSBezierPath(ovalIn: NSRect(x: x-r, y: y-r, width: 2*r, height: 2*r)).fill()
    }

    private func symbol(_ name: String, rect: NSRect, tint: NSColor) {
        let icon = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(paletteColors: [tint]))
        icon?.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private func rotated(x: CGFloat, y: CGFloat, degrees: CGFloat, draw: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: x, yBy: y)
        t.rotate(byDegrees: degrees)
        t.concat()
        draw()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func mountain(_ points: [(CGFloat, CGFloat)], tint: Int) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: -30, y: 28))
        for (x, y) in points { path.line(to: NSPoint(x: x, y: y)) }
        path.line(to: NSPoint(x: 30, y: 28))
        path.close()
        color(tint).setFill()
        path.fill()
    }

    private func landscape() {
        tile(NSRect(x: -32, y: -29, width: 64, height: 58), 11, [0xecf6ff, 0xafc2da])
        let sky = NSRect(x: -28, y: -25, width: 56, height: 50)
        NSBezierPath(roundedRect: sky, xRadius: 8, yRadius: 8).addClip()
        NSGradient(colors: [color(0x746eb5), color(0xf0b0aa), color(0xffc28a)])?.draw(in: sky, angle: 90)
        disc(12, -7, 7, color(0xfffac3))
        mountain([(-30, -18), (-12, -4), (6, 12), (30, -10)], tint: 0x7b5982)
        mountain([(-30, 0), (-8, 14), (9, 11), (30, -1)], tint: 0x222b50)
    }

    private func board() {
        tile(NSRect(x: -45, y: -54, width: 90, height: 109), 17, [0xb5ddff, 0x5d97fc, 0x3869da, 0x293e89], angle: 60)
        tile(NSRect(x: -36, y: -42, width: 72, height: 88), 10, [0xffffff, 0xe7f2ff, 0xb9d5ff], angle: 68)
        if let name = state.symbol {
            symbol(name, rect: NSRect(x: -17, y: -14, width: 34, height: 34), tint: color(0x426ed3))
        } else {
            for (i, width) in [29, 44, 44, 36].enumerated() {
                color(i == 0 ? 0x467ef4 : 0x7e9edc).setFill()
                NSBezierPath(roundedRect: NSRect(x: -22, y: -17 + i * 12, width: width, height: 5),
                             xRadius: 2.5, yRadius: 2.5).fill()
            }
        }
        disc(0, -58, 8, color(0xe4efff))
        disc(0, -58, 3, color(0x405b8d))
        tile(NSRect(x: -21, y: -58, width: 42, height: 19), 6, [0xf9fdff, 0xc9d9f2, 0x8399c2])
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let transform = NSAffineTransform()
        let scale = min(1, bounds.width / 218, bounds.height / 158)
        transform.translateX(by: bounds.midX - 109 * scale, yBy: bounds.midY - 79 * scale)
        transform.scale(by: scale)
        transform.concat()
        NSGraphicsContext.saveGraphicsState()
        let glow = NSAffineTransform()
        glow.translateX(by: 109, yBy: 79)
        glow.scaleX(by: 1.8, yBy: 1)
        glow.concat()
        NSGradient(starting: color(0x708bfc, 0.2), ending: color(0x708bfc, 0))?
            .draw(fromCenter: .zero, radius: 0, toCenter: .zero, radius: 78, options: [])
        NSGraphicsContext.restoreGraphicsState()
        for (x, y, r) in [(36,33,2), (58,40,1), (183,24,2), (203,45,1), (6,97,1), (38,130,2), (171,128,2), (191,113,1)] {
            disc(CGFloat(x), CGFloat(y), CGFloat(r), color(0x99afff, 0.88))
        }
        rotated(x: 50 - 7 * amount, y: 87 - 4 * amount, degrees: -21 - 4 * amount) {
            tile(NSRect(x: -31, y: -27, width: 62, height: 54), 12, [0xbeb4ff, 0x7156cd], angle: 55)
            symbol("link", rect: NSRect(x: -16, y: -12, width: 24, height: 24), tint: .white)
        }
        rotated(x: 173 + 6 * amount, y: 84 - 5 * amount, degrees: 17 + 5 * amount) { landscape() }
        rotated(x: 109, y: 80, degrees: -5) {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = color(0x071a4b, 0.48)
            shadow.shadowOffset = NSSize(width: 0, height: -6)
            shadow.shadowBlurRadius = 13
            shadow.set()
            color(0x284890).setFill()
            NSBezierPath(roundedRect: NSRect(x: -45, y: -52, width: 90, height: 109), xRadius: 17, yRadius: 17).fill()
            NSGraphicsContext.restoreGraphicsState()
            board()
        }
    }
}
