// Generate the original offline reaction loops. No external media or network.
import AppKit
import ImageIO

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let titles = [
  "Crying cat sad tears", "Love heart", "Happy duck dance", "Wow surprise", "Chill frog meme",
  "LOL funny laugh", "Cat love blush", "Yes party", "Sleepy cat meme", "Confused duck meme",
  "Love pink heart", "Funny frog", "Nope reaction", "Cat crying funny", "Duck love",
]
let palette = [
  0x91bcec, 0xffc2d2, 0x95d8cc, 0xffc84c, 0xb8abe4, 0xf48c58, 0xf7b39c, 0x7061bc, 0xa39dcc,
  0xffc869, 0xbb99ed, 0x85ccea, 0xff959b, 0xa4decb, 0xffb7c9,
]
let categories = [
  "Reactions", "Love", "Funny", "Reactions", "Memes", "Funny", "Love", "Reactions", "Memes",
  "Memes", "Love", "Funny", "Reactions", "Funny", "Love",
]
var rows = [String]()
for i in titles.indices {
  let h = CGFloat([137, 104, 149, 105, 156, 98, 142, 114, 125, 118, 155, 130, 112, 135, 120][i])
  let dest = CGImageDestinationCreateWithURL(
    folder.appendingPathComponent("\(i).gif") as CFURL, "com.compuserve.gif" as CFString, 12, nil)!
  CGImageDestinationSetProperties(
    dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
  for frame in 0..<12 {
    autoreleasepool {
      let c = CGContext(
        data: nil, width: 280, height: Int(h) * 2, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      c.scaleBy(x: 2, y: 2)
      let phase = CGFloat(frame) * .pi / 6
      let ink = 0x292131
      func fill(_ n: Int) {
        c.setFillColor(
          red: CGFloat(n >> 16) / 255, green: CGFloat((n >> 8) & 255) / 255,
          blue: CGFloat(n & 255) / 255, alpha: 1)
      }
      func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ height: CGFloat, _ color: Int) {
        fill(color)
        c.fillEllipse(in: CGRect(x: x - w / 2, y: y - height / 2, width: w, height: height))
      }
      func polygon(_ points: [CGPoint], _ color: Int) {
        fill(color)
        c.beginPath()
        c.addLines(between: points)
        c.closePath()
        c.fillPath()
      }
      fill(palette[i])
      c.fill(CGRect(x: 0, y: 0, width: 140, height: h))
      c.translateBy(x: 70, y: h / 2)
      for sign: CGFloat in [-1, 1] {
        c.saveGState()
        c.translateBy(x: sign * 54, y: sign * 34)
        let r = CGFloat(7) + 3 * cos(phase) * sign
        polygon(
          [
            CGPoint(x: 0, y: r * 1.4), CGPoint(x: 2, y: 2), CGPoint(x: r, y: 0),
            CGPoint(x: 2, y: -2), CGPoint(x: 0, y: -r * 1.4), CGPoint(x: -2, y: -2),
            CGPoint(x: -r, y: 0), CGPoint(x: -2, y: 2),
          ], 0xfff8da)
        c.restoreGState()
      }
      c.rotate(by: 0.12 * sin(phase))
      c.translateBy(x: 0, y: 5 * cos(phase))
      if let word = [3: "WOW!", 5: "LOL", 7: "YES!", 12: "NOPE"][i] {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        let label = NSAttributedString(
          string: word,
          attributes: [
            .font: NSFont.systemFont(ofSize: 36 + 4 * sin(phase), weight: .black),
            .foregroundColor: NSColor.white, .strokeColor: NSColor.black, .strokeWidth: -5,
          ])
        label.draw(at: NSPoint(x: -label.size().width / 2, y: -label.size().height / 2))
        NSGraphicsContext.restoreGraphicsState()
      } else if i == 1 || i == 10 {
        let s = 1 + 0.12 * cos(phase * 2)
        c.scaleBy(x: s, y: s)
        fill(0xe83960)
        c.move(to: CGPoint(x: 0, y: -40))
        for side: CGFloat in [-1, 1] {
          c.addCurve(
            to: CGPoint(x: 0, y: 20), control1: CGPoint(x: side * 97, y: 24),
            control2: CGPoint(x: side * 17, y: 57))
          c.move(to: CGPoint(x: 0, y: -40))
        }
        c.fillPath()
        oval(-25, 19, 10, 13, 0xffefce)
      } else {
        let frog = i == 4 || i == 11
        let duck = [2, 9, 14].contains(i)
        let skin = frog ? 0x96d165 : duck ? 0xffdf59 : 0xfff0d9
        oval(0, -62, 88, 82, skin)
        if !frog && !duck {
          for side: CGFloat in [-1, 1] {
            polygon(
              [
                CGPoint(x: side * 51, y: 1), CGPoint(x: side * 46, y: 49),
                CGPoint(x: side * 9, y: 27),
              ], skin)
            polygon(
              [
                CGPoint(x: side * 43, y: 18), CGPoint(x: side * 41, y: 38),
                CGPoint(x: side * 22, y: 25),
              ], 0xff9c98)
          }
        }
        oval(0, -5, duck ? 88 : 109, duck ? 90 : 75, skin)
        for side: CGFloat in [-1, 1] {
          let x = side * (frog ? 29 : 21)
          let y: CGFloat = frog ? 20 : 0
          if frog {
            oval(x, y, 48, 48, skin)
            oval(x, y, 34, 34, 0xffffff)
          }
          oval(x, y, 15, frame == 8 || i == 8 ? 3 : 17, ink)
          if frame != 8 && i != 8 { oval(x - 2, y + 3, 5, 5, 0xffffff) }
          oval(side * 33, -13, 16, 9, 0xff9791)
          if i == 0 || i == 13 { oval(x, -15 - CGFloat(frame % 6) * 8, 10, 16, 0x49adff) }
        }
        if duck {
          oval(0, -16, 37, 15, 0xf78331)
        } else {
          oval(0, -17, 14, 9 + 4 * sin(phase), ink)
        }
      }
      CGImageDestinationAddImage(
        dest, c.makeImage()!,
        [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.10]] as CFDictionary)
    }
  }
  precondition(CGImageDestinationFinalize(dest))
  rows.append("\(i)\t\(titles[i])\t\(categories[i])\t\(h)")
}
try rows.joined(separator: "\n").write(
  to: folder.appendingPathComponent("index.tsv"), atomically: true, encoding: .utf8)
