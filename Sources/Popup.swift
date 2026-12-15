import AppKit

/// The floating window owns focus and dismissal. The same ClipboardView is also
/// embedded in Settings with a different, sample-only history.
final class Popup: NSPanel {
    static let size = NSSize(width: 472, height: 530)
    static let hoverDelay = Double(ClipPreferences().hoverDelay) / 1000
    private let history: History
    private let panel: ClipboardView
    private let exitPanel = ExitPanel()
    private var pivot = CGPoint.zero
    private var ageTimer: Timer?
    private var outside: Any?
    private var isDismissing = false
    private var destination: NSRunningApplication?
    var onGIFSetup: (() -> Void)?
    var onPick: ((Entry, Bool, NSRunningApplication?) -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(history: History, preferences: ClipPreferences = ClipPreferences(), motion: Motion? = nil,
         compact: Bool? = nil, pointerLocation: @escaping (NSWindow) -> NSPoint = { $0.mouseLocationOutsideOfEventStream }) {
        self.history = history
        var prefs = preferences
        if let compact { prefs.comfortable = !compact }
        panel = ClipboardView(history: history, preferences: prefs, motion: motion, pointerLocation: pointerLocation)
        super.init(contentRect: NSRect(origin: .zero, size: Self.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isRestorable = false
        animationBehavior = .none
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        acceptsMouseMovedEvents = true
        isMovable = false
        contentView = panel
        appearance = prefs.theme.appearance
        panel.gifs.onSetup = { [weak self] in
            self?.dismiss()
            self?.onGIFSetup?()
        }
        panel.onCancel = { [weak self] in self?.dismiss() }
        panel.onPick = { [weak self] entry, plain in
            guard let self else { return }
            let target = self.destination
            self.dismiss()
            self.onPick?(entry, plain, target)
        }
    }

    func apply(_ prefs: ClipPreferences) {
        appearance = prefs.theme.appearance
        panel.apply(prefs)
    }

    func show(for target: NSRunningApplication?) {
        if isVisible { return }
        exitPanel.finish()
        destination = target
        panel.gifs.preferOnlineLink = GIFHandoff.prefersLink(target?.bundleIdentifier)
        history.capture()
        let position = Placement.popup(size: Self.size, target: target, mouseOnly: panel.preferences.mouseOnly)
        pivot = position.pivot
        if position.rect.size != frame.size {
            setFrame(position.rect, display: false)
            panel.resizeForScreen()
        } else {
            setFrameOrigin(position.rect.origin)
        }
        panel.present(at: pivot)
        makeKeyAndOrderFront(nil)
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.panel.updateDetails() }
        ageTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak self] _ in self?.dismiss()
        }
    }

    func dismiss() {
        guard !isDismissing else { return }
        isDismissing = true
        if let outside { NSEvent.removeMonitor(outside) }
        outside = nil
        ageTimer?.invalidate()
        ageTimer = nil
        destination = nil
        panel.gifs.preferOnlineLink = false
        if isVisible {
            if panel.motion.closing > 0 { exitPanel.play(panel.body, pivot: pivot, motion: panel.motion) }
            orderOut(nil)
        }
        panel.resetInteraction()
        isDismissing = false
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { dismiss() }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if isKeyWindow, event.type == .keyDown, panel.quickPaste(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if !panel.consume(event) {
            super.sendEvent(event)
            if event.type == .scrollWheel { panel.didScroll(event) }
        }
    }
}
