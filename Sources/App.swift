import AppKit
import ApplicationServices

final class SettingsWindow: NSWindow, NSWindowDelegate {
    private let hotkey: HotKey
    private let shortcut = NSButton()
    private let hint = NSTextField(labelWithString: "")
    private let timing = NSTextField(labelWithString: "")
    private let access = NSButton()
    private var recording = false
    var onUpdate: (() -> Void)?

    init(hotkey: HotKey) {
        self.hotkey = hotkey
        super.init(contentRect: NSRect(x: 0, y: 0, width: 444, height: 444),
                   styleMask: [.titled, .closable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isRestorable = false
        title = "Clip Settings"
        delegate = self
        let form = FlippedView(frame: contentView!.bounds)
        contentView = form
        let prefs = UserDefaults.standard
        func label(_ text: String, y: CGFloat) {
            let field = NSTextField(labelWithString: text)
            field.font = .systemFont(ofSize: 13, weight: .medium)
            field.frame = NSRect(x: 24, y: y + 6, width: 125, height: 20)
            form.addSubview(field)
        }
        func button(_ item: NSButton, _ title: String, x: CGFloat, y: CGFloat, width: CGFloat, action: Selector) {
            item.frame = NSRect(x: x, y: y, width: width, height: 32)
            item.bezelStyle = .rounded
            item.title = title
            item.target = self
            item.action = action
            form.addSubview(item)
        }
        label("Shortcut", y: 20)
        button(shortcut, "", x: 145, y: 20, width: 162, action: #selector(record))
        button(NSButton(), "Reset", x: 310, y: 20, width: 110, action: #selector(resetShortcut))
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.frame = NSRect(x: 149, y: 55, width: 282, height: 20)
        form.addSubview(hint)
        label("Motion", y: 83)
        let slider = NSSlider(value: Double(prefs.object(forKey: "duration") as? Int ?? Motion.standard), minValue: 0, maxValue: 320,
                              target: self, action: #selector(duration(_:)))
        slider.frame = NSRect(x: 147, y: 88, width: 194, height: 22)
        slider.isContinuous = true
        form.addSubview(slider)
        timing.frame = NSRect(x: 345, y: 89, width: 70, height: 20)
        timing.alignment = .right
        form.addSubview(timing)
        displayTiming(slider.integerValue)
        label("Appearance", y: 133)
        let themes = NSSegmentedControl(labels: ["Dark", "Light", "System"], trackingMode: .selectOne,
                                        target: self, action: #selector(theme(_:)))
        themes.frame = NSRect(x: 147, y: 133, width: 271, height: 29)
        themes.selectedSegment = prefs.integer(forKey: "style")
        form.addSubview(themes)
        label("Row size", y: 183)
        let density = NSSegmentedControl(labels: ["Compact", "Comfortable"], trackingMode: .selectOne,
                                         target: self, action: #selector(changeDensity(_:)))
        density.frame = NSRect(x: 147, y: 183, width: 271, height: 29)
        density.selectedSegment = prefs.bool(forKey: "comfortableRows") ? 1 : 0
        density.setAccessibilityLabel("Row size")
        form.addSubview(density)
        label("Open beside", y: 233)
        let location = NSPopUpButton(frame: NSRect(x: 145, y: 234, width: 275, height: 29))
        location.addItems(withTitles: ["Text cursor or mouse pointer", "Mouse pointer only"])
        location.selectItem(at: prefs.bool(forKey: "mouseOnly") ? 1 : 0)
        location.target = self
        location.action = #selector(position(_:))
        form.addSubview(location)
        label("Direct paste", y: 281)
        button(access, "", x: 145, y: 281, width: 275, action: #selector(enable))
        let shortcuts = NSButton(checkboxWithTitle: "Show keyboard hints", target: self, action: #selector(changeHints(_:)))
        shortcuts.frame = NSRect(x: 149, y: 324, width: 265, height: 26)
        shortcuts.state = prefs.bool(forKey: "hideHints") ? .off : .on
        form.addSubview(shortcuts)
        let detail = NSTextField(wrappingLabelWithString:
            "Clip keeps up to 100 copies in memory until you quit, including sensitive text. Hold Shift when pasting for plain text.")
        detail.textColor = .secondaryLabelColor
        detail.font = .systemFont(ofSize: 12)
        detail.frame = NSRect(x: 25, y: 370, width: 394, height: 56)
        form.addSubview(detail)
        center()
    }

    func showSettings() {
        finish()
        updateAccess()
        NSApp.activate()
        makeKeyAndOrderFront(nil)
    }

    func updateAccess() {
        let trusted = AXIsProcessTrusted()
        access.title = trusted ? "Enabled" : "Allow Accessibility…"
        access.isEnabled = !trusted
    }

    @objc private func enable() { DirectPaste.requestAccess() }
    @objc private func record() {
        if recording { finish(); return }
        recording = true
        shortcut.title = "Press shortcut…"
        hint.stringValue = "Include ⌘, ⌥ or ⌃. Press Esc to cancel."
    }
    private func finish(_ message: String? = nil) {
        recording = false
        shortcut.title = hotkey.current?.name ?? "Choose shortcut"
        hint.stringValue = message ?? (hotkey.current == nil ? "Shortcut unavailable. Choose another." : "Click to change the shortcut.")
    }
    private func apply(_ value: Shortcut) {
        guard hotkey.set(value) else { finish("Already in use. Try another shortcut."); return }
        value.save()
        finish()
        onUpdate?()
    }
    @objc private func resetShortcut() { apply(.standard) }
    override func sendEvent(_ event: NSEvent) {
        if recording && event.type == .keyDown {
            if event.keyCode == 53 { finish() }
            else if let value = Shortcut(event: event) { apply(value) }
            else { hint.stringValue = "Choose another key with ⌘, ⌥ or ⌃." }
            return
        }
        super.sendEvent(event)
    }
    func windowDidResignKey(_ notification: Notification) { finish() }
    func windowWillClose(_ notification: Notification) {
        finish()
        if NSApp.isActive { NSApp.hide(nil) }
    }
    private func displayTiming(_ ms: Int) {
        timing.stringValue = ms == 0 ? "Instant" : "\(ms) ms"
    }
    @objc private func duration(_ sender: NSSlider) {
        let ms = Int((sender.doubleValue / 5).rounded()) * 5
        displayTiming(ms)
        UserDefaults.standard.set(ms, forKey: "duration")
    }
    @objc private func changeDensity(_ sender: NSSegmentedControl) {
        UserDefaults.standard.set(sender.selectedSegment == 1, forKey: "comfortableRows")
        onUpdate?()
    }
    @objc private func changeHints(_ sender: NSButton) {
        UserDefaults.standard.set(sender.state != .on, forKey: "hideHints")
        onUpdate?()
    }
    @objc private func theme(_ sender: NSSegmentedControl) {
        UserDefaults.standard.set(sender.selectedSegment, forKey: "style")
        onUpdate?()
    }
    @objc private func position(_ sender: NSPopUpButton) {
        UserDefaults.standard.set(sender.indexOfSelectedItem == 1, forKey: "mouseOnly")
    }
}

#if !CLIP_TEST
@main
#endif
final class ClipApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let history = History()
    private lazy var popup = Popup(history: history)
    private let hotkey = HotKey()
    private var settings: SettingsWindow?
    private var status: NSStatusItem!
    private var shortcutItem: NSMenuItem!
    private var accessItem: NSMenuItem!

    static func main() {
        let app = NSApplication.shared
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id)
             .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
            return
        }
        let delegate = ClipApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(systemSymbolName: "list.clipboard", accessibilityDescription: "Clip")
        icon?.isTemplate = true
        status.button?.image = icon
        if icon == nil { status.button?.title = "Clip" }
        let menu = NSMenu()
        menu.delegate = self
        func item(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            entry.target = self
            return entry
        }
        shortcutItem = item("Show Clipboard", #selector(fromMenu))
        menu.addItem(.separator())
        _ = item("Settings…", #selector(openSettings), ",")
        accessItem = item("Enable Direct Paste…", #selector(enablePaste))
        menu.addItem(.separator())
        _ = item("Quit Clip", #selector(quit), "q")
        status.menu = menu
        hotkey.action = { [weak self] in self?.toggle() }
        popup.onPick = { [weak self] entry, plain, destination in
            guard let self, self.history.select(entry, plain: plain) else { NSSound.beep(); return }
            if AXIsProcessTrusted() {
                DirectPaste.send(to: destination, changeCount: NSPasteboard.general.changeCount)
            } else if !UserDefaults.standard.bool(forKey: "explainedAccess") {
                UserDefaults.standard.set(true, forKey: "explainedAccess")
                DispatchQueue.main.async { self.explainAccess() }
            }
        }
        let success = hotkey.set(.load())
        updateMenu()
        history.start()
        if !success { openSettings() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) { updateMenu() }
    private func updateMenu() {
        let key = hotkey.current.map { "    " + $0.name } ?? ""
        shortcutItem.title = "Show Clipboard" + key
        status.button?.toolTip = "Clip" + key
        accessItem.isHidden = AXIsProcessTrusted()
    }

    func applicationDidBecomeActive(_ notification: Notification) { settings?.updateAccess() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    @objc private func fromMenu() {
        DispatchQueue.main.async { [weak self] in self?.toggle() }
    }
    private func toggle() {
        if popup.isVisible { popup.dismiss(); return }
        popup.show(for: NSWorkspace.shared.frontmostApplication)
    }

    @objc private func enablePaste() { DirectPaste.requestAccess() }
    @objc private func openSettings() {
        popup.dismiss()
        if settings == nil {
            settings = SettingsWindow(hotkey: hotkey)
            settings?.onUpdate = { [weak self] in
                self?.updateMenu()
                self?.popup.updateStyle()
            }
        }
        settings?.showSettings()
    }

    private func explainAccess() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Copied to the clipboard"
        alert.informativeText = "Press ⌘V to paste. For automatic pasting and placement at the text cursor, allow Clip in System Settings → Privacy & Security → Accessibility."
        alert.addButton(withTitle: "Enable Direct Paste…")
        alert.addButton(withTitle: "Keep Copying Only")
        let enable = alert.runModal() == .alertFirstButtonReturn
        NSApp.hide(nil)
        if enable { enablePaste() }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
