import AppKit

final class Popup: NSPanel {
    static let size = NSSize(width: 352, height: 416)
    private let history: History
    private let shell = NSVisualEffectView()
    private let body = FlippedView()
    private let list = FlippedView()
    private let scroll = NSScrollView()
    private let heading = NSTextField(labelWithString: "Clipboard")
    private let clear = NSButton(title: "Clear all", target: nil, action: nil)
    private let empty = NSTextField(labelWithString: "")
    private var cache = [ObjectIdentifier: Card]()
    private var cards = [Card]()
    private var index = 0
    private var query = ""
    private var pending: Timer?
    private var hovered: Card?
    private var expanded: Card?
    private var pressed: Card?
    private var outside: Any?
    private var isDismissing = false
    private var destination: NSRunningApplication?
    var onPick: ((Entry, Bool, NSRunningApplication?) -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(history: History) {
        self.history = history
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
        shell.material = .popover
        shell.blendingMode = .behindWindow
        shell.state = .active
        shell.wantsLayer = true
        shell.layer?.cornerRadius = 18
        shell.layer?.cornerCurve = .continuous
        shell.layer?.masksToBounds = true
        shell.layer?.borderWidth = 1
        shell.layer?.borderColor = NSColor.white.withAlphaComponent(0.17).cgColor
        contentView = shell
        body.frame = shell.bounds
        body.autoresizingMask = [.width, .height]
        body.wantsLayer = true
        shell.addSubview(body)
        heading.font = .systemFont(ofSize: 20, weight: .semibold)
        heading.lineBreakMode = .byTruncatingHead
        heading.maximumNumberOfLines = 1
        body.addSubview(heading)
        clear.isBordered = false
        clear.font = .systemFont(ofSize: 13, weight: .medium)
        clear.contentTintColor = .labelColor
        clear.target = self
        clear.action = #selector(clearAll)
        body.addSubview(clear)
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasHorizontalScroller = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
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
        layoutPanel()
        refresh()
    }

    func updateStyle() {
        switch UserDefaults.standard.integer(forKey: "style") {
        case 1: appearance = NSAppearance(named: .aqua)
        case 2: appearance = nil
        default: appearance = NSAppearance(named: .darkAqua)
        }
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        body.layer?.backgroundColor = (dark
            ? NSColor(srgbRed: 0.09, green: 0.1, blue: 0.13, alpha: 0.76)
            : NSColor(srgbRed: 0.91, green: 0.93, blue: 0.96, alpha: 0.74)).cgColor
        cards.forEach { $0.needsDisplay = true }
    }

    private func layoutPanel() {
        let w = body.bounds.width, h = body.bounds.height
        heading.frame = NSRect(x: 18, y: 14, width: w - 100, height: 28)
        clear.frame = NSRect(x: w - 80, y: 14, width: 68, height: 27)
        scroll.frame = NSRect(x: 0, y: 54, width: w, height: max(1, h - 66))
        empty.frame = NSRect(x: 12, y: h/2 - 4, width: w - 24, height: 46)
    }

    private func refresh() {
        collapse()
        pressed = nil
        let width = max(80, body.bounds.width - 26)
        var updated = [ObjectIdentifier: Card]()
        for entry in history.entries {
            let id = ObjectIdentifier(entry)
            if let card = cache[id], card.frame.width == width {
                updated[id] = card
            } else {
                updated[id] = Card(entry: entry, width: width)
            }
        }
        cache = updated
        filter()
    }

    private func filter() {
        collapse()
        pressed = nil
        let matches = history.search(query)
        cards = matches.compactMap { cache[ObjectIdentifier($0)] }
        let shown = Set(cards.map { ObjectIdentifier($0) })
        for view in list.subviews where !shown.contains(ObjectIdentifier(view)) { view.removeFromSuperview() }
        index = 0
        for (i, card) in cards.enumerated() {
            if card.superview == nil { list.addSubview(card) }
            card.selected = i == 0
        }
        empty.isHidden = !cards.isEmpty
        empty.stringValue = query.isEmpty ? "Nothing copied yet\nCopy text or an image to get started." : "No matches"
        clear.isHidden = history.entries.isEmpty || !query.isEmpty
        heading.stringValue = query.isEmpty ? "Clipboard" : "Search  “" + query + "”"
        heading.font = .systemFont(ofSize: query.isEmpty ? 20 : 15, weight: .semibold)
        heading.setFrameSize(NSSize(width: body.bounds.width - (query.isEmpty ? 100 : 36), height: 28))
        arrange()
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    private func arrange() {
        var y: CGFloat = 0
        for card in cards {
            card.setFrameOrigin(NSPoint(x: 13, y: y))
            y += card.frame.height + 8
        }
        list.setFrameSize(NSSize(width: scroll.contentSize.width, height: max(scroll.contentSize.height, y - 8)))
    }

    func show(for target: NSRunningApplication?) {
        destination = target
        history.capture()
        let rect = Placement.popup(size: Self.size, target: target)
        if rect.size != frame.size {
            setFrame(rect, display: false)
            layoutPanel()
            refresh()
        } else {
            setFrameOrigin(rect.origin)
        }
        updateStyle()
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 :
            Double(UserDefaults.standard.integer(forKey: "duration")) / 1000
        alphaValue = duration > 0 ? 0 : 1
        makeKeyAndOrderFront(nil)
        if duration > 0 {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = duration
                animator().alphaValue = 1
            }
        }
        outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak self] _ in self?.dismiss()
        }
    }

    func dismiss() {
        if let outside { NSEvent.removeMonitor(outside) }
        outside = nil
        destination = nil
        pressed = nil
        guard isVisible, !isDismissing else { return }
        isDismissing = true
        orderOut(nil)
        isDismissing = false
        query = ""
        filter()
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { dismiss() }
    }

    @objc private func clearAll() {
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
        cards[index].selected = false
        index = i
        cards[i].selected = true
        if reveal { list.scrollToVisible(cards[i].frame) }
    }

    private func collapse() {
        pending?.invalidate()
        pending = nil
        hovered = nil
        if let card = expanded {
            expanded = nil
            card.expand(false)
            arrange()
        }
    }

    private func expand(_ card: Card, reveal: Bool) {
        guard card.canExpand else { return }
        card.expand(true)
        expanded = card
        arrange()
        if reveal { list.scrollToVisible(card.frame) }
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
        let timer = Timer(timeInterval: 1, repeats: false) { [weak self, weak current] _ in
            guard let self, let current, self.hovered === current,
                  self.card(at: self.mouseLocationOutsideOfEventStream) === current else { return }
            self.expand(current, reveal: true)
        }
        pending = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    override func mouseExited(with event: NSEvent) { collapse() }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .mouseMoved:
            mouseMoved(with: event)
            return
        case .keyDown:
            handleKey(event)
            return
        case .leftMouseDown:
            if let card = card(at: event.locationInWindow),
               !(contentView?.hitTest(event.locationInWindow) is NSScroller) {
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

    private func handleKey(_ event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            if event.charactersIgnoringModifiers == "q" { NSApp.terminate(nil) }
            return
        }
        let shift = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 53: dismiss()
        case 36, 76:
            if cards.indices.contains(index) { pick(cards[index], plain: shift) }
        case 125, 126:
            collapse()
            select(index + (event.keyCode == 125 ? 1 : -1), reveal: true)
        case 121, 116:
            expanded?.scrollText(down: event.keyCode == 121)
        case 49 where query.isEmpty:
            guard cards.indices.contains(index) else { return }
            let wasExpanded = expanded != nil
            collapse()
            if !wasExpanded { expand(cards[index], reveal: true) }
        case 51, 117:
            if !query.isEmpty {
                query.removeLast()
                filter()
            } else if cards.indices.contains(index), !event.isARepeat {
                let old = index
                history.remove(cards[index].entry)
                select(min(old, cards.count - 1), reveal: true)
            }
        default:
            guard !event.modifierFlags.contains(.control), let string = event.characters,
                  string.rangeOfCharacter(from: .controlCharacters) == nil,
                  !event.modifierFlags.contains(.function) else { return }
            query += string
            filter()
        }
    }
}
