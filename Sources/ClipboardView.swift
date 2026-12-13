import AppKit

final class ClipboardView: NSView, NSTextFieldDelegate {
    private(set) var preferences: ClipPreferences
    private let history: History
    private let shell = NSVisualEffectView()
    let body = FlippedView()
    private let list = FlippedView()
    private let scroll = NSScrollView()
    private let heading = NSTextField(labelWithString: "Clipboard")
    private let count = NSTextField(labelWithString: "0")
    private let find = NSButton(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Search")!,
                                target: nil, action: nil)
    private let search = NSTextField()
    private let strip = FilterStrip(frame: .zero)
    private let pointerLocation: (NSWindow) -> NSPoint
    private let rowGap: CGFloat = 6
    private let sideMargin: CGFloat = 14
    private var compact: Bool { !preferences.comfortable }
    private let listTop: CGFloat = 102
    private var footerHeight: CGFloat { showHints ? 83 : 44 }
    private let clear = NSButton(title: "Clear all", target: nil, action: nil)
    private let empty = EmptyStateView(frame: .zero)
    private let retention = NSTextField(labelWithString: "History clears when you quit Clip")
    private let clock = NSImageView()
    private let details = NSTextField(labelWithString: "")
    private let age = NSTextField(labelWithString: "")
    private let separator = NSBox()
    private let hints = ["↑↓  Navigate", "↵  Paste", "⌘1–9  Quick paste"].map { NSTextField(labelWithString: $0) }
    private let marker = SelectionView()
    private let glide = LayoutMotion()
    private let fixedMotion: Motion?
    private(set) var motion: Motion
    private var commandDown = false
    private var previewTimer: Timer?
    private var cache = [ObjectIdentifier: Card]()
    private var cards = [Card]()
    private var index = 0
    private var pending: Timer?
    private var hovered: Card?
    private var expanded: Card?
    private var pressed: Card?
    private var current: Card? { cards.indices.contains(index) ? cards[index] : nil }
    private var searching: Bool { !search.isHidden }
    private var showHints: Bool { preferences.showHints }
    var onPick: ((Entry, Bool) -> Void)?
    var onCancel: (() -> Void)?
    var onClear: (() -> Void)?

    init(history: History, preferences: ClipPreferences, motion: Motion? = nil,
         preview: Bool = false, pointerLocation: @escaping (NSWindow) -> NSPoint = { $0.mouseLocationOutsideOfEventStream }) {
        self.pointerLocation = pointerLocation
        self.history = history
        self.preferences = preferences
        fixedMotion = motion
        self.motion = motion ?? preferences.motion
        super.init(frame: NSRect(origin: .zero, size: Popup.size))
        wantsLayer = true
        shell.frame = bounds
        shell.autoresizingMask = [.width, .height]
        shell.material = .popover
        shell.blendingMode = preview ? .withinWindow : .behindWindow
        shell.state = .active
        shell.wantsLayer = true
        shell.layer?.cornerRadius = 17
        shell.layer?.cornerCurve = .continuous
        shell.layer?.masksToBounds = true
        addSubview(shell)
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
        for label in [count, details, age, retention] + hints {
            label.font = .systemFont(ofSize: 13)
            label.textColor = .secondaryLabelColor
            label.maximumNumberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
            label.wantsLayer = true
            body.addSubview(label)
        }
        clock.image = NSImage(systemSymbolName: "clock", accessibilityDescription: nil)
        clock.setAccessibilityElement(false)
        body.addSubview(clock)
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
            if self.searching { self.window?.makeFirstResponder(self.search) }
            if !self.cards.isEmpty { self.motion.reveal(self.list) }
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
        body.addSubview(empty)
        body.addTrackingArea(NSTrackingArea(rect: .zero, options: [
            .mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect
        ], owner: self, userInfo: nil))
        history.changed = { [weak self] in self?.refresh() }
        apply(preferences)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ prefs: ClipPreferences) {
        preferences = prefs
        appearance = prefs.theme.appearance
        motion = fixedMotion ?? prefs.motion
        strip.motion = motion
        strip.accent = prefs.accent
        marker.accent = prefs.accent
        if !prefs.hover { collapse() }
        let opacity = CGFloat(prefs.opacity) / 100
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let tone = dark ? NSColor.white : .black
        body.layer?.backgroundColor = (dark
            ? NSColor(srgbRed: 0.098, green: 0.098, blue: 0.11, alpha: opacity)
            : NSColor(srgbRed: 0.975, green: 0.975, blue: 0.99, alpha: opacity)).cgColor
        body.layer?.borderColor = tone.withAlphaComponent(0.16).cgColor
        let muted = dark ? NSColor(srgbRed: 0.70, green: 0.71, blue: 0.76, alpha: 1)
                         : NSColor(srgbRed: 0.33, green: 0.34, blue: 0.38, alpha: 1)
        for label in [count, details, age, retention] + hints { label.textColor = muted }
        clock.contentTintColor = muted
        empty.updateColors(muted)
        find.contentTintColor = muted
        clear.contentTintColor = muted
        count.layer?.backgroundColor = tone.withAlphaComponent(0.07).cgColor
        marker.needsDisplay = true
        layoutPanel()
        strip.updateColors()
        if cache.values.first.map({ $0.compact != compact || $0.pointSize != prefs.fontSize }) == true {
            refresh()
        } else {
            cache.values.forEach { $0.accent = prefs.accent }
            updateModifiers(commandDown ? .command : [])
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
        let vacant = cards.isEmpty
        separator.isHidden = !showHints && !vacant
        clock.isHidden = !vacant
        retention.isHidden = !vacant
        details.isHidden = vacant
        age.isHidden = vacant
        let noteWidth = min(w - 70, ceil(retention.intrinsicContentSize.width) + 2)
        let noteX = round((w - noteWidth - 22) / 2)
        clock.frame = NSRect(x: noteX, y: h - 29, width: 14, height: 14)
        retention.frame = NSRect(x: noteX + 22, y: h - 31, width: w - noteX - 42, height: 20)
        separator.frame = NSRect(x: 24, y: h - 44, width: w - 48, height: 1)
        let third = (w - 48) / 3
        for (i, hint) in hints.enumerated() {
            hint.isHidden = vacant || !showHints
            hint.frame = NSRect(x: 24 + CGFloat(i) * third, y: h - 33, width: third, height: 18)
        }
        scroll.frame = NSRect(x: 0, y: listTop, width: w, height: max(1, footerY - listTop))
        empty.frame = scroll.frame
    }

    private func refresh() {
        let width = max(80, body.bounds.width - 2 * sideMargin)
        let small = compact
        var updated = [ObjectIdentifier: Card]()
        for entry in history.entries {
            let id = ObjectIdentifier(entry)
            if let card = cache[id], card.frame.width == width, card.compact == small, card.pointSize == preferences.fontSize {
                updated[id] = card
            } else {
                updated[id] = Card(entry: entry, width: width, compact: small, pointSize: preferences.fontSize, accent: preferences.accent)
            }
        }
        cache = updated
        filter()
    }

    private func filter() {
        previewTimer?.invalidate()
        previewTimer = nil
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
            card.showShortcut(number(at: i))
        }
        let filtered = strip.selection != .all
        scroll.isHidden = cards.isEmpty
        let state = EmptyState(scope: strip.selection, hasQuery: !search.stringValue.isEmpty)
        empty.display(cards.isEmpty ? state : nil, motion: motion)
        count.stringValue = String(cards.count)
        clear.isHidden = !searching && !filtered && history.entries.isEmpty
        clear.title = searching ? "Cancel" : (filtered ? "Reset" : "Clear all")
        layoutPanel()
        for view: NSView in [heading, count, find] { view.isHidden = searching }
        arrange()
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
        updateDetails()
        updateModifiers(commandDown ? .command : [])
    }

    // Only the scroll document changes height. The panel itself is sized once on open.
    private func arrange() {
        var y: CGFloat = 0
        for card in cards {
            if card.frame.minY != y || card.frame.minX != sideMargin { card.setFrameOrigin(NSPoint(x: sideMargin, y: y)) }
            y += card.frame.height + rowGap
        }
        list.setFrameSize(NSSize(width: scroll.contentSize.width, height: max(scroll.contentSize.height, y - rowGap)))
        marker.isHidden = cards.isEmpty
        if !glide.active, let current { marker.frame = current.frame; marker.needsDisplay = true }
    }

    func updateDetails(animated: Bool = false) {
        details.stringValue = current?.entry.details ?? ""
        age.stringValue = current?.entry.age() ?? ""
        if animated {
            motion.reveal(details)
            motion.reveal(age)
        }
    }

    func resizeForScreen() {
        layoutPanel()
        refresh()
    }

    func present(at pivot: CGPoint) {
        motion = fixedMotion ?? preferences.motion
        if appearance == nil { apply(preferences) }
        updateDetails()
        updateModifiers(NSEvent.modifierFlags)
        strip.motion = motion
        motion.present(shell, at: pivot)
    }

    func resetInteraction() {
        updateModifiers([])
        empty.resetMotion()
        shell.layer?.removeAnimation(forKey: "clip.presentation")
        closeSearch()
    }

    func simulateHover(completion: @escaping () -> Void) {
        resetInteraction()
        guard preferences.hover, let i = cards.firstIndex(where: { $0.entry.thumbnail != nil }) else { return }
        let card = cards[i]
        select(i, reveal: true)
        previewTimer = Timer.scheduledTimer(withTimeInterval: Double(preferences.hoverDelay) / 1000, repeats: false) { [weak self, weak card] _ in
            guard let self, let card else { return }
            self.expand(card, reveal: true)
            completion()
            self.previewTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in self?.collapse() }
        }
    }

    @objc private func beginSearch() {
        guard !searching else { return }
        search.isHidden = false
        filter()
        window?.makeFirstResponder(search)
        motion.reveal(search, searchField: true)
    }

    private func closeSearch() {
        if searching {
            window?.makeFirstResponder(nil)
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
        // Keep the empty state visible after clearing, with focus still in Clip.
        if let onClear { onClear() } else { history.clear() }
    }

    private func pick(_ card: Card, plain: Bool) {
        onPick?(card.entry, preferences.preferPlain != plain)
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
            updateDetails(animated: window?.isVisible == true)
        }
        if reveal { list.scrollToVisible(card.frame) }
    }

    private func collapse() {
        previewTimer?.invalidate()
        previewTimer = nil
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
        guard window?.isVisible == true else { return }
        if !empty.isHidden {
            empty.hover(empty.bounds.contains(empty.convert(event.locationInWindow, from: nil)), motion: motion)
            return
        }
        let next = card(at: event.locationInWindow)
        guard next !== hovered else { return }
        collapse()
        guard let current = card(at: event.locationInWindow), let i = cards.firstIndex(of: current) else { return }
        hovered = current
        select(i, reveal: false)
        guard current.canExpand && preferences.hover else { return }
        let timer = Timer(timeInterval: Double(preferences.hoverDelay) / 1000, repeats: false) { [weak self, weak current] _ in
            guard let self, let current, self.hovered === current,
                  let window = self.window, window.isVisible, self.pressed == nil, self.card(at: self.pointerLocation(window)) === current else { return }
            self.expand(current, reveal: true)
        }
        pending = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    override func mouseExited(with event: NSEvent) {
        empty.hover(false, motion: motion)
        collapse()
    }

    private func number(at index: Int) -> Int? {
        index < 9 && preferences.numbers.visible(command: commandDown) ? index + 1 : nil
    }

    func updateModifiers(_ flags: NSEvent.ModifierFlags) {
        commandDown = flags.contains(.command)
        for (i, card) in cards.prefix(9).enumerated() { card.showShortcut(number(at: i)) }
        let shift = flags.contains(.shift)
        hints[1].stringValue = preferences.directPaste ? "↵  Paste" : "↵  Copy"
        let alternate = preferences.preferPlain ? "⇧↵  Original" : "⇧↵  Plain text"
        let quick = preferences.directPaste ? "⌘1–9  Quick paste" : "⌘1–9  Quick copy"
        hints[2].stringValue = shift || preferences.numbers == .off ? alternate : quick
    }

    // AppKit can route Command combinations through key equivalents before
    // sendEvent, including when the search field editor is first responder.
    func quickPaste(_ event: NSEvent) -> Bool {
        guard preferences.numbers != .off, event.modifierFlags.contains(.command),
              event.modifierFlags.intersection([.control, .option, .shift]).isEmpty else { return false }
        let digits = event.charactersIgnoringModifiers ?? ""
        let base = event.characters(byApplyingModifiers: []) ?? ""
        guard let number = Int(digits) ?? Int(base), (1...9).contains(number) else { return false }
        if !event.isARepeat, cards.indices.contains(number - 1) {
            pick(cards[number - 1], plain: false)
        }
        return true
    }

    func didScroll(_ event: NSEvent) {
        if let hovered, hovered !== card(at: event.locationInWindow) { collapse() }
    }

    var editingQuery: Bool { search.currentEditor() != nil }

    func consume(_ event: NSEvent) -> Bool {
        switch event.type {
        case .flagsChanged:
            updateModifiers(event.modifierFlags)
        case .mouseMoved:
            mouseMoved(with: event)
            return true
        case .keyDown:
            return quickPaste(event) || handleKey(event)
        case .leftMouseDown:
            if let card = card(at: event.locationInWindow),
               !(window?.contentView?.hitTest(event.locationInWindow) is NSScroller) {
                pending?.invalidate()
                pressed = card
                return true
            }
        case .leftMouseUp:
            if let pressed {
                self.pressed = nil
                if pressed === card(at: event.locationInWindow) {
                    pick(pressed, plain: event.modifierFlags.contains(.shift))
                }
                return true
            }
        default: break
        }
        return false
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
            if searching || strip.selection != .all { closeSearch() } else { onCancel?() }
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
