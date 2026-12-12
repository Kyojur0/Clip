import AppKit

// Generate the Finder icon at native pixel sizes using only system drawing APIs.
let output = URL(fileURLWithPath: CommandLine.arguments[1])
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = context
        let k = CGFloat(pixels) / 1024
        context.cgContext.scaleBy(x: k, y: k)
        func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
        }
        let bg = rounded(100, 100, 824, 824, 189)
        NSGradient(starting: NSColor(srgbRed: 0.055, green: 0.075, blue: 0.15, alpha: 1),
                   ending: NSColor(srgbRed: 0.25, green: 0.29, blue: 0.37, alpha: 1))!.draw(in: bg, angle: 90)
        let sheet = rounded(278, 228, 468, 529, 72)
        NSColor.white.setFill()
        sheet.fill()
        NSColor(srgbRed: 0.08, green: 0.37, blue: 0.98, alpha: 1).setFill()
        rounded(385, 700, 254, 103, 45).fill()
        rounded(337, 530, 350, 100, 27).fill()
        NSColor(srgbRed: 0.20, green: 0.24, blue: 0.34, alpha: 1).setFill()
        rounded(337, 417, 350, 54, 22).fill()
        rounded(337, 311, 227, 54, 22).fill()
        NSGraphicsContext.restoreGraphicsState()
        let file = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(file))
    }
}
