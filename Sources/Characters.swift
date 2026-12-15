import AppKit

enum ClipTab: String, CaseIterable {
    case clipboard = "Clipboard"
    case emoji = "Emoji"
    case symbols = "Symbols"
    case kaomoji = "Kaomoji"
    case gifs = "GIFs"
}

struct Glyph {
    let group: String
    let value: String
    let name: String
    let keywords: String
    let tones: [String]

    func display(_ tone: Int) -> String {
        tones.indices.contains(tone - 1) ? tones[tone - 1] : value
    }

    // Offline, fully-qualified Unicode 15.1 emoji with single-tone variants.
    static let catalog: [ClipTab: [Glyph]] = {
        #if CLIP_TEST
            let url = URL(fileURLWithPath: "Resources/Characters.tsv")
        #else
            guard let url = Bundle.main.url(forResource: "Characters", withExtension: "tsv") else { return [:] }
        #endif
        guard let data = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var result = [ClipTab: [Glyph]]()
        for row in data.split(separator: "\n") {
            let f = row.components(separatedBy: "\t")
            guard f.count >= 4, let tab = ClipTab(rawValue: f[0]) else { continue }
            result[tab, default: []].append(
                Glyph(
                    group: f[1], value: f[2], name: f[3],
                    keywords: f.dropFirst().joined(separator: " ").lowercased(), tones: Array(f.dropFirst(5))))
        }
        return result
    }()
}

final class ClipTabs: FlippedView {
    private let track = NSView()
    private var buttons = [NSButton]()
    private let glide = LayoutMotion()
    var changed: ((ClipTab) -> Void)?
    var motion = Motion.current
    var tint = NSColor.controlAccentColor
    private(set) var selected = ClipTab.clipboard
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 11
        track.wantsLayer = true
        track.layer?.cornerRadius = 8
        addSubview(track)
        for (i, tab) in ClipTab.allCases.enumerated() {
            let b = NSButton(title: tab.rawValue, target: self, action: #selector(clickTab(_:)))
            b.tag = i
            b.isBordered = false
            b.image = NSImage(
                systemSymbolName: ["list.clipboard", "face.smiling", "character", "cat", "film"][i],
                accessibilityDescription: nil)
            b.imagePosition = .imageLeading
            b.imageHugsTitle = true
            buttons.append(b)
            addSubview(b)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        let width = (bounds.width - 8) / CGFloat(buttons.count)
        for (i, b) in buttons.enumerated() {
            b.frame = NSRect(x: 4 + CGFloat(i) * width, y: 4, width: width, height: bounds.height - 8)
            b.imagePosition = width < 100 ? .noImage : .imageLeading
        }
        if !glide.active { refresh() }
    }
    @objc private func clickTab(_ sender: NSButton) { choose(ClipTab.allCases[sender.tag]) }
    func choose(_ tab: ClipTab, animate: Bool = true) {
        guard selected != tab else { return }
        selected = tab
        refresh(animate)
        changed?(tab)
    }
    func refresh(_ animate: Bool = false) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        layer?.backgroundColor = NSColor.black.withAlphaComponent(dark ? 0.33 : 0.065).cgColor
        track.layer?.backgroundColor = (dark ? NSColor(white: 0.195, alpha: 1) : .white).cgColor
        for (tab, b) in zip(ClipTab.allCases, buttons) {
            let active = tab == selected
            b.contentTintColor = active ? tint : .secondaryLabelColor
            b.font = .systemFont(ofSize: 13, weight: .medium)
            b.setAccessibilityValue(active ? "Selected" : "Not selected")
            if active {
                let a = track.frame
                let end = b.frame
                glide.run(in: self, for: animate ? motion.highlight : 0) { [weak self] t in
                    self?.track.frame = end.offsetBy(dx: (a.minX - end.minX) * (1 - t), dy: 0)
                }
            }
        }
    }
}

final class CharacterPicker: FlippedView {
    let category = NSPopUpButton()
    let tone = NSPopUpButton()
    let scroll = NSScrollView()
    private let grid = FlippedView()
    private let matches = NSTextField(labelWithString: "")
    private let total = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private let paste = NSButton(title: "Paste", target: nil, action: nil)
    private let line = NSBox()
    private var recents = [ClipTab: [Glyph]]()
    private var items = [Glyph]()
    private var selection = -1
    private var columns = 8
    private var tab = ClipTab.emoji
    private var query = ""
    private var tint = NSColor.controlAccentColor
    private var motion = Motion.current
    private let rowHeight: CGFloat = 47
    private struct Row {
        let y: CGFloat
        let indices: Range<Int>
    }
    private var rows = [Row]()
    private var sections = [(name: String, row: Int)]()
    private var rowForItem = [Int]()
    private var cells = [Int: NSButton]()
    private var pool = [NSButton]()
    private var rebuilding = false
    private var lastVisible: Range<Int>?
    var onChoose: ((Entry) -> Void)?
    var selectedValue: String? {
        items.indices.contains(selection) ? items[selection].display(tone.indexOfSelectedItem) : nil
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        tone.addItems(withTitles: ["👋", "👋🏻", "👋🏼", "👋🏽", "👋🏾", "👋🏿"])
        tone.setAccessibilityLabel("Skin tone")
        category.setAccessibilityLabel("Jump to category")
        for p in [category, tone] {
            p.target = self
            p.action = #selector(changeCategory(_:))
            p.isBordered = false
        }
        paste.target = self
        paste.isBordered = false
        paste.action = #selector(action(_:))
        paste.font = .systemFont(ofSize: 14, weight: .medium)
        total.alignment = .right
        total.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        total.textColor = .secondaryLabelColor
        line.boxType = .separator
        detail.lineBreakMode = .byTruncatingTail
        paste.wantsLayer = true
        paste.layer?.cornerRadius = 8
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasHorizontalScroller = false
        scroll.horizontalScrollElasticity = .none
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.verticalLineScroll = rowHeight
        scroll.documentView = grid
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(didScroll),
            name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        for v: NSView in [category, matches, total, scroll, detail, line, paste] { addSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ tab: ClipTab, tint: NSColor, motion: Motion, direct: Bool) {
        self.tab = tab
        self.tint = tint
        self.motion = motion
        paste.title = direct ? "↵  Paste" : "↵  Copy"
        paste.contentTintColor = tint
        paste.layer?.backgroundColor = tint.withAlphaComponent(0.15).cgColor
        search("")
    }

    func search(_ text: String) {
        query = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let source = Glyph.catalog[tab] ?? []
        if query.isEmpty {
            items = source
        } else {
            var seen = Set<String>()
            items = source.filter { $0.keywords.contains(query) && seen.insert($0.value).inserted }
        }
        render()
    }

    @objc private func changeCategory(_ sender: NSPopUpButton) {
        if sender === tone {
            for (i, b) in cells { configureButton(b, i) }
            updateDetail()
            return
        }
        let i = category.indexOfSelectedItem
        guard sections.indices.contains(i) else { return }
        let row = rows[sections[i].row]
        jump(to: row.y)
        // A short final section cannot always scroll all the way to the top.
        category.selectItem(at: i)
        select(row.indices.lowerBound)
    }

    private func jump(to y: CGFloat) {
        let top = min(max(0, y), max(0, grid.bounds.height - scroll.contentSize.height))
        scroll.contentView.scroll(to: NSPoint(x: 0, y: top))
        scroll.reflectScrolledClipView(scroll.contentView)
        didScroll()
    }

    private func render() {
        rebuilding = true
        let w = bounds.width
        let h = bounds.height
        columns = tab == .kaomoji ? 3 : 8
        category.frame = NSRect(x: 0, y: 0, width: w - 106, height: 32)
        category.isHidden = !query.isEmpty
        matches.frame = NSRect(x: 4, y: 6, width: w - 106, height: 21)
        matches.stringValue = items.isEmpty ? "No matches" : "Search results"
        matches.isHidden = query.isEmpty
        total.frame = NSRect(x: w - 104, y: 7, width: 100, height: 19)
        total.stringValue = String(Set(items.map(\.value)).count)
        scroll.frame = NSRect(x: 0, y: 36, width: w, height: max(1, h - 93))
        line.frame = NSRect(x: 2, y: h - 53, width: w - 4, height: 1)
        detail.frame = NSRect(x: 4, y: h - 39, width: w - 105, height: 23)
        paste.frame = NSRect(x: w - 91, y: h - 44, width: 90, height: 35)
        paste.isEnabled = !items.isEmpty
        detail.stringValue = ""
        selection = -1
        let recent = query.isEmpty ? Array((recents[tab] ?? []).prefix(columns)) : []
        items.insert(contentsOf: recent, at: 0)
        rows.removeAll(keepingCapacity: true)
        sections.removeAll()
        rowForItem.removeAll(keepingCapacity: true)
        grid.subviews.compactMap { $0 as? NSTextField }.forEach { $0.removeFromSuperview() }
        recycleAll()
        var y: CGFloat = 0
        var start = 0
        while start < items.count {
            var end = start + 1
            if start < recent.count {
                end = recent.count
            } else {
                while end < items.count && (items[end].group == items[start].group || !query.isEmpty) { end += 1 }
            }
            if query.isEmpty {
                let title = start < recent.count ? "Recently used" : items[start].group
                sections.append((title, rows.count))
                if start != 0 {
                    let label = NSTextField(labelWithString: title)
                    label.frame = NSRect(x: 4, y: y + 6, width: w - 10, height: 18)
                    label.font = .systemFont(ofSize: 12, weight: .medium)
                    label.textColor = .secondaryLabelColor
                    grid.addSubview(label)
                    y += 30
                }
            }
            while start < end {
                let range = start..<min(end, start + columns)
                rowForItem.append(contentsOf: repeatElement(rows.count, count: range.count))
                rows.append(Row(y: y, indices: range))
                y += rowHeight
                start = range.upperBound
            }
            y += 8
        }
        category.removeAllItems()
        category.addItems(withTitles: sections.map(\.name))
        grid.setFrameSize(NSSize(width: scroll.contentSize.width, height: max(y, scroll.contentSize.height)))
        select(recent.count)
        rebuilding = false
        jump(to: 0)
    }

    private func recycleAll() {
        for b in cells.values {
            b.isHidden = true
            pool.append(b)
        }
        cells.removeAll(keepingCapacity: true)
        lastVisible = nil
    }

    private func configureButton(_ b: NSButton, _ i: Int) {
        let item = items[i]
        let row = rows[rowForItem[i]]
        let cw = (grid.bounds.width - 6) / CGFloat(columns)
        b.frame = NSRect(
            x: floor(CGFloat(i - row.indices.lowerBound) * cw) + 2, y: row.y + 2, width: floor(cw) - 4,
            height: rowHeight - 4)
        let value = item.display(tone.indexOfSelectedItem)
        let font = NSFont.systemFont(ofSize: tab == .emoji ? 28 : tab == .symbols ? 24 : 16)
        let width = (value as NSString).size(withAttributes: [.font: font]).width
        let size = font.pointSize * min(1, (b.frame.width - 8) / max(1, width))
        b.attributedTitle = NSAttributedString(
            string: value,
            attributes: [
                .font: NSFont.systemFont(ofSize: max(10, size)), .foregroundColor: NSColor.labelColor,
            ])
        b.tag = i
        b.layer?.removeAnimation(forKey: "glyph.hover")
        b.toolTip = item.name
        b.setAccessibilityLabel(item.name + " " + value)
        style(b, i == selection)
        b.isHidden = false
    }

    // Keep only the visible rows and one row of overscan on either side.
    @objc private func didScroll() {
        guard !rebuilding, !rows.isEmpty else { return }
        let rect = scroll.documentVisibleRect
        var lo = 0
        var hi = rows.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if rows[mid].y + rowHeight <= rect.minY { lo = mid + 1 } else { hi = mid }
        }
        let top = min(lo, rows.count - 1)
        let first = max(0, top - 1)
        var end = top
        while end + 1 < rows.count && rows[end].y < rect.maxY { end += 1 }
        let range = rows[first].indices.lowerBound..<rows[end].indices.upperBound
        if let i = sections.lastIndex(where: { $0.row <= top }), category.indexOfSelectedItem != i {
            category.selectItem(at: i)
        }
        // Keep Return and the footer tied to a visible row after a wheel gesture.
        if items.indices.contains(selection) {
            let y = rows[rowForItem[selection]].y
            if y + rowHeight <= rect.minY || y >= rect.maxY {
                let firstFull = top + (rows[top].y < rect.minY ? 1 : 0)
                select(rows[min(firstFull, rows.count - 1)].indices.lowerBound)
            }
        }
        guard lastVisible != range else { return }
        lastVisible = range
        for i in cells.keys.filter({ !range.contains($0) }) {
            if let b = cells.removeValue(forKey: i) {
                b.isHidden = true
                pool.append(b)
            }
        }
        for i in range where cells[i] == nil {
            let b: NSButton
            if let reused = pool.popLast() {
                b = reused
            } else {
                b = NSButton(title: "", target: self, action: #selector(action(_:)))
                b.isBordered = false
                b.wantsLayer = true
                b.layer?.cornerRadius = 9
                grid.addSubview(b)
            }
            cells[i] = b
            configureButton(b, i)
        }
    }
    private func style(_ button: NSButton, _ selected: Bool) {
        button.layer?.backgroundColor =
            (selected
            ? tint.withAlphaComponent(0.18)
            : NSColor.gray.withAlphaComponent(tab == .kaomoji ? 0.11 : 0)).cgColor
        button.layer?.borderWidth = selected ? 1 : 0
        button.layer?.borderColor = tint.withAlphaComponent(0.35).cgColor
    }
    private func updateDetail() {
        guard items.indices.contains(selection) else { return }
        detail.stringValue = items[selection].display(tone.indexOfSelectedItem) + "   " + items[selection].name
    }
    private func select(_ i: Int, reveal: Bool = false) {
        guard items.indices.contains(i) else { return }
        if let b = cells[selection] { style(b, false) }
        selection = i
        if reveal {
            let row = rows[rowForItem[i]]
            grid.scrollToVisible(NSRect(x: 0, y: row.y, width: 1, height: rowHeight))
        }
        if let b = cells[i] { style(b, true) }
        updateDetail()
    }
    func hover(_ point: NSPoint) {
        let p = grid.convert(point, from: nil)
        guard grid.visibleRect.contains(p) else { return }
        if let b = cells.values.first(where: { $0.frame.contains(p) }), b.tag != selection {
            select(b.tag)
            if motion.highlight > 0 {
                let pop = CAKeyframeAnimation(keyPath: "transform.scale")
                pop.values = [1, 1.16, 1]
                pop.duration = motion.highlight
                b.layer?.add(pop, forKey: "glyph.hover")
            }
        }
    }
    @objc private func action(_ b: NSButton) {
        if b !== paste { select(b.tag) }
        commit()
    }
    func commit() {
        guard let value = selectedValue, let entry = Entry(Snapshot(text: value), transient: true) else { return }
        let item = items[selection]
        var used = recents[tab] ?? []
        used.removeAll { $0.value == item.value }
        recents[tab] = Array(([item] + used).prefix(columns))
        onChoose?(entry)
    }
    func navigate(_ key: UInt16) -> Bool {
        if key == 36 || key == 76 {
            commit()
            return true
        }
        guard [116, 121, 123, 124, 125, 126].contains(key) else { return false }
        guard items.indices.contains(selection) else { return true }
        if key == 123 || key == 124 {
            select(selection + (key == 123 ? -1 : 1), reveal: true)
            return true
        }
        let row = rowForItem[selection]
        let col = selection - rows[row].indices.lowerBound
        let stride = key == 116 || key == 121 ? max(1, Int(scroll.contentSize.height / rowHeight)) : 1
        let target = min(rows.count - 1, max(0, row + (key == 116 || key == 126 ? -stride : stride)))
        let range = rows[target].indices
        select(min(range.upperBound - 1, range.lowerBound + col), reveal: true)
        return true
    }
}
