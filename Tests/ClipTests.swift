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

    static func descendants<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        view.subviews.flatMap { child -> [T] in
            if let found = child as? T { return [found] }
            return descendants(type, in: child)
        }
    }

    static func wait(_ interval: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(interval))
    }

    static func render(_ view: NSView, as name: String) {
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/\(name).png"))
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
        check(photo.details == "800 × 320", "metadata uses original image dimensions")
        let now = Date()
        let old = Entry(Snapshot(text: "👋🏼"), copiedAt: now.addingTimeInterval(-482))!
        check(old.age(at: now) == "8 min ago" && old.details == "1 character", "age and character count")
        check(Entry(Snapshot(text: "https://maps.apple.com/trip"))?.details == "maps.apple.com", "link domain")
        let imageCard = Card(entry: photo, width: 388)
        let thumbnailHeight = imageCard.frame.height
        imageCard.expand(true)
        check(imageCard.frame.height > thumbnailHeight && imageCard.isExpanded, "enlarge image")
        imageCard.expand(false)
        check(imageCard.frame.height == thumbnailHeight, "restore thumbnail")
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
        let fixedSize = NSSize(width: 472, height: 530)
        check(Popup.size == fixedSize, "fixed panel size")
        let nearBottom = NSRect(x: desktop.midX, y: desktop.minY + 184, width: 1, height: 18)
        let shortFrame = Placement.frame(anchor: nearBottom, available: desktop, size: fixedSize)
        check(shortFrame.size == fixedSize && shortFrame.minY > nearBottom.maxY, "room to search near bottom edge")
        let nearTop = NSRect(x: desktop.midX, y: desktop.maxY - 43, width: 1, height: 18)
        let topFrame = Placement.frame(anchor: nearTop, available: desktop, size: fixedSize)
        check(topFrame.maxY == nearTop.minY - 7 && desktop.contains(topFrame), "fixed popup remains anchored below caret")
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
        let reduced = Motion(milliseconds: 212, reduce: true)
        let off = Motion(milliseconds: 0, reduce: false)
        check(reduced.opening + reduced.closing + reduced.preview + reduced.highlight + reduced.search == 0,
              "Reduce Motion turns off all transitions")
        check(off.factor == 0 && Motion(milliseconds: 212, reduce: false).factor == 1, "motion preference")
        // The line-length tests populated the private board after History started.
        // Use a fresh session so opening the window does not import a fifth row.
        let demo = History(board: board)
        for entry in history.entries.reversed() { demo.insert(Entry(entry.data)!) }
        let live = Popup(history: demo, motion: Motion(milliseconds: 212, reduce: false), compact: false)
        let root = live.contentView!
        let focus = descendants(SelectionView.self, in: root).first!
        let items = descendants(Card.self, in: root).sorted { $0.frame.minY < $1.frame.minY }
        let edit = descendants(NSTextField.self, in: root).first { $0.isEditable }!
        check(items.count == 4 && focus.frame == items[0].frame, "initial selection")
        check(items.allSatisfy { focus.superview!.bounds.contains($0.frame) }, "row layout fits list")
        live.show(for: nil)
        check(root.subviews.first?.layer?.animation(forKey: "clip.presentation") != nil, "animated entry")
        check(demo.entries.count == 4 && items[2].entry.thumbnail != nil, "known demo rows at opening")
        live.sendEvent(event(125, ""))
        live.sendEvent(event(125, ""))
        wait(0.30)
        check(items[2].selected && focus.frame == items[2].frame, "selection settles after interruption")
        live.sendEvent(event(49, " "))
        wait(0.42)
        check(items[2].frame.height > thumbnailHeight && focus.frame == items[2].frame, "image and highlight grow together")
        let expandedBitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
        root.cacheDisplay(in: root.bounds, to: expandedBitmap)
        try! expandedBitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/Expanded.png"))
        live.sendEvent(event(126, ""))
        live.sendEvent(event(126, ""))
        live.sendEvent(event(49, " "))
        wait(0.42)
        check(!items[2].isExpanded && items[0].isExpanded && items[0].visibleLines == 5, "switch previews")
        live.sendEvent(event(49, " "))
        live.sendEvent(event(49, " "))
        live.sendEvent(event(3, "f", .command))
        check(!edit.isHidden && items[0].visibleLines == 4, "search interrupts expansion")
        live.sendEvent(event(53, "\u{1b}"))
        check(live.isVisible && edit.isHidden, "Escape leaves search")
        live.sendEvent(event(35, "p"))
        check(edit.stringValue == "p", "typing opens native query field")
        live.sendEvent(event(53, "\u{1b}"))
        live.onPick = { item, shift, _ in output = item.data.text; plain = shift }
        live.sendEvent(event(125, ""))
        live.sendEvent(event(36, "\r", .shift))
        check(output == "https://maps.apple.com" && plain && !live.isVisible, "pick immediately releases real panel")
        live.show(for: nil)
        wait(0.25)
        check(live.isVisible && !NSApp.windows.contains { $0 is ExitPanel && $0.isVisible }, "reopening cancels old exit")
        live.dismiss()
        wait(0.2)
        check(!NSApp.windows.contains { $0 is ExitPanel && $0.isVisible }, "exit cleanup")
        let compactText = Card(entry: Entry(Snapshot(text: long))!, width: 388, compact: true)
        check(compactText.visibleLines == 1 && compactText.canExpand, "compact text begins on one line")
        compactText.expand(true)
        check(compactText.visibleLines == 10 && compactText.scrollable, "compact preview retains scrollable text")
        compactText.expand(false)
        check(compactText.frame.height == 52 && !compactText.scrollable, "compact preview returns to one row")
        let compactPhoto = Card(entry: photo, width: 388, compact: true)
        check(compactPhoto.frame.height < thumbnailHeight, "compact thumbnail size")
        compactPhoto.expand(true)
        check(compactPhoto.frame.height > thumbnailHeight, "compact thumbnail still expands")

        let clips = History(board: board)
        func store(_ text: String) { clips.insert(Entry(Snapshot(text: text))!) }
        store("https://www.nationalrail.co.uk")
        store("Platform 6, King’s Cross")
        clips.insert(Entry(picture)!)
        store("https://maps.apple.com")
        store("The early train leaves at 08:15.\nMeet me by the ticket office.")
        check(clips.search("", scope: .all).count == 5, "all types")
        check(clips.search("", scope: .text).count == 2, "links excluded from text")
        check(clips.search("MAPS", scope: .links).count == 1, "filter within links")
        check(clips.search("train", scope: .links).isEmpty, "text excluded from links")
        check(clips.search("", scope: .images).first?.thumbnail != nil, "images only")
        let compactPanel = Popup(history: clips, motion: off, compact: true)
        let view = compactPanel.contentView!
        let strip = descendants(FilterStrip.self, in: view).first!
        let scopes = descendants(NSButton.self, in: strip).sorted { $0.tag < $1.tag }
        func visibleRows() -> [Card] {
            descendants(Card.self, in: view).sorted { $0.frame.minY < $1.frame.minY }
        }
        func modifier(_ flags: NSEvent.ModifierFlags) {
            let change = NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: flags,
                timestamp: 0, windowNumber: compactPanel.windowNumber, context: nil,
                characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 55)!
            compactPanel.sendEvent(change)
        }
        var received: Entry?
        compactPanel.onPick = { chosen, _, _ in received = chosen }
        compactPanel.show(for: nil)
        check(!strip.isHidden && scopes.count == 4, "all filters visible on open")
        check(compactPanel.frame.size == fixedSize, "short list keeps fixed size")
        check(visibleRows().compactMap(\.shortcut) == [1, 2, 3, 4, 5], "badges visible without pressing Command")
        check(compactPanel.frame.width == 472, "wider popup")
        check(visibleRows().allSatisfy { $0.frame.height >= 52 }, "roomier rows")
        check(!strip.isHidden && strip.selection == .all, "default filter")
        check(visibleRows().compactMap(\.shortcut) == [1, 2, 3, 4, 5], "show command shortcuts")
        view.layoutSubtreeIfNeeded()
        let compactBitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: compactBitmap)
        try! compactBitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/Compact.png"))
        let fullFrame = compactPanel.frame
        scopes[2].performClick(nil)
        let filteredFrame = compactPanel.frame
        render(view, as: "Links")
        check(filteredFrame == fullFrame, "filtering leaves window frame unchanged")
        check(strip.selection == .links && visibleRows().allSatisfy { $0.entry.isLink }, "native link filter")
        check(visibleRows().compactMap(\.shortcut) == [1, 2], "numbering follows filtered order")
        compactPanel.sendEvent(event(kVK_ANSI_1, "!", [.command, .shift]))
        check(received == nil && compactPanel.isVisible, "Command-Shift is reserved for other shortcuts")
        compactPanel.sendEvent(event(kVK_ANSI_9, "9", .command))
        check(received == nil && compactPanel.isVisible, "nonexistent quick paste ignored")
        compactPanel.sendEvent(event(kVK_ANSI_2, "2", .command))
        check(received?.data.text == "https://www.nationalrail.co.uk" && !compactPanel.isVisible, "filtered number selects matching entry")
        compactPanel.show(for: nil)
        check(strip.selection == .all && !strip.isHidden, "reset filters after paste")
        scopes[2].performClick(nil)
        check(visibleRows().count == 2, "filter without opening search")
        compactPanel.sendEvent(event(53, "\u{1b}"))
        check(compactPanel.isVisible && strip.selection == .all && visibleRows().count == 5, "escape resets the filter")
        compactPanel.sendEvent(event(kVK_ANSI_6, "6"))
        check(visibleRows().count == 1 && visibleRows().first?.entry.data.text == "Platform 6, King’s Cross",
              "ordinary digit searches rather than pasting")
        scopes[3].performClick(nil)
        check(visibleRows().count == 1 && visibleRows().first?.entry.thumbnail != nil, "images accessible after text search")
        modifier(.command)
        modifier([])
        check(visibleRows().first?.shortcut == 1, "releasing command keeps badges")
        compactPanel.sendEvent(event(kVK_ANSI_1, "1", .command))
        check(received?.data.image?.data == png, "quick paste uses full image")
        var cursor = NSPoint.zero
        let hoverHistory = History(board: board)
        for entry in clips.entries.reversed() { hoverHistory.insert(Entry(entry.data)!) }
        let hover = Popup(history: hoverHistory, motion: Motion(milliseconds: 212, reduce: false), compact: true,
                          pointerLocation: { _ in cursor })
        hover.show(for: nil)
        let beforeHover = hover.frame
        let hoverRows = descendants(Card.self, in: hover.contentView!).sorted { $0.frame.minY < $1.frame.minY }
        func move(to card: Card) {
            cursor = card.convert(NSPoint(x: card.bounds.midX, y: card.bounds.midY), to: nil)
            let event = NSEvent.mouseEvent(with: .mouseMoved, location: cursor, modifierFlags: [],
                                           timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: hover.windowNumber, context: nil, eventNumber: 0,
                                           clickCount: 0, pressure: 0)!
            hover.sendEvent(event)
        }
        check(Popup.hoverDelay == 0.250, "quarter-second delay")
        let textRow = hoverRows[0], pictureRow = hoverRows[2]
        move(to: textRow)
        wait(0.13)
        check(!textRow.isExpanded, "text stays collapsed before delay")
        move(to: hoverRows[1])
        wait(0.18)
        check(!textRow.isExpanded, "moving away cancels the old timer")
        move(to: textRow)
        wait(0.32)
        check(textRow.isExpanded, "text starts expanding after 250 ms")
        check(hover.frame == beforeHover, "text expansion keeps the window anchored")
        move(to: hoverRows[1])
        wait(0.36)
        check(!textRow.isExpanded && textRow.frame.height == 52, "smooth interruption returns to original size")
        let smallHeight = pictureRow.frame.height
        move(to: pictureRow)
        wait(0.14)
        check(!pictureRow.isExpanded, "picture does not expand too early")
        wait(0.18)
        check(pictureRow.isExpanded, "image starts expanding after 250 ms")
        wait(0.35)
        check(pictureRow.frame.height > smallHeight, "image expanded with animation")
        check(hover.frame == beforeHover, "image expansion keeps the window anchored")
        move(to: textRow)
        hover.dismiss()
        wait(0.33)
        check(!textRow.isExpanded && !pictureRow.isExpanded, "dismiss cancels hover")
        for i in 1...12 { store("Number \(i)") }
        compactPanel.show(for: nil)
        modifier(.command)
        check(visibleRows().compactMap(\.shortcut) == Array(1...9), "limit to nine shortcuts")
        compactPanel.sendEvent(event(kVK_ANSI_9, "9", .command))
        check(received?.data.text == "Number 4", "ninth result")

        compactPanel.show(for: nil)
        let windowFrame = compactPanel.frame
        let footer = descendants(NSBox.self, in: view).first!
        let footerFrame = footer.frame
        let barFrame = strip.frame
        let listScroll = descendants(NSScrollView.self, in: view).first!
        let emptyView = descendants(EmptyStateView.self, in: view).first!
        let notice = descendants(NSTextField.self, in: view).first { $0.stringValue == "History clears when you quit Clip" }!
        check(windowFrame.size == fixedSize && listScroll.documentView!.frame.height > listScroll.contentSize.height,
              "long histories overflow internally")
        for _ in 0..<11 { compactPanel.sendEvent(event(125, "")) }
        check(listScroll.documentVisibleRect.minY > 0 && compactPanel.frame == windowFrame, "arrow navigation scrolls within the window")
        check(footer.frame == footerFrame && strip.frame == barFrame, "header and footer stay anchored")
        scopes[3].performClick(nil)
        check(visibleRows().count == 1 && compactPanel.frame == windowFrame, "one image leaves the frame unchanged")
        check(listScroll.documentVisibleRect.minY == 0, "changing filter rewinds the list")
        scopes[0].performClick(nil)
        let clear = descendants(NSButton.self, in: view).first { $0.title == "Clear all" }!
        clear.performClick(nil)
        check(compactPanel.isVisible && clips.entries.isEmpty, "clearing keeps the illustrated popup open")
        check(!emptyView.isHidden && emptyView.state == .history && listScroll.isHidden, "history empty state")
        check(!notice.isHidden && footer.frame == footerFrame, "retention notice replaces hints in place")
        check(notice.frame.width >= notice.intrinsicContentSize.width, "full empty footer is visible")
        render(view, as: "Empty")
        for (i, state) in [EmptyState.history, .text, .links, .images].enumerated() {
            scopes[i].performClick(nil)
            check(emptyView.state == state && !emptyView.isHidden, "empty state \(state.title)")
            check(compactPanel.frame == windowFrame && strip.frame == barFrame && footer.frame == footerFrame,
                  "stable frame for \(state.title)")
        }
        render(view, as: "NoImages")
        scopes[0].performClick(nil)
        store("A new copy")
        check(emptyView.isHidden && !listScroll.isHidden && notice.isHidden, "new copy replaces illustration")
        check(visibleRows().first?.shortcut == 1 && compactPanel.frame == windowFrame, "first new item fits without resize")
        compactPanel.sendEvent(event(kVK_ANSI_Z, "z"))
        check(emptyView.state == .noMatches && !emptyView.isHidden, "empty search has its own state")
        check(compactPanel.frame == windowFrame, "search does not resize the window")
        render(view, as: "NoResults")
        compactPanel.sendEvent(event(53, "\u{1b}"))
        check(emptyView.isHidden && visibleRows().count == 1, "escape restores history")
        compactPanel.sendEvent(event(51, "\u{7f}"))
        check(!emptyView.isHidden && emptyView.state == .history && compactPanel.frame == windowFrame,
              "removing the last item returns to illustrated history")
        compactPanel.dismiss()

        let instant = History(board: board)
        check(instant.entries.isEmpty, "fresh session starts empty")
        let panel = Popup(history: instant, motion: off)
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
        func decision(_ front: pid_t?, unchanged: Bool = true, panel: Bool = false, busy: Bool = false,
                      expired: Bool = false) -> DirectPaste.Decision {
            DirectPaste.decision(target: 10, front: front, own: 11, unchanged: unchanged,
                                 panelOpen: panel, busy: busy, expired: expired)
        }
        check(decision(11) == .wait && decision(nil) == .wait, "wait for focus restoration")
        check(decision(10, busy: true) == .wait, "wait for click or modifiers to release")
        check(decision(10) == .post, "original target ready")
        check(decision(12) == .cancel, "never paste into another app")
        check(decision(10, unchanged: false) == .cancel, "cancel on new copy")
        check(decision(10, panel: true) == .cancel, "cancel on popup reopen")
        check(decision(10, expired: true) == .cancel, "delayed paste expires")
        let pair = DirectPaste.events()!
        check(pair.0.type == .keyDown && pair.1.type == .keyUp && pair.0.flags == .maskCommand &&
              pair.1.flags == .maskCommand && pair.0.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_ANSI_V),
              "create one Command-V pair without posting it")
        pickerTests()
        gifTests()
        settingsTests()
        print("PASS \(count) checks. Synthetic data only.")
    }
}
