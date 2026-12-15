import AppKit
import ApplicationServices

final class SettingsWindow: NSWindow, NSWindowDelegate {
    enum Section: Int, CaseIterable {
        case general, appearance, motion, advanced
        var label: String { ["General", "Appearance", "Motion", "Advanced"][rawValue] }
        var icon: String { ["slider.horizontal.3", "paintbrush", "wind", "gearshape"][rawValue] }
    }

    private let canvas = FlippedView()
    private let pages = Section.allCases.map { _ in FlippedView() }
    private let tabs = NSSegmentedControl(labels: Section.allCases.map(\.label), trackingMode: .selectOne,
                                          target: nil, action: nil)
    private var wells = [NSView]()
    private var rules = [NSView]()
    private var actions = [ObjectIdentifier: (NSControl) -> Void]()
    private var updates = [(ClipPreferences) -> Void]()
    private var recording = false
    private var available: Bool
    private var previous: ClipPreferences?
    private var hoverReset: Timer?
    private let shortcut = NSButton()
    private let reset = NSButton()
    private let access = NSButton()
    private let hoverTest = NSButton()
    private let onlineGIFs = NSButton()
    private let clearSamples = NSButton()
    private let shortcutHint = NSTextField(labelWithString: "")
    private let springHint = NSTextField(wrappingLabelWithString: "")
    private let pasteHint = NSTextField(wrappingLabelWithString: "")
    private let limitHint = NSTextField(wrappingLabelWithString: "")
    private let themes = [ClipTheme.light, .dark, .system].map(ThemeButton.init)
    private let colors = ClipAccent.allCases.map(ColorButton.init)
    private(set) var preferences: ClipPreferences
    private(set) var section: Section = .appearance
    let preview: SettingsPreview
    var registerShortcut: ((Shortcut) -> Bool)?
    var confirmLimit: ((Int) -> Bool)?
    var onUpdate: ((ClipPreferences) -> Void)?

    init(preferences: ClipPreferences, shortcutAvailable: Bool) {
        self.preferences = preferences
        self.available = shortcutAvailable
        preview = SettingsPreview(preferences: preferences)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 764, height: 632),
                   styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        title = "Clip Settings"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isRestorable = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        delegate = self
        canvas.wantsLayer = true
        contentView = canvas
        let badge = NSView(frame: NSRect(x: 323, y: 15, width: 22, height: 22))
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 6
        badge.layer?.backgroundColor = NSColor(clipRGB: 0x387fec).cgColor
        let logo = NSImageView(frame: badge.bounds.insetBy(dx: 3, dy: 3))
        logo.image = NSImage(systemSymbolName: "list.clipboard", accessibilityDescription: "Clip")
        logo.contentTintColor = .white
        logo.imageScaling = .scaleProportionallyUpOrDown
        badge.addSubview(logo)
        canvas.addSubview(badge)
        label("Clip Settings", in: canvas, frame: NSRect(x: 351, y: 17, width: 115, height: 21), size: 14, weight: .semibold)
        button(reset, "Reset", in: canvas, frame: NSRect(x: 622, y: 12, width: 124, height: 29),
               id: "reset", action: #selector(restoreDefaults))
        reset.isBordered = false
        reset.image = NSImage(systemSymbolName: "arrow.counterclockwise", accessibilityDescription: nil)
        reset.imagePosition = .imageLeading
        reset.alignment = .center
        reset.toolTip = "Restore Clip settings to their defaults"
        tabs.frame = NSRect(x: 125, y: 52, width: 514, height: 36)
        tabs.segmentStyle = .rounded
        tabs.target = self
        tabs.action = #selector(switchPage)
        tabs.identifier = NSUserInterfaceItemIdentifier("sections")
        tabs.setAccessibilityLabel("Settings sections")
        for item in Section.allCases {
            tabs.setWidth([112, 148, 110, 134][item.rawValue], forSegment: item.rawValue)
            let image = NSImage(systemSymbolName: item.icon, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 13, weight: .regular))
            tabs.setImage(image, forSegment: item.rawValue)
        }
        canvas.addSubview(tabs)
        line(in: canvas, frame: NSRect(x: 0, y: 101, width: 764, height: 1))
        for page in pages {
            page.frame = NSRect(x: 23, y: 122, width: 340, height: 486)
            page.wantsLayer = true
            canvas.addSubview(page)
        }
        canvas.addSubview(preview)
        buildAppearance()
        buildGeneral()
        buildMotion()
        buildAdvanced()
        preview.onStateChange = { [weak self] in self?.updateSamples() }
        render()
        select(available ? .appearance : .general)
        center()
    }

    @discardableResult
    private func label(_ text: String, in parent: NSView, frame: NSRect, size: CGFloat = 13,
                       weight: NSFont.Weight = .regular) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.frame = frame
        field.font = .systemFont(ofSize: size, weight: weight)
        parent.addSubview(field)
        return field
    }

    private func note(_ value: NSTextField, in page: NSView, y: CGFloat, height: CGFloat = 44) {
        value.frame = NSRect(x: 3, y: y, width: 334, height: height)
        value.font = .systemFont(ofSize: 12)
        value.textColor = .secondaryLabelColor
        page.addSubview(value)
    }

    private func heading(_ name: String, _ page: NSView, _ y: CGFloat) {
        label(name, in: page, frame: NSRect(x: 3, y: y, width: 330, height: 19), weight: .semibold)
    }

    private func line(in view: NSView, frame: NSRect) {
        let hairline = NSView(frame: frame)
        hairline.wantsLayer = true
        view.addSubview(hairline)
        rules.append(hairline)
    }

    private func group(in page: NSView, y: CGFloat, labels: [String]) -> FlippedView {
        let box = FlippedView(frame: NSRect(x: 0, y: y, width: 340, height: CGFloat(52 * labels.count)))
        box.wantsLayer = true
        box.layer?.cornerRadius = 12
        box.layer?.cornerCurve = .continuous
        box.layer?.borderWidth = 0.7
        wells.append(box)
        page.addSubview(box)
        for (n, name) in labels.enumerated() {
            let top = CGFloat(n * 52)
            if n > 0 { line(in: box, frame: NSRect(x: 14, y: top, width: 312, height: 1)) }
            if !name.isEmpty {
                label(name, in: box, frame: NSRect(x: 14, y: top + 17, width: 167, height: 20))
            }
        }
        return box
    }

    private func button(_ item: NSButton, _ title: String, in parent: NSView, frame: NSRect, id: String, action: Selector) {
        item.frame = frame
        item.identifier = NSUserInterfaceItemIdentifier(id)
        item.bezelStyle = .rounded
        item.title = title
        item.target = self
        item.action = action
        parent.addSubview(item)
    }

    /// Action blocks capture only values and the control supplied by AppKit.
    /// The window owns the bindings, never the other way around.
    private func bind<T: NSControl, Value>(_ control: T, in box: NSView, id: String, name: String,
                    path: WritableKeyPath<ClipPreferences, Value>, read: @escaping (T) -> Value,
                    write: @escaping (T, Value, ClipPreferences) -> Void) {
        control.identifier = NSUserInterfaceItemIdentifier(id)
        control.setAccessibilityLabel(name)
        control.target = self
        control.action = #selector(changeControl(_:))
        box.addSubview(control)
        actions[ObjectIdentifier(control)] = { [weak self] source in
            guard let self, let field = source as? T else { return }
            var next = self.preferences
            next[keyPath: path] = read(field)
            self.commit(next)
        }
        updates.append { [weak control] value in
            if let control { write(control, value[keyPath: path], value) }
        }
    }

    @objc private func changeControl(_ sender: NSControl) {
        actions[ObjectIdentifier(sender)]?(sender)
    }

    private func toggle(_ name: String, _ path: WritableKeyPath<ClipPreferences, Bool>, _ box: NSView, _ row: Int) {
        let control = NSSwitch(frame: NSRect(x: 282, y: row*52+13, width: 44, height: 26))
        bind(control, in: box, id: name, name: name, path: path, read: { $0.state == .on }) {
            field, value, _ in field.state = value ? .on : .off
        }
    }

    private func option<T: Equatable>(_ name: String, _ path: WritableKeyPath<ClipPreferences, T>,
                    _ values: [T], _ titles: [String], _ box: NSView, _ row: Int) {
        let field = NSPopUpButton(frame: NSRect(x: 160, y: row*52+11, width: 168, height: 30))
        field.addItems(withTitles: titles)
        bind(field, in: box, id: name, name: name, path: path, read: { values[$0.indexOfSelectedItem] }) {
            control, value, _ in control.selectItem(at: values.firstIndex(of: value) ?? 0)
        }
    }

    private func slider(_ name: String, _ path: WritableKeyPath<ClipPreferences, Int>,
                        _ range: ClosedRange<Int>, step: Int = 1, unit: String, box: NSView, row: Int) {
        let field = NSSlider(value: 0, minValue: Double(range.lowerBound), maxValue: Double(range.upperBound),
                             target: nil, action: nil)
        field.frame = NSRect(x: 108, y: row*52+14, width: 157, height: 24)
        field.isContinuous = true
        let valueLabel = label("", in: box, frame: NSRect(x: 265, y: row*52+17, width: 60, height: 20), size: 12)
        valueLabel.alignment = .right
        valueLabel.textColor = .secondaryLabelColor
        bind(field, in: box, id: name, name: name, path: path, read: {
            Int(($0.doubleValue / Double(step)).rounded()) * step
        }) { slider, value, config in
            slider.integerValue = value
            slider.trackFillColor = config.accent.base
            slider.isEnabled = (path != \.milliseconds || config.motion.factor > 0) && (path != \.hoverDelay || config.hover)
            valueLabel.stringValue = "\(value)\(unit)"
        }
    }

    private func buildAppearance() {
        let page = pages[Section.appearance.rawValue]
        heading("Theme", page, 0)
        for (i, tile) in themes.enumerated() {
            tile.frame = NSRect(x: i * 115, y: 23, width: 110, height: 98)
            bind(tile, in: page, id: tile.theme.name, name: tile.theme.name + " theme", path: \.theme, read: { $0.theme }) {
                control, value, config in
                control.chosen = control.theme == value
                control.accent = config.accent
                control.setAccessibilityValue(control.chosen ? "Selected" : "Not selected")
                control.needsDisplay = true
            }
        }
        heading("Accent colour", page, 136)
        let palette = group(in: page, y: 160, labels: [""])
        for (i, swatch) in colors.enumerated() {
            swatch.frame = NSRect(x: 10+40*i, y: 6, width: 40, height: 40)
            bind(swatch, in: palette, id: swatch.color.rawValue, name: swatch.color.rawValue + " accent",
                 path: \.accent, read: { $0.color }) { control, value, _ in
                control.chosen = control.color == value
                control.setAccessibilityValue(control.chosen ? "Selected" : "Not selected")
                control.needsDisplay = true
            }
        }
        heading("Clipboard", page, 237)
        let box = group(in: page, y: 262, labels: ["Row size", "Text size", "Opacity", "Keyboard hints"])
        let rows = NSSegmentedControl(labels: ["Compact", "Comfortable"], trackingMode: .selectOne, target: nil, action: nil)
        rows.frame = NSRect(x: 121, y: 11, width: 207, height: 30)
        bind(rows, in: box, id: "Row size", name: "Row size", path: \.comfortable,
             read: { $0.selectedSegment == 1 }) { field, value, _ in field.selectedSegment = value ? 1 : 0 }
        slider("Text size", \.fontSize, 13...20, unit: " pt", box: box, row: 1)
        slider("Opacity", \.opacity, 65...100, unit: "%", box: box, row: 2)
        toggle("Keyboard hints", \.showHints, box, 3)
    }

    private func buildGeneral() {
        let page = pages[Section.general.rawValue]
        heading("Opening Clip", page, 0)
        let first = group(in: page, y: 25, labels: ["Shortcut", "Open beside"])
        button(shortcut, "", in: first, frame: NSRect(x: 162, y: 9, width: 167, height: 34),
               id: "shortcut", action: #selector(record))
        shortcut.setAccessibilityLabel("Change shortcut")
        option("Open beside", \.mouseOnly, [false, true], ["Text cursor", "Mouse pointer"], first, 1)
        note(shortcutHint, in: page, y: 137, height: 32)
        heading("Pasting", page, 175)
        let paste = group(in: page, y: 200, labels: ["Paste directly", "Prefer plain text", "Numbered shortcuts"])
        toggle("Paste directly", \.directPaste, paste, 0)
        toggle("Prefer plain text", \.preferPlain, paste, 1)
        option("Numbered shortcuts", \.numbers, NumberMode.allCases, NumberMode.allCases.map(\.name), paste, 2)
        note(pasteHint, in: page, y: 365, height: 57)
        let permission = group(in: page, y: 433, labels: ["Accessibility"])
        button(access, "Allow…", in: permission, frame: NSRect(x: 170, y: 10, width: 159, height: 32),
               id: "access", action: #selector(enableAccess))
        access.toolTip = "Allow direct paste and text cursor positioning"
    }

    private func buildMotion() {
        let page = pages[Section.motion.rawValue]
        heading("Transitions", page, 0)
        let transitions = group(in: page, y: 25, labels: ["Animate Clip", "Opening", "Spring"])
        toggle("Animate Clip", \.animations, transitions, 0)
        slider("Opening", \.milliseconds, 50...320, unit: " ms", box: transitions, row: 1)
        let spring = NSSegmentedControl(labels: Spring.allCases.map(\.name), trackingMode: .selectOne, target: nil, action: nil)
        spring.frame = NSRect(x: 100, y: 115, width: 228, height: 30)
        bind(spring, in: transitions, id: "Spring", name: "Spring", path: \.spring,
             read: { Spring.allCases[$0.selectedSegment] }) { field, value, config in
            field.selectedSegment = value.rawValue
            field.isEnabled = config.motion.factor > 0
        }
        note(springHint, in: page, y: 191)
        heading("Hover previews", page, 236)
        let previews = group(in: page, y: 261, labels: ["Expand on hover", "Delay"])
        toggle("Expand on hover", \.hover, previews, 0)
        slider("Delay", \.hoverDelay, 100...1000, step: 25, unit: " ms", box: previews, row: 1)
        let hint = NSTextField(wrappingLabelWithString: "Pause over the sample image or test the delay here. Space can still expand a selected clip.")
        note(hint, in: page, y: 376)
        button(hoverTest, "Test hover timing", in: page, frame: NSRect(x: 0, y: 432, width: 340, height: 41),
               id: "hoverTest", action: #selector(testHover))
        hoverTest.image = NSImage(systemSymbolName: "play.fill", accessibilityDescription: nil)
        hoverTest.imagePosition = .imageLeading
    }

    private func buildAdvanced() {
        let page = pages[Section.advanced.rawValue]
        heading("Capture", page, 0)
        let capture = group(in: page, y: 25, labels: ["Text", "Links", "Images"])
        toggle("Text", \.capture.text, capture, 0)
        toggle("Links", \.capture.links, capture, 1)
        toggle("Images", \.capture.images, capture, 2)
        note(NSTextField(wrappingLabelWithString: "Capture changes apply to new copies. Existing history stays available."), in: page, y: 191)
        heading("History", page, 248)
        let box = group(in: page, y: 273, labels: ["Maximum items", "Sample history"])
        option("Maximum items", \.limit, ClipPreferences.limits, ClipPreferences.limits.map { String($0) }, box, 0)
        button(clearSamples, "Clear samples", in: box, frame: NSRect(x: 160, y: 62, width: 169, height: 32),
               id: "samples", action: #selector(switchSamples))
        note(limitHint, in: page, y: 389, height: 49)
        let online = group(in: page, y: 433, labels: ["Online GIFs"])
        button(onlineGIFs, GIFAccess.enabled ? "KLIPY · On…" : "Set up KLIPY…", in: online,
               frame: NSRect(x: 160, y: 10, width: 169, height: 32), id: "onlineGIFs", action: #selector(configureGIFs))
    }

    @objc func configureGIFs() {
        select(.advanced)
        let alert = NSAlert()
        alert.messageText = "Online GIFs with KLIPY"
        alert.informativeText = "Clip uses offline samples until you enable KLIPY. When online, KLIPY receives GIF searches and selections. Your clipboard history stays on this Mac. The app key is saved in your login Keychain."
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 26))
        field.placeholderString = GIFAccess.enabled ? "Replacement KLIPY app key" : "KLIPY app key"
        field.setAccessibilityLabel("KLIPY app key")
        alert.accessoryView = field
        alert.addButton(withTitle: "Enable")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Get a key…")
        if GIFAccess.enabled { alert.addButton(withTitle: "Disable and remove key") }
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: self) { [weak self] result in
            guard let self else { return }
            let key = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            field.stringValue = ""
            if result == .alertThirdButtonReturn {
                NSWorkspace.shared.open(URL(string: "https://partner.klipy.com/")!)
                return
            }
            let remove = result.rawValue == NSApplication.ModalResponse.alertFirstButtonReturn.rawValue + 3
            guard result == .alertFirstButtonReturn || remove else { return }
            let valid = !key.isEmpty && key.count <= 512 && !key.contains(where: { $0.isWhitespace })
            let success = (remove || valid) && GIFAccess.save(remove ? nil : key)
            self.onlineGIFs.title = GIFAccess.enabled ? "KLIPY · On…" : "Set up KLIPY…"
            if !success {
                let error = NSAlert()
                error.messageText = !remove && !valid ? "Enter a valid app key." : "Couldn’t update the login Keychain."
                error.beginSheetModal(for: self)
            }
        }
    }

    private func commit(_ next: ClipPreferences, undo: ClipPreferences? = nil) {
        guard next != preferences || !available else { render(); return }
        if next.limit < preferences.limit && confirmLimit?(next.limit) == false { render(); return }
        if next.shortcut != preferences.shortcut || (!available && recording) {
            guard registerShortcut?(next.shortcut) == true else {
                render()
                select(.general)
                finish("Shortcut already in use. Try another.")
                return
            }
            available = true
        }
        let replay = next.spring != preferences.spring || next.mouseOnly != preferences.mouseOnly ||
                     next.animations != preferences.animations
        previous = undo
        preferences = next
        cancelTest()
        render()
        onUpdate?(next)
        if replay { preview.play() }
    }

    private func render() {
        let p = preferences
        appearance = p.theme.appearance
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let stroke = NSColor(white: dark ? 1 : 0, alpha: dark ? 0.085 : 0.10).cgColor
        backgroundColor = NSColor(clipRGB: dark ? 0x202023 : 0xf5f5f7)
        canvas.layer?.backgroundColor = backgroundColor.cgColor
        for well in wells {
            well.layer?.backgroundColor = NSColor(clipRGB: dark ? 0x2b2b2e : 0xffffff).cgColor
            well.layer?.borderColor = stroke
        }
        rules.forEach { $0.layer?.backgroundColor = stroke }
        updates.forEach { $0(p) }
        reset.title = previous == nil ? "Reset" : "Undo reset"
        let resetWidth: CGFloat = previous == nil ? 74 : 112
        reset.frame = NSRect(x: 750 - resetWidth, y: 12, width: resetWidth, height: 29)
        reset.toolTip = previous == nil ? "Restore default settings" : "Restore previous settings"
        reset.contentTintColor = .secondaryLabelColor
        finish()
        updateAccess()
        springHint.stringValue = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ?
            "Reduce Motion is enabled in macOS." :
            (p.animations ? "Use Replay to compare opening speeds." : "Opening and selection are instant.")
        hoverTest.isEnabled = p.hover && p.capture.images
        hoverTest.bezelColor = p.accent.base
        hoverTest.toolTip = p.capture.images ? nil : "Enable image capture to preview an image."
        limitHint.stringValue = "Keep up to \(p.limit) items in memory, including sensitive text. The oldest copies drop off first."
        preview.apply(p)
        updateSamples()
    }

    @objc private func switchPage() {
        if let page = Section(rawValue: tabs.selectedSegment) { select(page) }
    }

    func select(_ next: Section) {
        finish()
        cancelTest()
        section = next
        tabs.selectedSegment = next.rawValue
        for (index, page) in pages.enumerated() { page.isHidden = index != next.rawValue }
        if isVisible { preferences.motion.reveal(pages[next.rawValue]) }
    }

    @objc private func restoreDefaults() {
        if let previous {
            commit(previous)
        } else {
            commit(ClipPreferences(), undo: preferences)
        }
    }

    @objc private func switchSamples() {
        preview.showHistory(preview.isEmpty)
        preview.play()
    }

    private func updateSamples() {
        clearSamples.title = preview.isEmpty ? "Restore samples" : "Clear samples"
        clearSamples.isEnabled = preferences.capture.enabled
        clearSamples.contentTintColor = preview.isEmpty ? .labelColor : .systemRed
    }

    private func cancelTest() {
        hoverReset?.invalidate()
        hoverReset = nil
        hoverTest.title = "Test hover timing"
    }

    @objc private func testHover() {
        cancelTest()
        hoverTest.title = "Waiting \(preferences.hoverDelay) ms…"
        preview.testHover { [weak self] in self?.hoverTest.title = "Expanded" }
        hoverReset = Timer.scheduledTimer(withTimeInterval: Double(preferences.hoverDelay) / 1000 + 1.5,
                                          repeats: false) { [weak self] _ in self?.cancelTest() }
    }

    @objc private func enableAccess() { DirectPaste.requestAccess() }

    func updateAccess() {
        let enabled = DirectPaste.authorized
        if preferences.directPaste && !enabled {
            pasteHint.stringValue = "Copy only until you allow Clip in Accessibility. Press ⌘V to paste manually."
        } else {
            pasteHint.stringValue = (preferences.directPaste ? "Choosing a clip pastes it directly." : "Choosing a clip copies it for manual pasting.")
                + (preferences.preferPlain ? " Hold Shift for original formatting." : " Hold Shift for plain text.")
        }
        access.title = enabled ? "Enabled" : "Allow…"
        access.isEnabled = !enabled
    }

    @objc private func record() {
        if recording { finish(); return }
        recording = true
        shortcut.title = "Press shortcut…"
        shortcutHint.stringValue = "Include ⌘, ⌥ or ⌃. Press Esc to cancel."
    }

    private func finish(_ message: String? = nil) {
        recording = false
        shortcut.title = available ? preferences.shortcut.name : "Choose shortcut"
        shortcutHint.stringValue = message ?? (available ? "Click the shortcut to change it." : "Shortcut unavailable. Choose another.")
    }

    func showSettings() {
        render()
        if !available { select(.general) }
        NSApp.activate()
        makeKeyAndOrderFront(nil)
    }

    override func sendEvent(_ event: NSEvent) {
        if recording && event.type == .keyDown {
            if event.keyCode == 53 { finish() }
            else if let value = Shortcut(event: event) {
                var new = preferences
                new.shortcut = value
                commit(new)
            } else { shortcutHint.stringValue = "Choose another key with ⌘, ⌥ or ⌃." }
            return
        }
        if preview.handle(event) { return }
        super.sendEvent(event)
    }

    func windowDidResignKey(_ notification: Notification) { finish() }

    func windowWillClose(_ notification: Notification) {
        finish()
        cancelTest()
        preview.clipboard.resetInteraction()
        if NSApp.isActive { NSApp.hide(nil) }
    }
}
