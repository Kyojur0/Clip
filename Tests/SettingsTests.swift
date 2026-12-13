import AppKit
import Carbon.HIToolbox

extension ClipChecks {
    static func settingsTests() {
        let name = "ClipTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(1, forKey: "style")
        defaults.set(true, forKey: "hideHints")
        defaults.set(true, forKey: "comfortableRows")
        defaults.set(0, forKey: "duration")
        defaults.set(true, forKey: "mouseOnly")
        defaults.set("⌃B", forKey: "shortcutName")
        defaults.set(kVK_ANSI_B, forKey: "shortcutKey")
        defaults.set(controlKey, forKey: "shortcutMods")
        var p = ClipPreferences.load(from: defaults)
        check(p.theme == .light && p.comfortable && p.mouseOnly && !p.showHints, "old display settings migrate")
        check(p.shortcut.name == "⌃B" && p.motion.factor == 0, "migrate custom hotkey and Instant")
        p.accent = .violet
        p.limit = 25
        p.numbers = .holding
        p.directPaste = false
        p.hoverDelay = 175
        p.preferPlain = true
        p.capture.images = false
        p.save(to: defaults)
        check(ClipPreferences.load(from: defaults) == p, "settings persist separately from clipboard data")

        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let history = History(board: board)
        history.configure(p)
        let picture = Snapshot(image: (.png, StudioArt.sunset()))
        _ = picture.write(board, plain: false)
        history.capture()
        wait(0.1)
        check(history.entries.isEmpty, "disabled images excluded")
        p.capture.links = false
        history.configure(p)
        _ = Snapshot(text: "https://example.com").write(board, plain: false)
        history.capture()
        check(history.entries.isEmpty, "disabled links excluded")
        _ = Snapshot(text: "local test").write(board, plain: false)
        history.capture()
        check(history.entries.first?.data.text == "local test", "capture allowed text")
        p.capture.text = false
        history.configure(p)
        _ = Snapshot(text: "skip this").write(board, plain: false)
        p.capture.text = true
        history.configure(p)
        history.capture()
        check(history.entries.count == 1, "no backfill after capture was disabled")
        for i in 1...30 { history.insert(Entry(Snapshot(text: "item \(i)"))!) }
        check(history.entries.count == 25 && history.entries.last?.data.text == "item 6", "25 item limit")
        p.limit = 500
        history.configure(p)
        for i in 31...540 { history.insert(Entry(Snapshot(text: "item \(i)"))!) }
        check(history.entries.count == 500 && history.entries.last?.data.text == "item 41", "500 item limit")
        p.limit = 50
        history.configure(p)
        check(history.entries.count == 50 && history.entries.first?.data.text == "item 540", "reducing keeps newest")
        let panel = Popup(history: history, preferences: p, motion: Motion(milliseconds: 0, reduce: true))
        let rows = descendants(Card.self, in: panel.contentView!)
        check(rows.allSatisfy { $0.shortcut == nil }, "hold mode numbers absent by default")
        let body = panel.contentView as! ClipboardView
        body.updateModifiers(.command)
        check(rows.compactMap(\.shortcut).count == 9, "Command reveals shortcuts")
        body.updateModifiers([])
        check(rows.allSatisfy { $0.shortcut == nil }, "Command release hides shortcuts")
        var mode: Bool?
        panel.onPick = { _, plain, _ in mode = plain }
        panel.sendEvent(event(36, "\r"))
        check(mode == true, "prefer plain on normal pick")
        panel.sendEvent(event(36, "\r", .shift))
        check(mode == false, "Shift reverses preferred formatting")
        p.numbers = .off
        panel.apply(p)
        mode = nil
        panel.sendEvent(event(kVK_ANSI_1, "1", .command))
        check(mode == nil, "disabled quick paste ignores Cmd-number")

        let window = SettingsWindow(preferences: ClipPreferences(), shortcutAvailable: true)
        window.registerShortcut = { _ in true }
        var saved = ClipPreferences()
        window.onUpdate = { next in saved = next }
        let view = window.contentView!
        func control<T: NSControl>(_ id: String, _ type: T.Type) -> T {
            descendants(type, in: view).first { $0.identifier?.rawValue == id }!
        }
        func send(_ item: NSControl) {
            check(item.sendAction(item.action!, to: item.target), "bound control \(item.identifier?.rawValue ?? "")")
        }
        func tab(_ page: SettingsWindow.Section) {
            let tabs = control("sections", NSSegmentedControl.self)
            tabs.selectedSegment = page.rawValue
            send(tabs)
            check(window.section == page, "select \(page.label)")
        }
        func slider(_ id: String, _ value: Int) {
            let field = control(id, NSSlider.self)
            field.integerValue = value
            send(field)
        }
        func toggle(_ id: String) {
            let field = control(id, NSSwitch.self)
            field.state = field.state == .on ? .off : .on
            send(field)
        }
        let originalFrame = window.frame
        check(originalFrame.size.width >= 764 && view.bounds.height >= 630, "fixed-size settings frame")
        let previewSize = window.preview.clipboard.bounds.size
        check(previewSize == Popup.size, "preview preserves the original layout dimensions")
        check(window.preview.history.entries.count == 4, "preview has four sample clips")
        check(window.preview.history !== history, "preview history is separate")
        render(view, as: "Settings")
        let sampleRoot = window.preview.clipboard
        let clearSamples = descendants(NSButton.self, in: sampleRoot).first { $0.title == "Clear all" }!
        clearSamples.performClick(nil)
        check(window.preview.isEmpty && history.entries.count == 50, "preview Clear all is sample-only")
        window.preview.showHistory(true)
        window.preview.play()
        check(window.preview.history.entries.count == 4, "replay retains sample entries")
        send(control("Light", ThemeButton.self))
        send(control("violet", ColorButton.self))
        slider("Opacity", 82)
        slider("Text size", 18)
        toggle("Keyboard hints")
        let size = control("Row size", NSSegmentedControl.self)
        size.selectedSegment = 1
        send(size)
        let cards = descendants(Card.self, in: window.preview.clipboard)
        check(cards.count == 4 && cards.allSatisfy { $0.pointSize == 18 && !$0.compact && $0.accent == .violet }, "live row style")
        check(saved.theme == .light && !saved.showHints && saved.opacity == 82, "appearance controls save")
        check(window.preview.clipboard.preferences == saved, "preview receives actual settings")
        window.preview.showHistory(false)
        check(history.entries.count == 50 && window.preview.isEmpty, "sample clear cannot erase history")
        render(view, as: "SettingsLight")
        let beforeReset = saved
        send(control("reset", NSButton.self))
        check(saved == ClipPreferences(), "reset settings")
        send(control("reset", NSButton.self))
        check(saved == beforeReset, "undo reset")
        send(control("reset", NSButton.self))
        window.preview.showHistory(true)
        tab(.general)
        render(view, as: "SettingsGeneral")
        toggle("Paste directly")
        toggle("Prefer plain text")
        check(!saved.directPaste && saved.preferPlain, "paste preferences")
        window.registerShortcut = { _ in false }
        send(control("shortcut", NSButton.self))
        window.sendEvent(event(kVK_ANSI_B, "b", .control))
        check(saved.shortcut == .standard, "unavailable shortcut preserves old hotkey")
        window.registerShortcut = { _ in true }
        send(control("shortcut", NSButton.self))
        window.sendEvent(event(kVK_ANSI_B, "b", .control))
        check(saved.shortcut.name == "⌃B", "record shortcut with mock registration")
        tab(.motion)
        slider("Opening", 175)
        slider("Delay", 275)
        let spring = control("Spring", NSSegmentedControl.self)
        spring.selectedSegment = 2
        send(spring)
        check(saved.spring == .lively && saved.milliseconds == 175 && saved.hoverDelay == 275, "spring and timing")
        render(view, as: "SettingsMotion")
        send(control("hoverTest", NSButton.self))
        wait(0.4)
        check(descendants(Card.self, in: window.preview.clipboard).contains { $0.isExpanded && $0.entry.thumbnail != nil },
              "preview expands sample after delay")
        toggle("Expand on hover")
        check(!control("hoverTest", NSButton.self).isEnabled, "hover can be disabled")
        toggle("Animate Clip")
        check(saved.motion.factor == 0, "animation toggle")
        tab(.advanced)
        render(view, as: "SettingsAdvanced")
        toggle("Links")
        check(!saved.capture.links && !window.preview.history.entries.contains { $0.isLink }, "preview follows capture setting")
        send(control("samples", NSButton.self))
        check(window.preview.isEmpty, "clear sample action")
        send(control("samples", NSButton.self))
        check(window.preview.history.entries.count == 3, "restore only enabled samples")
        let limit = control("Maximum items", NSPopUpButton.self)
        window.confirmLimit = { _ in false }
        limit.selectItem(at: 0)
        send(limit)
        check(saved.limit == 100 && limit.indexOfSelectedItem == 2, "decline history truncation")
        window.confirmLimit = { _ in true }
        limit.selectItem(at: 0)
        send(limit)
        check(saved.limit == 25, "accept lower limit")
        check(originalFrame == window.frame, "window stays fixed across tabs")
        check(board.string(forType: .string) == "skip this" && history.entries.count == 50, "preview left real model and board alone")
    }
}
