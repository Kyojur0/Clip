import AppKit
import ApplicationServices

#if !CLIP_TEST
@main
#endif
final class ClipApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var preferences = ClipPreferences.load()
    private let history = History()
    private lazy var popup = Popup(history: history, preferences: preferences)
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
        popup.onGIFSetup = { [weak self] in
            self?.openSettings()
            self?.settings?.configureGIFs()
        }
        popup.onPick = { [weak self] entry, plain, destination in
            guard let self, self.history.select(entry, plain: plain) else { NSSound.beep(); return }
            guard self.preferences.directPaste else { return }
            if AXIsProcessTrusted() {
                DirectPaste.send(to: destination, changeCount: NSPasteboard.general.changeCount)
            } else if !UserDefaults.standard.bool(forKey: "explainedAccess") {
                UserDefaults.standard.set(true, forKey: "explainedAccess")
                DispatchQueue.main.async { self.explainAccess() }
            }
        }
        history.configure(preferences)
        let success = hotkey.set(preferences.shortcut)
        updateMenu()
        history.start()
        if !success { openSettings() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) { updateMenu() }
    private func updateMenu() {
        let key = hotkey.current.map { "    " + $0.name } ?? ""
        shortcutItem.title = "Show Clipboard" + key
        status.button?.toolTip = "Clip" + key
        accessItem.isHidden = AXIsProcessTrusted() || !preferences.directPaste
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
            let window = SettingsWindow(preferences: preferences, shortcutAvailable: hotkey.current != nil)
            window.registerShortcut = { [weak self] in self?.hotkey.set($0) ?? false }
            window.confirmLimit = { [weak self] newLimit in
                guard let count = self?.history.entries.count, count > newLimit else { return true }
                let alert = NSAlert()
                alert.messageText = "Keep only the newest \(newLimit) clips?"
                alert.informativeText = "The oldest \(count - newLimit) will be removed immediately. Undoing the setting won’t recover those items."
                alert.addButton(withTitle: "Cancel")
                alert.addButton(withTitle: "Reduce History")
                return alert.runModal() == .alertSecondButtonReturn
            }
            window.onUpdate = { [weak self] next in
                guard let self else { return }
                self.preferences = next
                next.save()
                self.history.configure(next)
                self.updateMenu()
                self.popup.apply(next)
            }
            settings = window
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
