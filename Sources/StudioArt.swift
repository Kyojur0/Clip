import AppKit

enum StudioArt {
    static func wallpaper(in frame: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(rect: frame).addClip()
        let t = NSAffineTransform()
        t.translateX(by: frame.minX, yBy: frame.minY)
        t.scaleX(by: frame.width / 360, yBy: frame.height / 480)
        t.concat()
        let full = NSRect(x: 0, y: 0, width: 360, height: 480)
        let colors = [0x163473, 0x557ee4, 0xb69bee, 0xffadab, 0xe96c60]
        NSGradient(colors: colors.map { NSColor(clipRGB: $0) })?.draw(in: full, angle: 61)
        let slope = NSBezierPath()
        slope.move(to: NSPoint(x: 0, y: 236))
        slope.curve(to: NSPoint(x: 360, y: 454), controlPoint1: NSPoint(x: 125, y: 241),
                    controlPoint2: NSPoint(x: 242, y: 336))
        slope.line(to: NSPoint(x: 360, y: 480))
        slope.line(to: NSPoint(x: 0, y: 480))
        slope.close()
        NSGradient(colors: [0x92b8ff, 0x446fe7, 0x4545a4, 0x24265b].map { NSColor(clipRGB: $0) })?
            .draw(in: slope, angle: 58)
        let wave = NSBezierPath()
        wave.move(to: NSPoint(x: 48, y: 480))
        wave.curve(to: NSPoint(x: 360, y: 315), controlPoint1: NSPoint(x: 186, y: 353),
                   controlPoint2: NSPoint(x: 240, y: 327))
        wave.line(to: NSPoint(x: 360, y: 480))
        wave.close()
        NSGradient(colors: [0xffadc0, 0xbc73d9, 0x8052bc, 0x403386, 0x202a6a].map { NSColor(clipRGB: $0) })?
            .draw(in: wave, angle: 64)
    }

    /// A local drawing for the sample clip. No access to the user's images.
    static func sunset() -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 800, pixelsHigh: 420, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGradient(colors: [0xffbf91, 0xf5a6ad, 0x736db0].map { NSColor(clipRGB: $0) })?
            .draw(in: NSRect(x: 0, y: 0, width: 800, height: 420), angle: 90)
        NSColor(clipRGB: 0xfffacd).setFill()
        NSBezierPath(ovalIn: NSRect(x: 478, y: 180, width: 184, height: 184)).fill()
        func ridge(_ points: [(CGFloat,CGFloat)], _ rgb: Int) {
            let path = NSBezierPath()
            path.move(to: .zero)
            for (x,y) in points { path.line(to: NSPoint(x: x,y: y)) }
            path.line(to: NSPoint(x: 800,y: 0))
            path.close()
            NSColor(clipRGB: rgb).setFill()
            path.fill()
        }
        ridge([(0,355),(135,202),(240,292),(490,90),(800,295)],0x805681)
        ridge([(0,191),(165,140),(372,46),(485,72),(620,170),(800,215)],0x24274e)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }
}

final class PreviewBackdrop: FlippedView {
    override func draw(_ dirtyRect: NSRect) { StudioArt.wallpaper(in: bounds) }
}

final class ThemeButton: NSButton {
    let theme: ClipTheme
    var accent: ClipAccent = .blue
    var chosen = false
    override var isFlipped: Bool { true }

    init(_ theme: ClipTheme) {
        self.theme = theme
        super.init(frame: .zero)
        title = ""
        isBordered = false
        setAccessibilityLabel(theme.name + " theme")
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let area = bounds.insetBy(dx: 4, dy: 4)
        let thumb = NSRect(x: area.minX, y: area.minY, width: area.width, height: area.height - 21)
        let outline = NSBezierPath(roundedRect: thumb, xRadius: 9, yRadius: 9)
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        StudioArt.wallpaper(in: thumb)
        let win = thumb.insetBy(dx: 12, dy: 11)
        func drawWindow(_ dark: Bool) {
            NSGraphicsContext.saveGraphicsState()
            let shape = NSBezierPath(roundedRect: win, xRadius: 5, yRadius: 5)
            shape.addClip()
            NSColor(clipRGB: dark ? 0x1c1d28 : 0xffffff, alpha: 0.96).setFill()
            shape.fill()
            NSColor(clipRGB: dark ? 0x363848 : 0xe1e4f2).setFill()
            NSBezierPath(rect: NSRect(x: win.minX, y: win.minY, width: win.width*0.32, height: win.height)).fill()
            for (i, rgb) in [0xff6059, 0xffbd44, 0x28c840].enumerated() {
                NSColor(clipRGB: rgb).setFill()
                NSBezierPath(ovalIn: NSRect(x: win.minX + CGFloat(i)*6 + 5, y: win.minY+6, width: 4, height: 4)).fill()
                NSColor(clipRGB: dark ? 0x83869c : 0xb3b9cc, alpha: 1 - CGFloat(i)*0.18).setFill()
                NSBezierPath(roundedRect: NSRect(x: win.minX+win.width*0.41, y: win.minY+11+CGFloat(i)*8,
                                                 width: win.width*0.46, height: 4), xRadius: 2, yRadius: 2).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        drawWindow(theme == .dark)
        if theme == .system {
            NSBezierPath(rect: NSRect(x: win.midX, y: win.minY, width: win.width/2, height: win.height)).addClip()
            drawWindow(true)
        }
        NSGraphicsContext.restoreGraphicsState()
        if chosen {
            let ring = NSBezierPath(roundedRect: thumb.insetBy(dx: -3, dy: -3), xRadius: 12, yRadius: 12)
            accent.base.setStroke()
            ring.lineWidth = 2
            ring.stroke()
        }
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        (theme.name as NSString).draw(in: NSRect(x: 0, y: thumb.maxY+7, width: bounds.width, height: 18),
            withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: chosen ? .medium : .regular),
                             .foregroundColor: chosen ? NSColor.labelColor : NSColor.secondaryLabelColor, .paragraphStyle: style])
    }
}

final class ColorButton: NSButton {
    let color: ClipAccent
    var chosen = false
    init(_ value: ClipAccent) {
        color = value
        super.init(frame: .zero)
        title = ""
        isBordered = false
        setAccessibilityLabel(value.rawValue.capitalized + " accent")
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let rect = NSRect(x: bounds.midX-14, y: bounds.midY-14, width: 28, height: 28)
        let light = color.base.blended(withFraction: 0.20, of: .white) ?? color.base
        NSGradient(starting: color.base, ending: light)?.draw(in: NSBezierPath(ovalIn: rect), angle: 90)
        if chosen {
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: -3, dy: -3))
            color.base.setStroke()
            ring.lineWidth = 2
            ring.stroke()
            NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(paletteColors: [.white]))?
                .draw(in: rect.insetBy(dx: 7, dy: 7), from: .zero, operation: .sourceOver, fraction: 1,
                      respectFlipped: true, hints: nil)
        }
    }
}
