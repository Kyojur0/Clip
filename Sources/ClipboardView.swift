import AppKit

final class ClipboardView: NSView, NSTextFieldDelegate {
    private(set) var preferences: ClipPreferences
    private let history: History
    private let shell = NSVisualEffectView()
    let body = FlippedView()
    private let list = FlippedView()
    private let scroll = NSScrollView()
    private let findBackground = NSView()
    private let find = NSButton(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Search")!,
                                target: nil, action: nil)
    private let search = NSTextField()
    private let strip = FilterStrip(frame: .zero)
    private let pointerLocation: (NSWindow) -> NSPoint
    private let rowGap: CGFloat = 6
    private let sideMargin: CGFloat = 14
    private var compact: Bool { !preferences.comfortable }
    private let listTop: CGFloat = 144
    let tabs = ClipTabs(frame:.zero)
    let gifs = GIFPicker(frame:.zero)
    private var showingGIFs: Bool { tabs.selected == .gifs }
    let picker = CharacterPicker(frame:.zero)
    private var picking: Bool { tabs.selected != .clipboard }
    private let selectMode = NSButton(title:"Select",target:nil,action:nil)
    private let transform = NSButton(title:"Aa  Transform",target:nil,action:nil)
    private let action = NSButton(title:"Paste",target:nil,action:nil)
    private let join = NSPopUpButton()
    private(set) var selecting = false
    private(set) var batch = [Entry]()
    private(set) var sheet: TransformSheet?
    private var pressedTransform = false
    private var dark: Bool { effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua }
    private var tint: NSColor { preferences.accent.tint(dark:dark) }
    private var footerHeight: CGFloat { selecting ? 58 : showHints ? 83 : 55 }
    private let clear = NSButton(title: "Clear all", target: nil, action: nil)
    private let empty = EmptyStateView(frame: .zero)
    private let retention = NSTextField(labelWithString: "History clears when you quit Clip")
    private let clock = NSImageView()
    private let details = NSTextField(labelWithString: "")
    private let age = NSTextField(labelWithString: "")
    private let separator = NSBox()
    private let hint = NSTextField(labelWithString: "")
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

        for label in [hint, details, age, retention] {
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
        body.addSubview(findBackground)
        for button in [find, clear] {
            button.isBordered = false
            button.contentTintColor = .secondaryLabelColor
            button.target = self
            body.addSubview(button)
        }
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
        for view: NSView in [tabs,gifs,picker,picker.tone,selectMode,transform,action,join] {
            body.addSubview(view)
        }
        gifs.isHidden = true
        gifs.offlineOnly = preview
        gifs.onChoose = { [weak self] in self?.onPick?($0,false) }
        gifs.onSuggestion = { [weak self] text in
            guard let self else{return}
            self.search.stringValue=text
            self.window?.makeFirstResponder(self.search)
            self.search.currentEditor()?.selectedRange=NSRange(location:text.utf16.count,length:0)
        }
        gifs.onCategory = { [weak self] in
            guard let self, self.searching else { return }
            self.window?.makeFirstResponder(nil)
            self.search.isHidden = true
            self.search.stringValue = ""
            self.layoutPanel()
        }
        picker.isHidden = true
        picker.onChoose = { [weak self] in self?.onPick?($0,true) }
        tabs.changed = { [weak self] _ in self?.switchTab() }
        selectMode.action = #selector(toggleMode)
        transform.action = #selector(openTransform)
        action.action = #selector(commitSelection)
        join.addItems(withTitles:["New line","Space","Comma"])
        join.setAccessibilityLabel("Between clips")
        for b in [selectMode, transform, action] {
            b.isBordered = false
            b.target = self
            b.wantsLayer = true
            b.layer?.cornerRadius = 8
            b.font = .systemFont(ofSize:13, weight:.medium)
        }
        find.title = "Search clipboard"
        find.imagePosition = .imageLeading
        find.alignment = .left
        findBackground.wantsLayer = true
        findBackground.layer?.cornerRadius = 8
        findBackground.layer?.borderWidth = 1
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
        for label in [hint, details, age, retention] { label.textColor = muted }
        clock.contentTintColor = muted
        empty.updateColors(muted)
        tabs.tint = tint
        tabs.motion = motion
        tabs.refresh()
        findBackground.layer?.borderColor = tone.withAlphaComponent(0.12).cgColor
        findBackground.layer?.backgroundColor = tone.withAlphaComponent(0.05).cgColor
        for b in [selectMode,transform,action] {
            b.contentTintColor = tint
            b.layer?.backgroundColor = tint.withAlphaComponent(0.13).cgColor
        }
        find.contentTintColor = muted
        clear.contentTintColor = muted
        marker.needsDisplay = true
        layoutPanel()
        strip.updateColors()
        if picking && !showingGIFs { picker.configure(tabs.selected,tint:tint,motion:motion,direct:prefs.directPaste); picker.search(search.stringValue) }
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
        tabs.frame = NSRect(x:14,y:11,width:w-28,height:42)
        findBackground.isHidden = searching
        find.isHidden = searching
        let right: CGFloat = !picking || searching ? 107 : tabs.selected == .emoji ? 91 : 21
        findBackground.frame = NSRect(x:21,y:62,width:w-21-right,height:35)
        find.frame = findBackground.frame.insetBy(dx:9,dy:0)
        search.frame = findBackground.frame
        selectMode.frame = NSRect(x:w-100,y:62,width:79,height:35)
        picker.tone.frame = NSRect(x:w-81,y:62,width:60,height:35)
        clear.frame = NSRect(x:w-100,y:105,width:78,height:30)
        strip.frame = NSRect(x:21,y:103,width:w-124,height:32)
        picker.frame = NSRect(x:20,y:106,width:w-40,height:h-106)
        picker.tone.isHidden = tabs.selected != .emoji || searching
        picker.isHidden = !picking || showingGIFs
        gifs.frame = picker.frame
        gifs.isHidden = !showingGIFs
        strip.isHidden = picking
        selectMode.isHidden = picking && !searching
        selectMode.title = picking || selecting ? "Cancel" : "Select"
        selectMode.setAccessibilityLabel(picking || selecting ? "Cancel" : "Select multiple clips")
        selectMode.isEnabled = picking || selecting || !history.entries.isEmpty
        clear.isHidden = picking || selecting || (!searching && strip.selection == .all && history.entries.isEmpty)
        scroll.isHidden = picking || cards.isEmpty
        empty.isHidden = picking || !cards.isEmpty
        join.frame = NSRect(x:w-248,y:h-46,width:112,height:32)
        transform.frame = NSRect(x:w-234,y:h-41,width:119,height:32)
        action.frame = NSRect(x:w-106,y:h-41,width:84,height:32)
        if !showHints || selecting {
            transform.frame.origin.y = h-44
            action.frame.origin.y = h-44
        }
        updateActions()
        let footerY = h - footerHeight
        details.frame = NSRect(x: 24, y: footerY + 11, width: w - 148, height: 19)
        age.frame = NSRect(x: w - 120, y: footerY + 11, width: 96, height: 19)
        let vacant = cards.isEmpty
        separator.isHidden = picking || selecting || (!showHints && !vacant)
        clock.isHidden = picking || selecting || !vacant
        retention.isHidden = picking || selecting || !vacant
        details.isHidden = picking || (vacant && !selecting)
        age.isHidden = picking || selecting || vacant || !showHints
        if selecting || !showHints { details.frame = NSRect(x:22,y:h-36,width:w-273,height:21) }
        let noteWidth = min(w - 70, ceil(retention.intrinsicContentSize.width) + 2)
        let noteX = round((w - noteWidth - 22) / 2)
        clock.frame = NSRect(x: noteX, y: h - 29, width: 14, height: 14)
        retention.frame = NSRect(x: noteX + 22, y: h - 31, width: w - noteX - 42, height: 20)
        separator.frame = NSRect(x: 24, y: h - 44, width: w - 48, height: 1)
        hint.isHidden = picking || selecting || vacant || !showHints
        hint.font = .systemFont(ofSize:12)
        hint.frame = NSRect(x:24,y:h-34,width:w-263,height:20)
        scroll.frame = NSRect(x: 0, y: listTop, width: w, height: max(1, footerY - listTop))
        empty.frame = scroll.frame
    }

    private func refresh() {
        let width = max(80, body.bounds.width - 2 * sideMargin)
        let small = compact
        var updated = [ObjectIdentifier: Card]()
        for entry in history.entries {
            let id = ObjectIdentifier(entry)
            if let card = cache[id], (card.gallery || card.frame.width == width), card.compact == small, card.pointSize == preferences.fontSize {
                updated[id] = card
            } else {
                updated[id] = Card(entry: entry, width: width, compact: small, pointSize: preferences.fontSize, accent: preferences.accent)
            }
        }
        batch.removeAll { updated[ObjectIdentifier($0)] == nil }
        if let sheet, updated[ObjectIdentifier(sheet.source)] == nil { closeSheet() }
        if history.entries.isEmpty { selecting = false }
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
        let matches = history.search(picking ? "" : search.stringValue, scope: strip.selection)
        cards = matches.compactMap { cache[ObjectIdentifier($0)] }
        let shown = Set(cards.map { ObjectIdentifier($0) })
        for view in list.subviews where view !== marker && !shown.contains(ObjectIdentifier(view)) {
            view.removeFromSuperview()
        }
        index = 0
        for (i, card) in cards.enumerated() {
            if card.superview == nil { list.addSubview(card) }
            let full = max(80, body.bounds.width - 2 * sideMargin)
            card.layoutImage(gallery: strip.selection == .images, width: strip.selection == .images ? floor((full - rowGap)/2) : full)
            card.selected = i == 0
            card.showShortcut(number(at: i))
        }
        updateSelectionBadges()
        let filtered = strip.selection != .all
        scroll.isHidden = cards.isEmpty
        let state = EmptyState(scope: strip.selection, hasQuery: !search.stringValue.isEmpty)
        empty.display(cards.isEmpty ? state : nil, motion: motion)
        clear.title = searching ? "Cancel" : (filtered ? "Reset" : "Clear all")
        layoutPanel()

        arrange()
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
        updateDetails()
        updateModifiers(commandDown ? .command : [])
    }

    // Only the scroll document changes height. The panel itself is sized once on open.
    private func arrange() {
        var y: CGFloat = 0
        for (i,card) in cards.enumerated() {
            let right = card.gallery && i % 2 == 1
            let origin = NSPoint(x:sideMargin + (right ? card.frame.width + rowGap : 0),y:y)
            if card.frame.origin != origin { card.setFrameOrigin(origin) }
            if !card.gallery || right || i == cards.count-1 { y += card.frame.height + rowGap }
        }
        list.setFrameSize(NSSize(width: scroll.contentSize.width, height: max(scroll.contentSize.height, y - rowGap)))
        marker.isHidden = cards.isEmpty || strip.selection == .images
        if !glide.active, let current { marker.frame = current.frame; marker.needsDisplay = true }
    }

    func updateDetails(animated: Bool = false) {
        updateActions()
        details.stringValue = selecting ? "\(batch.count) selected" : current?.entry.details ?? ""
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
        closeSheet()
        selecting = false
        batch.removeAll()
        if picking { tabs.choose(.clipboard,animate:false) } else { closeSearch() }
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
        if picking { layoutPanel() } else { filter() }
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
        if picking { searchCollection(""); layoutPanel() } else { filter() }
    }

    private func searchCollection(_ query: String) {
        if showingGIFs { gifs.search(query) } else { picker.search(query) }
    }

    func controlTextDidChange(_ notification: Notification) {
        guard searching else { return }
        if picking { searchCollection(search.stringValue) } else { filter() }
    }

    @objc private func clearAll() {
        if searching || strip.selection != .all { closeSearch(); return }
        // Keep the empty state visible after clearing, with focus still in Clip.
        if let onClear { onClear() } else { history.clear() }
    }

    private func pick(_ card: Card, plain: Bool) {
        if selecting {
            if let i = batch.firstIndex(where: { $0 === card.entry }) { batch.remove(at:i) }
            else { batch.append(card.entry) }
            updateSelectionBadges()
            updateDetails()
            return
        }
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
        guard window?.isVisible == true, sheet == nil else { return }
        if showingGIFs { gifs.hover(event.locationInWindow); return }
        if picking { picker.hover(event.locationInWindow); return }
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
        guard !selecting && current.canExpand && preferences.hover else { return }
        let timer = Timer(timeInterval: Double(preferences.hoverDelay) / 1000, repeats: false) { [weak self, weak current] _ in
            guard let self, let current, self.hovered === current,
                  let window = self.window, window.isVisible, self.pressed == nil, self.card(at: self.pointerLocation(window)) === current else { return }
            self.expand(current, reveal: true)
        }
        pending = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    override func mouseExited(with event: NSEvent) {
        gifs.endHover()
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
        let alternate = preferences.preferPlain ? "⇧↵  Original" : "⇧↵  Plain text"
        let quick = preferences.directPaste ? "⌘1–9  Paste" : "⌘1–9  Copy"
        hint.stringValue = "↑↓  Navigate    " + (shift || preferences.numbers == .off ? alternate : quick)
    }

    // AppKit can route Command combinations through key equivalents before
    // sendEvent, including when the search field editor is first responder.
    func quickPaste(_ event: NSEvent) -> Bool {
        guard !picking, sheet == nil, preferences.numbers != .off, event.modifierFlags.contains(.command),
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
        if let sheet {
            if event.type == .keyDown { sheet.handle(event.keyCode); return true }
            return false
        }
        if picking && event.type != .keyDown && event.type != .mouseMoved { return false }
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
                pressedTransform = !selecting && card.entry.data.text != nil &&
                    card.transformRect.contains(card.convert(event.locationInWindow,from:nil))
                pressed = card
                return true
            }
        case .leftMouseUp:
            if let pressed {
                self.pressed = nil
                if pressed === card(at: event.locationInWindow) {
                    if let i = cards.firstIndex(of:pressed) { select(i,reveal:false) }
                    if pressedTransform { openTransform() }
                    else {
                        if !selecting && event.modifierFlags.contains(.command) { toggleMode() }
                        pick(pressed, plain:event.modifierFlags.contains(.shift))
                    }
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
        if event.keyCode == 48 {
            let all = ClipTab.allCases
            let i = all.firstIndex(of:tabs.selected) ?? 0
            tabs.choose(all[(i + (shift ? all.count-1 : 1)) % all.count])
            return true
        }
        if picking {
            if event.keyCode == 53 {
                if searching { closeSearch() } else if !showingGIFs || !gifs.back() { onCancel?() }
                return true
            }
            if searching && [123,124].contains(event.keyCode) { return false }
            if showingGIFs && searching && event.keyCode == 49 { return false }
            if showingGIFs ? gifs.navigate(event.keyCode,shift:shift) : picker.navigate(event.keyCode) { return true }
            if !searching && [49,51,117].contains(event.keyCode) { return true }
        }
        switch event.keyCode {
        case 53:
            if selecting { toggleMode() } else if searching || strip.selection != .all { closeSearch() } else { onCancel?() }
        case 36, 76:
            if selecting { if !batch.isEmpty { commitSelection() } }
            else if let current { pick(current, plain: shift) }
        case 123, 124:
            guard strip.selection == .images else { return false }
            collapse()
            select(index + (event.keyCode == 124 ? 1 : -1), reveal:true)
        case 125, 126:
            collapse()
            let step = strip.selection == .images ? 2 : 1
            select(index + (event.keyCode == 125 ? step : -step), reveal: true)
        case 121, 116:
            expanded?.scrollText(down: event.keyCode == 121)
        case 49 where !searching:
            guard let card = current else { return true }
            if selecting { pick(card,plain:false);return true }
            let wasExpanded = expanded != nil
            collapse()
            if !wasExpanded { expand(card, reveal: true) }
        case 51, 117:
            if searching {
                if search.currentEditor() != nil { return false }
                if !search.stringValue.isEmpty {
                    search.stringValue.removeLast()
                    if picking { searchCollection(search.stringValue) } else { filter() }
                }
            } else if !selecting, let current, !event.isARepeat {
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
            if picking { searchCollection(search.stringValue) } else { filter() }
        }
        return true
    }
}

extension ClipboardView {
    private func switchTab() {
        collapse()
        pressed = nil
        window?.makeFirstResponder(nil)
        search.isHidden = true
        search.stringValue = ""
        gifs.stop()
        let prompt = showingGIFs ? "Search GIFs" : "Search " + tabs.selected.rawValue.lowercased()
        search.placeholderString = prompt
        search.setAccessibilityLabel(prompt)
        find.title = prompt
        strip.reset()
        filter()
        if showingGIFs {
            gifs.open(preferences,tint:tint,motion:motion)
        } else if picking {
            picker.configure(tabs.selected,tint:tint,motion:motion,direct:preferences.directPaste)
        }
        if window?.isVisible == true { motion.reveal(showingGIFs ? gifs : (picking ? picker : scroll)) }
    }

    @objc private func toggleMode() {
        if picking { closeSearch();return }
        selecting.toggle()
        batch.removeAll()
        collapse()
        layoutPanel()
        updateSelectionBadges()
        updateDetails()
        arrange()
    }

    private func updateActions() {
        let verb = preferences.directPaste ? "Paste" : "Copy"
        action.title = selecting ? "\(verb) \(batch.count)" : "↵  " + verb
        action.isHidden = picking || (!selecting && cards.isEmpty)
        action.isEnabled = !selecting || !batch.isEmpty
        transform.isHidden = picking || selecting || current?.entry.data.text == nil
        join.isHidden = picking || !selecting
    }

    private func updateSelectionBadges() {
        let order = Dictionary(uniqueKeysWithValues: batch.enumerated().map { (ObjectIdentifier($0.element), $0.offset+1) })
        for card in cards {
            let n = selecting ? order[ObjectIdentifier(card.entry)] ?? 0 : nil
            if card.selectionOrder != n { card.selectionOrder = n }
        }
    }

    @objc private func commitSelection() {
        if selecting {
            let format = ClipJoin(rawValue:join.indexOfSelectedItem) ?? .line
            guard let result = format.compose(batch,plain:preferences.preferPlain) else { NSSound.beep();return }
            onPick?(result,batch.count == 1 && preferences.preferPlain)
        } else if let current { pick(current,plain:false) }
    }

    @objc private func openTransform() {
        guard let entry = current?.entry, entry.data.text != nil, sheet == nil else { return }
        collapse()
        window?.makeFirstResponder(nil)
        let panel = TransformSheet(frame:body.bounds,entry:entry,tint:tint,dark:dark,paste:preferences.directPaste)
        panel.finish = { [weak self] result in
            self?.closeSheet()
            if let result { self?.onPick?(result,true) }
        }
        sheet = panel
        body.addSubview(panel)
        motion.reveal(panel)
    }

    private func closeSheet() {
        sheet?.removeFromSuperview()
        sheet = nil
    }
}
