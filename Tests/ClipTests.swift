import AppKit
import Carbon.HIToolbox

@main
enum ClipChecks {
    static var count = 0
    static func check(_ success: Bool, _ message: String) {
        guard success else {
            FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
            exit(1)
        }
        count += 1
    }

    static func event(_ code: Int, _ value: String, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                         windowNumber: 0, context: nil, characters: value,
                         charactersIgnoringModifiers: value, isARepeat: false, keyCode: UInt16(code))!
    }

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let history = History(board: board)
        func add(_ text: String) { history.insert(Entry(Snapshot(text: text))!) }

        for i in 1...105 { add("Entry \(i)") }
        check(history.entries.count == 100, "history cap")
        check(history.entries.last?.data.text == "Entry 6", "oldest evicted")
        add("Entry 12")
        check(history.entries.first?.data.text == "Entry 12" && history.entries.count == 100, "duplicate moved")
        check(history.search("eNtRy 12").count == 1, "case insensitive search")
        let t0 = CFAbsoluteTimeGetCurrent()
        var matches = 0
        for _ in 0..<1000 { matches += history.search("entry 7").count }
        let milliseconds = (CFAbsoluteTimeGetCurrent() - t0)
        check(matches == 11000, "search result count")
        print(String(format: "Search across 100 short samples, mean %.3f ms (1000 runs)", milliseconds))
        let rich = Data(#"{\rtf1\ansi \b Hello}"#.utf8)
        let html = Data("<b>Hello</b>".utf8)
        let sample = Snapshot(text: "Hello", extras: [.rtf: rich, .html: html])
        check(sample.write(board, plain: false), "write formatted")
        let copy = Snapshot.read(board)
        check(copy?.text == "Hello" && copy?.extras[.rtf] == rich && copy?.extras[.html] == html, "formatted round trip")
        check(sample.write(board, plain: true) && board.string(forType: .string) == "Hello", "plain paste")
        check(board.data(forType: .rtf) == nil && board.data(forType: .html) == nil, "format stripped")
        check(sample.extras.count == 2, "original formatting preserved")
        board.clearContents()
        board.setString("file:///tmp/sample", forType: .fileURL)
        check(Snapshot.read(board) == nil, "ignore file references")
        board.clearContents()
        board.setString("https://maps.apple.com", forType: .URL)
        check(Entry(Snapshot.read(board)!)!.isLink, "URL capture")
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 800, pixelsHigh: 320,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGradient(starting: .systemIndigo, ending: .systemOrange)!.draw(in: NSRect(x: 0, y: 0, width: 800, height: 320), angle: 30)
        NSGraphicsContext.restoreGraphicsState()
        let png = rep.representation(using: .png, properties: [:])!
        let picture = Snapshot(image: (.png, png))
        check(picture.write(board, plain: false), "write image")
        let photo = Entry(Snapshot.read(board)!)!
        check(photo.data.image?.data == png && photo.thumbnail!.width <= 640, "original PNG preserved, reduced thumbnail")
        history.insert(photo)
        history.insert(Entry(picture)!)
        check(history.entries.filter { $0.thumbnail != nil }.count == 1, "image deduplication")
        history.remove(history.entries[0])
        check(history.entries.count == 99, "delete")
        history.clear()
        check(history.entries.isEmpty, "clear")
        let desktop = NSRect(x: -1700, y: -200, width: 1700, height: 970)
        for x in [desktop.minX, desktop.midX, desktop.maxX] {
            for y in [desktop.minY, desktop.midY, desktop.maxY] {
                let frame = Placement.frame(anchor: NSRect(x: x, y: y, width: 0, height: 16), available: desktop, size: Popup.size)
                check(desktop.contains(frame), "edge placement on secondary monitor")
            }
        }
        check(Shortcut(event: event(kVK_ANSI_V, "v", .command)) == nil, "keep standard paste")
        check(Shortcut(event: event(kVK_ANSI_V, "v", .option)) == .standard, "default shortcut")
        check(Shortcut(event: event(kVK_ANSI_B, "b", [.control, .shift]))?.name == "⌃⇧B", "custom shortcut")

        for n in [1, 4, 5, 10, 11, 200] {
            let original = (1...n).map { "Line \($0)" }.joined(separator: "\n")
            let card = Card(entry: Entry(Snapshot(text: original))!, width: 326)
            check(card.visibleLines == min(4, n), "collapsed lines \(n) got \(card.visibleLines)")
            card.expand(true)
            check(card.visibleLines == min(10, n) && card.scrollable == (n > 10), "expanded lines \(n)")
            if n > 10 {
                let scroll = card.subviews.compactMap { $0 as? NSScrollView }.first!
                let text = scroll.documentView as! NSTextView
                text.layoutManager?.ensureLayout(for: text.textContainer!)
                text.layoutSubtreeIfNeeded()
                check(text.string == original && text.bounds.height > scroll.contentSize.height, "scroll range")
                card.scrollText(down: true)
                check(scroll.documentVisibleRect.minY > 0, "scroll down through text")
            }
            card.expand(false)
            check(!card.scrollable && card.visibleLines == min(4, n), "collapse")
            check(card.entry.data.write(board, plain: true) && board.string(forType: .string) == original, "uncut paste")
        }

        let long = String(repeating: "No explicit line breaks here. ", count: 300)
        let wrapped = Card(entry: Entry(Snapshot(text: long))!, width: 326)
        wrapped.expand(true)
        check(wrapped.visibleLines == 10 && wrapped.scrollable, "wrap long paragraph")
        add("Platform 6, King’s Cross")
        history.insert(photo)
        add("https://maps.apple.com")
        add("The early train leaves at 08:15.\nMeet me by the ticket office\nand we can grab a coffee\nbefore we head to the station.\nI’ll bring the tickets.")
        let popup = Popup(history: history)
        let content = popup.contentView!
        content.layoutSubtreeIfNeeded()
        let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
        content.cacheDisplay(in: content.bounds, to: bitmap)
        try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/Preview.png"))
        check(content.bounds.size == Popup.size, "popup size")
        var output: String?
        var plain = false
        popup.onPick = { item, shift, _ in output = item.data.text; plain = shift }
        popup.sendEvent(event(125, ""))
        popup.sendEvent(event(36, "\r", .shift))
        check(output == "https://maps.apple.com" && plain, "keyboard navigation and plain paste")
        popup.sendEvent(event(35, "p"))
        popup.sendEvent(event(37, "l"))
        popup.sendEvent(event(31, "o"))
        popup.sendEvent(event(51, "\u{7F}"))
        popup.sendEvent(event(0, "a"))
        popup.sendEvent(event(17, "t"))
        popup.sendEvent(event(3, "f"))
        popup.sendEvent(event(36, "\r"))
        check(output == "Platform 6, King’s Cross" && !plain, "keyboard search, backspace and return")
        let instant = History(board: board)
        check(instant.entries.isEmpty, "fresh session starts empty")
        let panel = Popup(history: instant)
        _ = sample.write(board, plain: false)
        let openStart = CFAbsoluteTimeGetCurrent()
        panel.show(for: nil)
        let openTime = (CFAbsoluteTimeGetCurrent() - openStart) * 1000
        check(panel.isVisible, "popup shown")
        check(instant.entries.first?.data.text == sample.text, "copy immediately available on open")
        panel.sendEvent(event(53, "\u{1b}"))
        check(!panel.isVisible, "Escape dismisses")
        var warm = [Double]()
        for _ in 0..<10 {
            let start = CFAbsoluteTimeGetCurrent()
            panel.show(for: nil)
            warm.append((CFAbsoluteTimeGetCurrent() - start) * 1000)
            panel.dismiss()
        }
        print(String(format: "Warm show() median %.2f ms, no screen refresh or caret query", warm.sorted()[5]))
        let picked = instant.entries[0]
        check(instant.select(picked, plain: true), "direct selection on private pasteboard")
        instant.capture()
        check(instant.entries.count == 1 && instant.entries[0].data.extras[.rtf] == rich, "ignore own plain paste")
        _ = picture.write(board, plain: false)
        instant.capture()
        _ = Snapshot(text: "copied after image").write(board, plain: false)
        instant.capture()
        let deadline = Date().addingTimeInterval(1)
        while instant.entries.count < 3 && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        check(instant.entries.first?.data.text == "copied after image" && instant.entries.count == 3, "async copy ordering")
        _ = picture.write(board, plain: false)
        instant.capture()
        instant.clear()
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check(instant.entries.isEmpty, "clear cancels outstanding work")
        print(String(format: "First show() including capture and window order %.2f ms (not display latency)", openTime))
        print("PASS \(count) checks. Synthetic data only.")
    }
}
