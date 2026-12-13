import AppKit

/// A sandbox for the preview. It never starts polling, registers a shortcut,
/// requests Accessibility, or calls History.select on the system clipboard.
final class SettingsPreview: FlippedView {
    private let board = NSPasteboard.withUniqueName()
    let history: History
    let clipboard: ClipboardView
    private let holder = NSView()
    private let state = NSSegmentedControl(labels: ["History", "Empty"], trackingMode: .selectOne, target: nil, action: nil)
    private let position = NSTextField(labelWithString: "")
    private let replay = NSButton(title: "Replay", target: nil, action: nil)
    private let data: [Entry]
    private var capture: CapturePolicy
    private var restoreCaption: Timer?
    private var isInside = false
    var onStateChange: (() -> Void)?
    var isEmpty: Bool { history.entries.isEmpty }

    init(preferences: ClipPreferences) {
        capture = preferences.capture
        history = History(board: board)
        clipboard = ClipboardView(history: history, preferences: preferences, preview: true)
        let now = Date()
        data = [
            Entry(Snapshot(text: "The early train leaves at 08:15. Meet me by the ticket office so we can grab coffee."), copiedAt: now),
            Entry(Snapshot(text: "https://maps.apple.com"), copiedAt: now.addingTimeInterval(-120)),
            Entry(Snapshot(image: (.png, StudioArt.sunset())), copiedAt: now.addingTimeInterval(-300)),
            Entry(Snapshot(text: "Platform 6, King’s Cross"), copiedAt: now.addingTimeInterval(-480))
        ].compactMap { $0 }
        super.init(frame: NSRect(x: 385, y: 122, width: 356, height: 486))
        wantsLayer = true
        layer?.cornerRadius = 15
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        let backdrop = PreviewBackdrop(frame: bounds)
        addSubview(backdrop)
        let dot = NSView(frame: NSRect(x: 17, y: 27, width: 7, height: 7))
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3.5
        dot.layer?.backgroundColor = NSColor(clipRGB: 0xa7ffd9).cgColor
        addSubview(dot)
        let label = NSTextField(labelWithString: "Live preview")
        label.frame = NSRect(x: 30, y: 22, width: 110, height: 18)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .white
        addSubview(label)
        state.frame = NSRect(x: 193, y: 16, width: 148, height: 28)
        state.target = self
        state.action = #selector(switchState)
        state.appearance = NSAppearance(named: .darkAqua)
        state.setAccessibilityLabel("Preview state")
        addSubview(state)
        // Scale the native view in its own coordinate space. The list keeps the
        // same line wrapping, scrolling and item hit targets as the popup.
        holder.frame = NSRect(x: 16, y: 61, width: 324, height: 364)
        holder.bounds = NSRect(origin: .zero, size: Popup.size)
        holder.wantsLayer = true
        holder.layer?.shadowOpacity = 0.25
        holder.layer?.shadowRadius = 13
        holder.layer?.shadowOffset = CGSize(width: 0, height: -5)
        holder.addSubview(clipboard)
        addSubview(holder)
        position.frame = NSRect(x: 17, y: 446, width: 225, height: 21)
        position.font = .systemFont(ofSize: 12, weight: .medium)
        position.textColor = .white
        position.lineBreakMode = .byTruncatingTail
        addSubview(position)
        replay.frame = NSRect(x: 247, y: 438, width: 96, height: 32)
        replay.target = self
        replay.action = #selector(play)
        replay.bezelStyle = .rounded
        replay.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
        replay.imagePosition = .imageLeading
        replay.appearance = NSAppearance(named: .darkAqua)
        addSubview(replay)
        clipboard.onPick = { [weak self] item, plain in
            guard let self else { return }
            self.restoreCaption?.invalidate()
            let mode = self.clipboard.preferences.directPaste ? "Paste preview" : "Copy preview"
            let type = item.thumbnail != nil ? "Image" : plain ? "Plain text" : "Original"
            self.position.stringValue = mode + "  ·  " + type
            self.restoreCaption = Timer.scheduledTimer(withTimeInterval: 1.25, repeats: false) { [weak self] _ in
                self?.caption()
            }
        }
        clipboard.onCancel = { [weak self] in self?.clipboard.resetInteraction() }
        clipboard.onClear = { [weak self] in self?.showHistory(false) }
        showHistory(true)
        caption()
    }

    required init?(coder: NSCoder) { fatalError() }
    deinit { board.releaseGlobally() }

    private func caption() {
        let prefs = clipboard.preferences
        position.stringValue = prefs.shortcut.name + "    " + (prefs.mouseOnly ? "Mouse pointer" : "Text cursor")
    }

    func apply(_ prefs: ClipPreferences) {
        let changed = prefs.capture != capture
        capture = prefs.capture
        clipboard.apply(prefs)
        caption()
        if changed { showHistory(true) }
    }

    func showHistory(_ populated: Bool) {
        clipboard.resetInteraction()
        history.clear()
        if populated {
            for sample in data.reversed() where capture.includes(sample) { history.insert(sample) }
        }
        state.selectedSegment = isEmpty ? 1 : 0
        state.setEnabled(capture.enabled, forSegment: 0)
        onStateChange?()
    }

    @objc private func switchState() {
        showHistory(state.selectedSegment == 0)
        play()
    }

    @objc func play() {
        let anchor = clipboard.preferences.mouseOnly ? CGPoint(x: 354, y: 424) : CGPoint(x: 85, y: 530)
        clipboard.present(at: anchor)
    }

    func testHover(completion: @escaping () -> Void) {
        if isEmpty { showHistory(true) }
        clipboard.simulateHover(completion: completion)
    }

    func handle(_ event: NSEvent) -> Bool {
        switch event.type {
        case .flagsChanged:
            clipboard.updateModifiers(event.modifierFlags)
        case .mouseMoved, .leftMouseDown, .leftMouseUp:
            let inside = clipboard.bounds.contains(clipboard.convert(event.locationInWindow, from: nil))
            if !inside && isInside { clipboard.mouseExited(with: event) }
            isInside = inside
            if inside || event.type == .leftMouseUp { return clipboard.consume(event) }
        case .keyDown where clipboard.editingQuery:
            return clipboard.consume(event)
        default: break
        }
        return false
    }
}
