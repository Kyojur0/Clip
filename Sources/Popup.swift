import AppKit

final class Popup: NSPanel, NSTextFieldDelegate {
    static let size = NSSize(width: 472, height: 530)
    private let history: History
    private let shell = NSVisualEffectView()
    private let body = FlippedView()
    private let list = FlippedView()
    private let scroll = NSScrollView()
    private let heading = NSTextField(labelWithString: "Clipboard")
    private let count = NSTextField(labelWithString: "0")
    private let find = NSButton(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Search")!,
                                target: nil, action: nil)
    private let search = NSTextField()
    private let strip = FilterStrip(frame: .zero)
    static let hoverDelay: TimeInterval = 0.250
    private let pointerLocation: (NSWindow) -> NSPoint
    private let rowGap: CGFloat = 6
    private let sideMargin: CGFloat = 14
    private let fixedDensity: Bool?
    private var compact: Bool { fixedDensity ?? !UserDefaults.standard.bool(forKey: "comfortableRows") }
    private let listTop: CGFloat = 102
    private var footerHeight: CGFloat { showHints ? 83 : 44 }
    private let clear = NSButton(title: "Clear all", target: nil, action: nil)
    private let empty = NSTextField(labelWithString: "")
    private let details = NSTextField(labelWithString: "")
    private let age = NSTextField(labelWithString: "")
    private let separator = NSBox()
    private let hints = ["↑↓  Navigate", "↵  Paste", "⌘1–9  Quick paste"].map { NSTextField(labelWithString: $0) }
    private let marker = SelectionView()
    private let glide = LayoutMotion()
    private let exitPanel = ExitPanel()
    private var pivot = CGPoint.zero
    private let fixedMotion: Motion?
    private var motion: Motion
    private var ageTimer: Timer?
    private var cache = [ObjectIdentifier: Card]()
    private var cards = [Card]()
    private var index = 0
    private var pending: Timer?
    private var hovered: Card?
    private var expanded: Card?
    private var pressed: Card?
    private var outside: Any?
    private var isDismissing = false
    private var destination: NSRunningApplication?
    private var current: Card? { cards.indices.contains(index) ? cards[index] : nil }
    private var searching: Bool { !search.isHidden }
    private var showHints: Bool { !UserDefaults.standard.bool(forKey: "hideHints") }
    var onPick: ((Entry, Bool, NSRunningApplication?) -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(history: History, motion: Motion? = nil, compact: Bool? = nil,
         pointerLocation: @escaping (NSWindow) -> NSPoint = { $0.mouseLocationOutsideOfEventStream }) {
        self.pointerLocation = pointerLocation
        fixedDensity = compact
        self.history = history
        fixedMotion = motion
        self.motion = motion ?? .current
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
        let root = NSView(frame: NSRect(origin: .zero, size: Self.size))
        root.wantsLayer = true
        contentView = root
        shell.frame = root.bounds
        shell.autoresizingMask = [.width, .height]
        shell.material = .popover
        shell.blendingMode = .behindWindow
        shell.state = .active
        shell.wantsLayer = true
        shell.layer?.cornerRadius = 17
        shell.layer?.cornerCurve = .continuous
        shell.layer?.masksToBounds = true
        root.addSubview(shell)
        body.frame = shell.bounds
        body.autoresizingMask = [.width, .height]
        body.wantsLayer = true
        body.layer?.cornerRadius = 17
        body.layer?.cornerCurve = .continuous
        body.layer?.borderWidth = 1
        shell.addSubview(body)

        heading.font = .systemFont(ofSize: 18, weight: .semibold)
        count.alignment = .center
        count.wantsLayer = true
        count.layer?.cornerRadius = 6
        for label in [count, details, age] + hints {
            label.font = .systemFont(ofSize: 13)
            label.textColor = .secondaryLabelColor
            label.maximumNumberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
            label.wantsLayer = true
            body.addSubview(label)
        }
        age.alignment = .right
        separator.boxType = .separator
        hints[1].alignment = .center
        hints[2].alignment = .right
        search.isHidden = true
        search.wantsLayer = true
        search.bezelStyle = .roundedBezel
        search.focusRingType = .none
        search.font = .systemFont(ofSize: 15)
        search.placeholderString = "Search clipboard"
        search.delegate = self
        search.maximumNumberOfLines = 1
        search.isAutomaticTextCompletionEnabled = false
        search.setAccessibilityLabel("Search clipboard")
        find.action = #selector(beginSearch)
        find.toolTip = "Search (⌘F)"
        clear.action = #selector(clearAll)
        clear.font = .systemFont(ofSize: 13)
        for button in [find, clear] {
            button.isBordered = false
            button.contentTintColor = .secondaryLabelColor
            button.target = self
            body.addSubview(button)
        }
        body.addSubview(heading)
        body.addSubview(separator)
        body.addSubview(search)
        strip.onChange = { [weak self] in
            guard let self else { return }
            if self.strip.selection == .images { self.search.stringValue = "" }
            self.filter()
            if self.searching { self.makeFirstResponder(self.search) }
            self.motion.reveal(self.list)
        }
        body.addSubview(strip)
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasHorizontalScroller = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        list.addSubview(marker)
        scroll.documentView = list
        body.addSubview(scroll)
        empty.alignment = .center
        empty.maximumNumberOfLines = 2
        empty.font = .systemFont(ofSize: 14)
        empty.textColor = .secondaryLabelColor
        body.addSubview(empty)
        body.addTrackingArea(NSTrackingArea(rect: .zero, options: [
            .mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect
        ], owner: self, userInfo: nil))
        history.changed = { [weak self] in self?.refresh() }
        updateStyle()
        refresh()
    }

    func updateStyle() {
        switch UserDefaults.standard.integer(forKey: "style") {
        case 1: appearance = NSAppearance(named: .aqua)
        case 2: appearance = nil
        default: appearance = NSAppearance(named: .darkAqua)
        }
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let tone = dark ? NSColor.white : .black
        body.layer?.backgroundColor = (dark
            ? NSColor(srgbRed: 0.098, green: 0.098, blue: 0.11, alpha: 0.94)
            : NSColor(srgbRed: 0.975, green: 0.975, blue: 0.99, alpha: 0.92)).cgColor
        body.layer?.borderColor = tone.withAlphaComponent(0.16).cgColor
        let muted = dark ? NSColor(srgbRed: 0.70, green: 0.71, blue: 0.76, alpha: 1)
                         : NSColor(srgbRed: 0.33, green: 0.34, blue: 0.38, alpha: 1)
        for label in [count, details, age, empty] + hints { label.textColor = muted }
        find.contentTintColor = muted
        clear.contentTintColor = muted
        count.layer?.backgroundColor = tone.withAlphaComponent(0.07).cgColor
        marker.needsDisplay = true
        layoutPanel()
        strip.updateColors()
        if cache.values.first.map({ $0.compact != compact }) == true {
            refresh()
        } else {
            cards.forEach { $0.updateColors() }
            arrange()
        }
    }

    private func layoutPanel() {
        let w = body.bounds.width, h = body.bounds.height
        heading.frame = NSRect(x: 24, y: 17, width: 94, height: 25)
        count.frame = NSRect(x: 124, y: 19, width: 36, height: 20)
        find.frame = NSRect(x: 167, y: 13, width: 32, height: 32)
        clear.frame = NSRect(x: w - 90, y: 14, width: 75, height: 30)
        search.frame = NSRect(x: 21, y: 13, width: max(10, w - 116), height: 32)
        strip.frame = NSRect(x: 23, y: 56, width: w - 46, height: 32)
        let footerY = h - footerHeight
        details.frame = NSRect(x: 24, y: footerY + 11, width: w - 148, height: 19)
        age.frame = NSRect(x: w - 120, y: footerY + 11, width: 96, height: 19)
        separator.isHidden = !showHints
        separator.frame = NSRect(x: 24, y: h - 44, width: w - 48, height: 1)
        let third = (w - 48) / 3
        for (i, hint) in hints.enumerated() {
            hint.isHidden = !showHints
            hint.frame = NSRect(x: 24 + CGFloat(i) * third, y: h - 33, width: third, height: 18)
        }
        scroll.frame = NSRect(x: 0, y: listTop, width: w, height: max(1, footerY - listTop))
        empty.frame = NSRect(x: 12, y: listTop + max(0, (footerY - listTop - 44) / 2), width: w - 24, height: 46)
    }

    private func refresh() {
        let width = max(80, body.bounds.width - 2 * sideMargin)
        let small = compact
        var updated = [ObjectIdentifier: Card]()
        for entry in history.entries {
            let id = ObjectIdentifier(entry)
            if let card = cache[id], card.frame.width == width, card.compact == small {
                updated[id] = card
            } else {
                updated[id] = Card(entry: entry, width: width, compact: small)
            }
        }
        cache = updated
        filter()
    }

    private func filter() {
        pending?.invalidate()
        pending = nil
        pressed = nil
        expanded = nil
        hovered = nil
        glide.stop()
        cards.forEach { $0.settle() }
        let matches = history.search(search.stringValue, scope: strip.selection)
        cards = matches.compactMap { cache[ObjectIdentifier($0)] }
        let shown = Set(cards.map { ObjectIdentifier($0) })
        for view in list.subviews where view !== marker && !shown.contains(ObjectIdentifier(view)) {
            view.removeFromSuperview()
        }
        index = 0
        for (i, card) in cards.enumerated() {
            if card.superview == nil { list.addSubview(card) }
            card.selected = i == 0
            card.showShortcut(i < 9 ? i + 1 : nil)
        }
        empty.isHidden = !cards.isEmpty
        let filtered = strip.selection != .all
        empty.stringValue = searching || filtered ? "No matches" : "Nothing copied yet\nCopy text or an image to get started."
        count.stringValue = String(cards.count)
        clear.isHidden = !searching && !filtered && history.entries.isEmpty
        clear.title = searching ? "Cancel" : (filtered ? "Reset" : "Clear all")
        layoutPanel()
        for view: NSView in [heading, count, find] { view.isHidden = searching }
        arrange()
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
        updateDetails()
    }

    private func preferredHeight(_ rowsHeight: CGFloat) -> CGFloat {
        let maximum: CGFloat = compact ? 458 : 410
        let required = cards.isEmpty ? 86 : max(52, rowsHeight)
        return listTop + min(required, maximum) + footerHeight
    }

    // Keep the cursor-side edge stationary while the result list changes size.
    private func fitHeight(_ rowsHeight: CGFloat) {
        guard isVisible, !isDismissing, let screen else { return }
        let area = screen.visibleFrame.insetBy(dx: 6, dy: 6)
        let below = pivot.y > 0
        let room = below ? frame.maxY - area.minY : area.maxY - frame.minY
        let h = min(preferredHeight(rowsHeight), floor(room))
        guard h != frame.height, h >= listTop + footerHeight + 42 else { return }
        let y = below ? frame.maxY - h : frame.minY
        let newFrame = NSRect(x: frame.minX, y: y, width: frame.width, height: h)
        setFrame(newFrame, display: false)
        if below { pivot.y = h }
        layoutPanel()
    }

    private func arrange() {
        var y: CGFloat = 0
        for card in cards {
            if card.frame.minY != y || card.frame.minX != sideMargin { card.setFrameOrigin(NSPoint(x: sideMargin, y: y)) }
            y += card.frame.height + rowGap
        }
        fitHeight(y - rowGap)
        list.setFrameSize(NSSize(width: scroll.contentSize.width, height: max(scroll.contentSize.height, y - rowGap)))
        marker.isHidden = cards.isEmpty
        if !glide.active, let current { marker.frame = current.frame; marker.needsDisplay = true }
    }

    private func updateDetails(animated: Bool = false) {
        details.stringValue = current?.entry.details ?? ""
        age.stringValue = current?.entry.age() ?? ""
        if animated {
            motion.reveal(details)
            motion.reveal(age)
        }
    }

    func show(for target: NSRunningApplication?) {
        if isVisible { return }
        exitPanel.finish()
        destination = target
        motion = fixedMotion ?? .current
        history.capture()
        let height = cards.reduce(-rowGap) { $0 + $1.frame.height + rowGap }
        let size = NSSize(width: Self.size.width, height: preferredHeight(height))
        let position = Placement.popup(size: size, target: target)
        pivot = position.pivot
        let resized = position.rect.size != frame.size
        if resized {
            let changedWidth = position.rect.width != frame.width
            setFrame(position.rect, display: false)
            layoutPanel()
            if changedWidth { refresh() } else { arrange() }
        } else {
            setFrameOrigin(position.rect.origin)
        }
        if appearance == nil { updateStyle() }
        updateDetails()
        updateModifiers(NSEvent.modifierFlags)
        motion.present(shell, at: pivot)
        makeKeyAndOrderFront(nil)
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.updateDetails() }
        ageTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak self] _ in self?.dismiss()
        }
    }

    func dismiss() {
        guard !isDismissing else { return }
        isDismissing = true
        updateModifiers([])
        if let outside { NSEvent.removeMonitor(outside) }
        outside = nil
        ageTimer?.invalidate()
        ageTimer = nil
        destination = nil
        pressed = nil
        if isVisible {
            if motion.closing > 0 { exitPanel.play(body, pivot: pivot, motion: motion) }
            orderOut(nil)
        }
        shell.layer?.removeAnimation(forKey: "clip.presentation")
        closeSearch()
        isDismissing = false
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { dismiss() }
    }

    @objc private func beginSearch() {
        guard !searching else { return }
        search.isHidden = false
        filter()
        makeFirstResponder(search)
        motion.reveal(search, searchField: true)
    }

    private func closeSearch() {
        if searching {
            makeFirstResponder(nil)
            search.isHidden = true
            search.stringValue = ""
        }
        strip.reset()
        filter()
    }

    func controlTextDidChange(_ notification: Notification) {
        if searching { filter() }
    }

    @objc private func clearAll() {
        if searching || strip.selection != .all { closeSearch(); return }
        history.clear()
        dismiss()
    }

    private func pick(_ card: Card, plain: Bool) {
        let target = destination
        dismiss()
        onPick?(card.entry, plain, target)
    }

    private func select(_ i: Int, reveal: Bool) {
        guard cards.indices.contains(i) else { return }
        let card = cards[i]
        if i != index {
            current?.selected = false
            index = i
            card.selected = true
            let start = marker.frame
            glide.run(in: list, for: motion.highlight) { [weak self, weak card] t in
                guard let self, let card else { return }
                let end = card.frame
                self.marker.frame = NSRect(x: end.minX, y: start.minY + (end.minY - start.minY) * t,
                    width: end.width, height: start.height + (end.height - start.height) * t)
                self.marker.needsDisplay = true
            }
            card.showReturnKey(motion)
            updateDetails(animated: isVisible)
        }
        if reveal { list.scrollToVisible(card.frame) }
    }

    private func collapse() {
        pending?.invalidate()
        pending = nil
        hovered = nil
        if let card = expanded {
            expanded = nil
            card.expand(false, duration: motion.preview) { [weak self] in self?.arrange() }
        }
    }

    private func expand(_ card: Card, reveal: Bool) {
        guard card.canExpand else { return }
        expanded = card
        card.expand(true, duration: motion.preview) { [weak self, weak card] in
            guard let self, let card else { return }
            self.arrange()
            if reveal { self.list.scrollToVisible(card.frame) }
        }
    }

    private func card(at location: NSPoint) -> Card? {
        let point = list.convert(location, from: nil)
        guard list.visibleRect.contains(point) else { return nil }
        return cards.first { $0.frame.contains(point) }
    }

    override func mouseMoved(with event: NSEvent) {
        guard isVisible else { return }
        let next = card(at: event.locationInWindow)
        guard next !== hovered else { return }
        collapse()
        guard let current = card(at: event.locationInWindow), let i = cards.firstIndex(of: current) else { return }
        hovered = current
        select(i, reveal: false)
        guard current.canExpand else { return }
        let timer = Timer(timeInterval: Self.hoverDelay, repeats: false) { [weak self, weak current] _ in
            guard let self, let current, self.hovered === current,
                  self.isVisible, self.pressed == nil, self.card(at: self.pointerLocation(self)) === current else { return }
            self.expand(current, reveal: true)
        }
        pending = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    override func mouseExited(with event: NSEvent) { collapse() }

    private func updateModifiers(_ flags: NSEvent.ModifierFlags) {
        hints[2].stringValue = flags.contains(.shift) ? "⇧↵  Plain text" : "⌘1–9  Quick paste"
    }

    // AppKit can route Command combinations through key equivalents before
    // sendEvent, including when the search field editor is first responder.
    private func quickPaste(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command),
              event.modifierFlags.intersection([.control, .option, .shift]).isEmpty else { return false }
        let digits = event.charactersIgnoringModifiers ?? ""
        let base = event.characters(byApplyingModifiers: []) ?? ""
        guard let number = Int(digits) ?? Int(base), (1...9).contains(number) else { return false }
        if !event.isARepeat, cards.indices.contains(number - 1) {
            pick(cards[number - 1], plain: false)
        }
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if isKeyWindow, event.type == .keyDown, quickPaste(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .flagsChanged:
            updateModifiers(event.modifierFlags)
        case .mouseMoved:
            mouseMoved(with: event)
            return
        case .keyDown:
            if quickPaste(event) || handleKey(event) { return }
        case .leftMouseDown:
            if let card = card(at: event.locationInWindow),
               !(contentView?.hitTest(event.locationInWindow) is NSScroller) {
                pending?.invalidate()
                pressed = card
                return
            }
        case .leftMouseUp:
            if let pressed {
                self.pressed = nil
                if pressed === card(at: event.locationInWindow) {
                    pick(pressed, plain: event.modifierFlags.contains(.shift))
                }
                return
            }
        case .scrollWheel:
            super.sendEvent(event)
            if let hovered, hovered !== card(at: event.locationInWindow) { collapse() }
            return
        default: break
        }
        super.sendEvent(event)
    }

    // Consume navigation and paste in the panel, but let AppKit edit a live query.
    private func handleKey(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) {
            switch event.charactersIgnoringModifiers {
            case "q": NSApp.terminate(nil)
            case "f": beginSearch()
            default: return !searching
            }
            return true
        }
        let shift = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 53:
            if searching || strip.selection != .all { closeSearch() } else { dismiss() }
        case 36, 76:
            if let current { pick(current, plain: shift) }
        case 125, 126:
            collapse()
            select(index + (event.keyCode == 125 ? 1 : -1), reveal: true)
        case 121, 116:
            expanded?.scrollText(down: event.keyCode == 121)
        case 49 where !searching:
            guard let card = current else { return true }
            let wasExpanded = expanded != nil
            collapse()
            if !wasExpanded { expand(card, reveal: true) }
        case 51, 117:
            if searching {
                if search.currentEditor() != nil { return false }
                if !search.stringValue.isEmpty {
                    search.stringValue.removeLast()
                    filter()
                }
            } else if let current, !event.isARepeat {
                let old = index
                history.remove(current.entry)
                select(min(old, cards.count - 1), reveal: true)
            }
        default:
            if searching && search.currentEditor() != nil { return false }
            guard !event.modifierFlags.contains(.control), let string = event.characters,
                  string.rangeOfCharacter(from: .controlCharacters) == nil,
                  !event.modifierFlags.contains(.function) else { return true }
            if !searching { beginSearch() }
            search.stringValue += string
            search.currentEditor()?.selectedRange = NSRange(location: search.stringValue.utf16.count, length: 0)
            filter()
        }
        return true
    }
}
