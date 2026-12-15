import AppKit

extension ClipChecks {
    static func pickerTests() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let history = History(board: board)
        let rich = NSAttributedString(string: "last Train", attributes: [.font: NSFont.boldSystemFont(ofSize: 14)])
        let rtf = rich.rtf(from: NSRange(location: 0, length: rich.length), documentAttributes: [:])!
        let first = Entry(Snapshot(text: rich.string, extras: [.rtf: rtf]))!
        let second = Entry(Snapshot(text: "Tokyo Station"))!
        let photo = Entry(Snapshot(image: (.png, StudioArt.sunset())))!
        for item in [photo, second, first] { history.insert(item) }
        check(Glyph.catalog[.emoji]!.count > 1800, "full offline emoji")
        check(Glyph.catalog[.symbols]!.count > 150, "special characters")
        check(Glyph.catalog[.kaomoji]!.count >= 30, "kaomoji")
        let panel = Popup(history: history, motion: Motion(milliseconds: 0, reduce: true))
        let view = panel.contentView as! ClipboardView
        var result: Entry?
        panel.onPick = { entry, plain, _ in
            result = entry
            check(history.select(entry, plain: plain), "write private pasteboard")
        }
        func send(_ code: Int, _ s: String = "", _ flags: NSEvent.ModifierFlags = []) {
            panel.sendEvent(event(code, s, flags))
        }
        func button(_ name: String) -> NSButton {
            descendants(NSButton.self, in: view).first { $0.title == name && !$0.isHiddenOrHasHiddenAncestor }!
        }
        func press(_ name: String) { button(name).performClick(nil) }
        panel.show(for: nil)
        let frame = panel.frame
        send(48)
        check(view.tabs.selected == .emoji && panel.frame == frame, "tab switches to emoji without resizing")
        render(view, as: "Emoji")
        view.picker.tone.selectItem(at: 3)
        view.picker.search("waving hand")
        check(view.picker.selectedValue == "👋🏽", "tone variant")
        send(36)
        check(board.string(forType: .string) == "👋🏽" && !panel.isVisible, "emoji paste")
        panel.show(for: nil)
        check(view.tabs.selected == .clipboard, "reopen on history")
        press("Emoji")
        render(view, as: "EmojiRecent")
        send(126)
        check(view.picker.selectedValue == "👋🏽", "session recent")
        press("Symbols")
        render(view, as: "Symbols")
        send(35, "pound")
        check(view.picker.selectedValue == "£", "type to search symbols")
        send(36)
        check(result?.data.text == "£", "paste symbol")
        panel.show(for: nil)
        send(48, "", .shift)
        check(view.tabs.selected == .gifs && panel.frame.size == frame.size, "shift tab wraps to GIFs")
        send(48, "", .shift)
        render(view, as: "Kaomoji")
        check(view.tabs.selected == .kaomoji, "shift tab moves from GIFs to kaomoji")
        view.picker.search("shrug")
        send(36)
        check(result?.data.text == "¯\\_(ツ)_/¯", "kaomoji paste")
        check(history.entries.count == 3, "picker leaves history intact")
        panel.show(for: nil)
        press("Aa  Transform")
        render(view, as: "Transform")
        check(view.sheet?.source === first, "transform sheet")
        send(126)
        send(126)
        send(36)
        check(
            result?.data.text == "LAST TRAIN" && board.data(forType: .rtf) == nil,
            "uppercase without stale formatting")
        check(first.data.extras[.rtf] == rtf && history.entries.first === first, "preserve original rich clip")
        check(TextConversion.lower.convert("AB") == "ab", "lowercase")
        check(TextConversion.title.convert("new YORK") == "New York", "title case")
        check(TextConversion.plain.convert("new YORK") == "new YORK", "plain")
        panel.show(for: nil)
        press("Select")
        send(125)
        send(49, " ")
        send(126)
        send(49, " ")
        check(view.batch.count == 2 && view.batch.first === second, "selection order")
        render(view, as: "Multi")
        press("Links")
        check(view.batch.count == 2, "filter preserves selection")
        press("All")
        send(36)
        check(board.string(forType: .string) == "Tokyo Station\nlast Train", "paste joined text")
        check(board.data(forType: .rtf) != nil, "combined rich text")
        check(
            ClipJoin.comma.compose([second, first], plain: true)?.data.text == "Tokyo Station, last Train",
            "comma join")
        check(
            ClipJoin.space.compose([first, second], plain: true)?.data.text == "last Train Tokyo Station",
            "space join")
        let mixed = ClipJoin.line.compose([first, photo, second], plain: false)!
        check(mixed.data.write(board, plain: false), "mixed write")
        let doc = NSAttributedString(rtfd: board.data(forType: .rtfd)!, documentAttributes: nil)!
        check(doc.containsAttachments && doc.string == "last Train\n\u{fffc}\nTokyo Station", "mixed RTFD order")
        check(board.string(forType: .string) == "last Train\nTokyo Station", "plain fallback")
        check(view.batch.isEmpty && !view.selecting, "reset selection")
        panel.show(for: nil)
        press("Select")
        send(49, " ")
        history.remove(history.entries.first!)
        check(view.batch.isEmpty, "removed items deselected")
        send(53)
        check(!view.selecting && panel.isVisible, "Escape cancels multi")
        panel.dismiss()

        history.clear()
        history.insert(first)
        history.insert(second)
        panel.show(for: nil)
        let card = descendants(Card.self, in: view).first { $0.entry === first }!
        func click(_ local: NSPoint, modifiers: NSEvent.ModifierFlags = []) {
            let point = card.convert(local, to: nil)
            for type: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
                panel.sendEvent(
                    NSEvent.mouseEvent(
                        with: type, location: point, modifierFlags: modifiers,
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                        context: nil, eventNumber: 0, clickCount: 1, pressure: 0)!)
            }
        }
        click(NSPoint(x: card.transformRect.midX, y: card.bounds.midY))
        check(view.sheet?.source === first, "Aa button targets clicked row")
        send(53)
        check(view.sheet == nil && panel.isVisible, "Escape dismisses only transform sheet")
        click(NSPoint(x: 70, y: card.bounds.midY), modifiers: .command)
        check(view.batch.first === first && view.batch.count == 1, "Command-click starts selection")
        click(NSPoint(x: 70, y: card.bounds.midY))
        check(view.batch.isEmpty, "click toggles selection")
        press("Cancel")
        press("Emoji")
        let grid = view.picker.scroll
        let scrollFrame = panel.frame
        for tab in [ClipTab.symbols, .kaomoji, .emoji] {
            view.tabs.choose(tab)
            let doc = grid.documentView!
            check(!grid.hasHorizontalScroller && doc.frame.width <= grid.contentSize.width, "vertical-only picker")
            check(doc.frame.height > 5 * grid.contentSize.height, "long continuous catalogue")
            let start = view.picker.selectedValue
            grid.contentView.scroll(to: NSPoint(x: 0, y: 875))
            check(
                grid.documentVisibleRect.minY > 800 && view.picker.selectedValue != start,
                "scroll updates visible selection")
            let menu = view.picker.category
            menu.selectItem(at: menu.numberOfItems - 1)
            menu.sendAction(menu.action!, to: menu.target)
            check(grid.documentVisibleRect.minY > 875, "jump to later section")
            check(menu.indexOfSelectedItem == menu.numberOfItems - 1, "category jump retains chosen section")
            let cells = descendants(NSButton.self, in: doc)
            check(cells.count < 110, "only viewport cells allocated")
            check(
                cells.contains {
                    !$0.isHidden && $0.frame.intersects(grid.documentVisibleRect)
                        && $0.title == view.picker.selectedValue
                }, "visible result after cell reuse")
            render(view, as: "Scrolled" + tab.rawValue)
            view.picker.search("")
            check(
                grid.documentVisibleRect.minY == 0 && panel.frame == scrollFrame,
                "restore vertical origin without resizing")
        }
        check(Set(Glyph.catalog[.symbols]!.map(\.value)).count > 2600, "extended symbol pack")
        check(Set(Glyph.catalog[.kaomoji]!.map(\.value)).count > 1600, "extended kaomoji pack")
        let initial = view.picker.selectedValue
        send(121)
        check(view.picker.selectedValue != initial, "Page Down moves to next character page")
        send(116)
        check(view.picker.selectedValue == initial, "Page Up restores page")
        view.picker.search("unmatched-example-9999")
        check(view.picker.selectedValue == nil, "empty character search has no selection")
        send(36)
        check(panel.isVisible, "empty search cannot paste a hidden selection")
        panel.dismiss()
        var prefs = ClipPreferences()
        prefs.theme = .light
        prefs.directPaste = false
        panel.apply(prefs)
        panel.show(for: nil)
        press("Symbols")
        render(view, as: "SymbolsLight")
        view.picker.search("infinity")
        send(36)
        check(board.string(forType: .string) == "∞", "copy-only symbols work")
        let before = board.changeCount
        let preview = SettingsPreview(preferences: prefs)
        preview.clipboard.tabs.choose(.emoji)
        preview.clipboard.picker.commit()
        check(board.changeCount == before && preview.history.entries.count == 4, "settings picker stays isolated")
        panel.dismiss()
        for sample in GIFItem.samples("").prefix(5) {
            history.insert(Entry(Snapshot(image:(PasteType("com.compuserve.gif"),try! Data(contentsOf:sample.full))))!)
        }
        panel.show(for:nil)
        press("Images")
        render(view,as:"Gallery")
        let gallery=descendants(Card.self,in:view).filter{$0.gallery}
        check(gallery.count==5 && Set(gallery.map{$0.frame.minX}).count==2,"two gallery columns")
        check(gallery.allSatisfy{$0.entry.details.contains("×")},"image metadata")
        send(124)
        check(gallery.first{$0.selected}?.frame.minX == gallery.map{$0.frame.minX}.max(),"right selects adjacent thumbnail")
        send(125)
        check(gallery.first{$0.selected}!.frame.minY>0,"down moves one gallery row")
        press("All")
        check(gallery.allSatisfy{!$0.gallery && $0.frame.width>400},"full width restored")
        panel.dismiss()
    }
}
