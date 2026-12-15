import AppKit

private final class GIFShade: NSView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class GIFCell: NSImageView {
  let star = NSButton()
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return hit === caption ? self : hit
  }
  let caption = NSTextField(labelWithString: "")
  var load: Task<Void, Never>?
  var commit: ((Bool) -> Void)?
  override func mouseDown(with event: NSEvent) { commit?(event.modifierFlags.contains(.shift)) }
  override func accessibilityPerformPress() -> Bool {
    commit?(false)
    return true
  }
  func releasePreview() {
    load?.cancel()
    load = nil
    animates = false
    image = nil
    layer?.removeAnimation(forKey: "loading")
  }
}

final class GIFPicker: FlippedView {
  private let scroll = NSScrollView()
  private let doc = FlippedView()
  private let message = NSTextField(wrappingLabelWithString: "")
  private let footer = NSTextField(labelWithString: "")
  private let setup = NSButton(title: "", target: nil, action: nil)
  private let retry = NSButton(title: "Retry", target: nil, action: nil)
  private var buttons = [NSButton]()
  private var cells = [Int: GIFCell]()
  private var frames = [NSRect]()
  private var client: KLIPY?
  var readKey: () -> String? = GIFAccess.key
  private var pageTask: Task<Void, Never>?
  private var pasteTask: Task<Void, Never>?
  private var next: String?
  private var category = 0
  private var covers = false
  private let suggestions = NSStackView()
  private var fetchingPrefix: String?
  private var lastRequest: TimeInterval = -1
  private var favourites = [GIFItem]()
  private var recent = [GIFItem]()
  private var columns: Int { covers ? 2 : 3 }
  private var topics: [(String, Int, String)] {
    [
      (client == nil ? "All" : "Trending", 2, ""), ("Reactions", 3, "reactions"),
      ("Memes", 4, "memes"), ("Love", 1, "love"), ("Cats", 0, "cat"), ("Funny", 5, "funny"),
      ("Celebration", 7, "party"), ("Chill", 8, "chill"),
    ]
  }
  var onSuggestion: ((String) -> Void)?
  private var coverIndex: Int?
  private var topicMode: Bool { category == 0 && coverIndex == nil && query.isEmpty }
  private func same(_ a: GIFItem, _ b: GIFItem) -> Bool { a.local == b.local && a.id == b.id }
  private func starred(_ item: GIFItem) -> Bool { favourites.contains { same($0, item) } }
  private func configureStar(_ cell: GIFCell, _ i: Int) {
    let fav = starred(items[i])
    cell.star.isHidden = covers || (!fav && hovered != i && selection != i)
    cell.star.image = NSImage(
      systemSymbolName: fav ? "star.fill" : "star", accessibilityDescription: nil)
    cell.star.contentTintColor = fav ? .systemYellow : .white
    cell.star.setAccessibilityLabel(fav ? "Remove from favourites" : "Add to favourites")
  }
  @objc private func toggleStar(_ b: NSButton) {
    guard !covers, items.indices.contains(b.tag) else { return }
    let item = items[b.tag]
    if starred(item) {
      favourites.removeAll { same($0, item) }
    } else {
      favourites.insert(item, at: 0)
    }
    if category == 1 { reload("", delay: false) } else { select(selection) }
  }
  private func updateSuggestions() {
    suggestions.arrangedSubviews.forEach { $0.removeFromSuperview() }
    let phrases = [
      "cat crying", "cat love", "cat funny", "sleepy cat", "duck happy", "duck love", "frog chill",
      "frog funny", "love heart", "yes party", "wow surprise", "funny", "meme", "sad tears", "nope",
    ]
    let choices = phrases.filter {
      $0.localizedCaseInsensitiveContains(query) && $0.lowercased() != query.lowercased()
    }
    if coverIndex == nil && !query.isEmpty && category == 0 {
      let options =
        choices.isEmpty && client != nil
        ? ["funny", "reaction", "meme"].map { String(query.prefix(9)) + " " + $0 }
        : Array(choices.prefix(3))
      for text in options {
        let b = NSButton(title: text, target: self, action: #selector(suggest(_:)))
        b.bezelStyle = .roundRect
        b.font = .systemFont(ofSize: 12)
        suggestions.addArrangedSubview(b)
      }
    }
    suggestions.isHidden = suggestions.arrangedSubviews.isEmpty
    needsLayout = true
  }
  @objc private func suggest(_ b: NSButton) {
    onSuggestion?(b.title)
    search(b.title)
  }
  func back() -> Bool {
    guard !covers else { return false }
    category = 0
    coverIndex = nil
    reload("", delay: false)
    return true
  }
  private var query = ""
  private var selection = 0
  private var hovered: Int?
  private var timer: Timer?
  private var prefs = ClipPreferences()
  private var tint = NSColor.controlAccentColor
  private var motion = Motion.current
  private var ready = false
  private var arranging = false
  private var previousWidth: CGFloat = 0
  private(set) var items = [GIFItem]()
  var onChoose: ((Entry) -> Void)?
  var onSetup: (() -> Void)?
  var onCategory: (() -> Void)?
  var offlineOnly = false
  var preferOnlineLink = false
  override init(frame: NSRect) {
    super.init(frame: frame)
    for (i, title) in ["Discover", "Favourites", "Recent"].enumerated() {
      let b = NSButton(title: title, target: self, action: #selector(categoryClick(_:)))
      b.isBordered = false
      b.font = .systemFont(ofSize: 13, weight: .medium)
      b.image = NSImage(
        systemSymbolName: ["square.grid.2x2", "star", "clock"][i], accessibilityDescription: nil)
      b.imagePosition = .imageLeading
      b.imageHugsTitle = true
      b.tag = i
      b.wantsLayer = true
      b.layer?.cornerRadius = 8
      buttons.append(b)
      addSubview(b)
    }
    suggestions.orientation = .horizontal
    suggestions.alignment = .centerY
    suggestions.distribution = .fillEqually
    suggestions.isHidden = true
    addSubview(suggestions)
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.scrollerStyle = .overlay
    scroll.autohidesScrollers = true
    scroll.documentView = doc
    scroll.contentView.postsBoundsChangedNotifications = true
    NotificationCenter.default.addObserver(
      self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification,
      object: scroll.contentView)
    addSubview(scroll)
    message.alignment = .center
    message.textColor = .secondaryLabelColor
    footer.textColor = .secondaryLabelColor
    footer.font = .systemFont(ofSize: 12)
    footer.lineBreakMode = .byTruncatingTail
    setup.isBordered = false
    setup.target = self
    setup.action = #selector(settings)
    setup.font = .systemFont(ofSize: 12, weight: .medium)
    retry.target = self
    retry.action = #selector(again)
    for view: NSView in [footer, message, retry, setup] { addSubview(view) }
    retry.isHidden = true
    message.isHidden = true
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layout() {
    super.layout()
    let w = bounds.width
    let h = bounds.height
    var x: CGFloat = 0
    for (b, weight) in zip(buttons, [0.33, 0.36, 0.31]) {
      let width = w * weight
      b.frame = NSRect(x: x, y: 0, width: width - 2, height: 31)
      x += width
    }
    suggestions.frame = NSRect(x: 0, y: 35, width: w, height: 27)
    let top: CGFloat = suggestions.isHidden ? 37 : 66
    scroll.frame = NSRect(x: 0, y: top, width: w, height: max(1, h - top - 42))
    message.frame = NSRect(x: 15, y: h / 2 - 36, width: w - 30, height: 50)
    retry.frame = NSRect(x: w / 2 - 48, y: h / 2 + 10, width: 96, height: 30)
    footer.frame = NSRect(x: 3, y: h - 30, width: w - 144, height: 19)
    setup.frame = NSRect(x: w - 139, y: h - 35, width: 139, height: 28)
    if previousWidth != w {
      previousWidth = w
      arrange()
    }
  }
  func open(_ prefs: ClipPreferences, tint: NSColor, motion: Motion) {
    coverIndex = nil
    self.prefs = prefs
    self.tint = tint
    self.motion = motion
    client = offlineOnly ? nil : readKey().map { KLIPY(key: $0) }
    if client == nil && !offlineOnly {
      favourites.removeAll { !$0.local }
      recent.removeAll { !$0.local }
    }
    setup.isHidden = offlineOnly
    setup.title = client == nil ? "Set up online GIFs…" : "Powered by KLIPY"
    setup.contentTintColor = tint
    setup.setAccessibilityLabel("Online GIF settings")
    category = 0
    ready = true
    search("")
  }
  @objc private func settings() { onSetup?() }
  @objc private func categoryClick(_ sender: NSButton) {
    onCategory?()
    category = sender.tag
    coverIndex = nil
    reload("", delay: false)
  }
  func search(_ text: String) {
    guard ready else { return }
    category = 0
    coverIndex = nil
    reload(text.trimmingCharacters(in: .whitespacesAndNewlines), delay: !text.isEmpty)
  }
  private func hint() {
    if covers {
      footer.stringValue = "↑↓  Navigate     ↵  Explore"
      return
    }
    let verb = prefs.directPaste ? "Paste" : "Copy"
    if preferOnlineLink && client != nil {
      footer.stringValue = "↵  " + verb + " GIF link in Codex"
      return
    }
    footer.stringValue =
      client == nil
      ? "Offline samples   ·   ↵  " + verb : "↵  " + verb + " GIF     ⇧↵  " + verb + " link"
  }
  private func clear() {
    fetchingPrefix = nil
    pageTask?.cancel()
    pageTask = nil
    pasteTask?.cancel()
    pasteTask = nil
    endHover()
    for cell in cells.values {
      cell.releasePreview()
      cell.removeFromSuperview()
    }
    cells.removeAll()
    frames = []
    items = []
    next = nil
    selection = 0
    message.isHidden = true
    retry.isHidden = true
    scroll.contentView.scroll(to: .zero)
  }
  func stop() {
    ready = false
    clear()
    client = nil
    query = ""
  }
  private func reload(_ text: String, delay: Bool) {
    // Let a prefix finish while more letters arrive. Even on a slow connection
    // continuous typing must not starve the grid of every response.
    if delay, let prefix = fetchingPrefix, text.hasPrefix(prefix), category == 0 {
      query = text
      updateSuggestions()
      return
    }
    fetchingPrefix = nil
    let keep =
      delay && client != nil && !covers && category == 0 && !items.isEmpty && !query.isEmpty
    if keep {
      pageTask?.cancel()
      pageTask = nil
      pasteTask?.cancel()
      pasteTask = nil
      next = nil
      endHover()
    } else {
      clear()
    }
    query = text
    covers = topicMode
    updateSuggestions()
    hint()
    for b in buttons {
      let active = b.tag == category
      b.contentTintColor = active ? tint : .secondaryLabelColor
      b.layer?.backgroundColor =
        active ? tint.withAlphaComponent(0.15).cgColor : NSColor.clear.cgColor
      b.setAccessibilityValue(active ? "Selected" : "Not selected")
    }
    if covers {
      let samples = GIFItem.samples("")
      append(
        GIFPage(
          items: topics.compactMap { topic in samples.first { $0.id == String(topic.1) } },
          next: nil))
    } else if category != 0 {
      let showing = (category == 1 ? favourites : recent).filter { $0.local == (client == nil) }
      append(GIFPage(items: showing, next: nil))
      message.stringValue =
        category == 1 ? "Star a GIF to see it here." : "GIFs you choose will appear here."
    } else if client == nil {
      append(GIFPage(items: GIFItem.samples(query), next: nil))
    } else {
      loadPage(delay)
    }
  }
  @objc private func again() { reload(query, delay: false) }
  private func loadPage(_ delay: Bool) {
    guard let client, pageTask == nil else { return }
    let text = query
    let position = next
    if items.isEmpty {
      message.stringValue = "Searching KLIPY…"
      message.isHidden = false
    }
    next = nil
    // Base the next deadline on the last request, never the last keystroke.
    let remaining = delay ? max(0, lastRequest + 0.32 - ProcessInfo.processInfo.systemUptime) : 0
    if delay { footer.stringValue = "Searching KLIPY…" }
    pageTask = Task { [weak self] in
      do {
        if remaining > 0 { try await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000)) }
        try Task.checkCancellation()
        if delay { self?.fetchingPrefix = text }
        self?.lastRequest = ProcessInfo.processInfo.systemUptime
        let page = try await client.page(text, position)
        guard !Task.isCancelled, let self else { return }
        self.pageTask = nil
        self.fetchingPrefix = nil
        let pending = self.query != text
        if position == nil { self.clear() }
        self.hint()
        self.append(pending ? GIFPage(items: page.items, next: nil) : page)
        if pending { self.loadPage(true) }
      } catch {
        guard !Task.isCancelled, let self else { return }
        self.pageTask = nil
        self.fetchingPrefix = nil
        if position == nil {
          self.clear()
          self.message.isHidden = false
          self.hint()
        }
        let reason: String
        switch error {
        case GIFError.key: reason = "Check your KLIPY key in Settings."
        case GIFError.limit: reason = "KLIPY request limit reached. Try later."
        default: reason = "Couldn’t load GIFs. Check your connection."
        }
        if self.items.isEmpty {
          self.message.stringValue = reason
          self.retry.isHidden = false
        } else {
          self.footer.stringValue = reason
        }
      }
    }
  }
  private func append(_ page: GIFPage) {
    var seen = Set(items.map(\.id))
    let added = page.items.filter { seen.insert($0.id).inserted }
    items += added
    next = added.isEmpty ? nil : page.next
    message.isHidden = !items.isEmpty
    if items.isEmpty {
      message.stringValue =
        client == nil
        ? "No offline matches. Try “cat” or “love”." : "No GIFs found. Try another search."
    }
    arrange()
  }
  private func arrange() {
    guard bounds.width > 24 else { return }
    arranging = true
    let width = floor((bounds.width - 6 - CGFloat(columns - 1) * 7) / CGFloat(columns))
    var heights = [CGFloat](repeating: 3, count: columns)
    frames = items.enumerated().map { i, item in
      let col = i % columns
      let frame = NSRect(
        x: 3 + CGFloat(col) * (width + 7), y: heights[col], width: width,
        height: covers ? 104 : round(width * item.ratio))
      heights[col] = frame.maxY + 7
      return frame
    }
    doc.frame.size = NSSize(width: bounds.width, height: heights.max() ?? 0)
    for (i, b) in cells { b.frame = frames[i] }
    arranging = false
    scrolled()
  }
  @objc private func scrolled() {
    guard ready, !arranging, !frames.isEmpty else { return }
    endHover()
    let visible = scroll.documentVisibleRect
    for (i, cell) in cells where !frames[i].intersects(visible) {
      cell.releasePreview()
      cell.removeFromSuperview()
      cells[i] = nil
    }
    for (i, frame) in frames.enumerated() where frame.intersects(visible) && cells[i] == nil {
      let cell = GIFCell(frame: frame)
      cell.wantsLayer = true
      cell.layer?.cornerRadius = 11
      cell.layer?.masksToBounds = true
      cell.layer?.backgroundColor = NSColor.secondaryLabelColor.withAlphaComponent(0.13).cgColor
      cell.imageScaling = .scaleProportionallyUpOrDown
      cell.setAccessibilityRole(.button)
      cell.setAccessibilityLabel(covers ? topics[i].0 : items[i].title)
      if covers {
        let color = [
          0x95d8cc, 0xffc84c, 0xb8abe4, 0xffc2d2, 0x91bcec, 0xf48c58, 0x7061bc, 0xa39dcc,
        ][i]
        cell.layer?.backgroundColor =
          NSColor(
            srgbRed: CGFloat(color >> 16) / 255, green: CGFloat((color >> 8) & 255) / 255,
            blue: CGFloat(color & 255) / 255, alpha: 1
          ).cgColor
        cell.imageAlignment = .alignRight
        let caption = cell.caption
        caption.stringValue = topics[i].0
        caption.font = .systemFont(ofSize: 17, weight: .bold)
        caption.textColor = .white
        caption.frame = NSRect(x: 12, y: 10, width: frame.width - 20, height: 24)
        let shade = CAGradientLayer()
        shade.frame = cell.bounds
        shade.colors = [NSColor.black.withAlphaComponent(0.74).cgColor, NSColor.clear.cgColor]
        shade.startPoint = CGPoint(x: 0, y: 0.1)
        shade.endPoint = CGPoint(x: 0.9, y: 0.8)
        let overlay = GIFShade(frame: cell.bounds)
        overlay.wantsLayer = true
        overlay.layer?.addSublayer(shade)
        cell.addSubview(overlay)
        caption.wantsLayer = true
        caption.layer?.zPosition = 2
        cell.addSubview(caption)
      } else {
        let star = cell.star
        star.tag = i
        star.target = self
        star.action = #selector(toggleStar(_:))
        star.frame = NSRect(x: frame.width - 35, y: frame.height - 35, width: 29, height: 29)
        star.isBordered = false
        star.wantsLayer = true
        star.layer?.cornerRadius = 14.5
        star.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.68).cgColor
        cell.addSubview(star)
      }
      cell.commit = { [weak self] shift in self?.commit(i, link: shift) }
      doc.addSubview(cell)
      cells[i] = cell
      if motion.factor > 0 {
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 0.4
        pulse.toValue = 1
        pulse.autoreverses = true
        pulse.duration = 0.65
        pulse.repeatCount = .infinity
        cell.layer?.add(pulse, forKey: "loading")
      }
      let url = items[i].preview
      cell.load = Task { [weak cell] in
        let data = try? await KLIPY.gif(url, preview: true)
        guard let cell, !Task.isCancelled else { return }
        cell.layer?.removeAnimation(forKey: "loading")
        cell.image =
          data.flatMap { NSImage(data: $0) }
          ?? NSImage(systemSymbolName: "photo", accessibilityDescription: "Preview unavailable")
        cell.animates = self.motion.factor > 0
      }
    }
    if !cells.isEmpty && cells[selection] == nil {
      selection = cells.keys.min() ?? selection
    }
    select(selection)
    if next != nil && visible.maxY > doc.frame.height - 150 { loadPage(false) }
  }
  private func select(_ i: Int) {
    selection = i
    for (n, b) in cells {
      if !covers { configureStar(b, n) }
      b.layer?.borderColor = tint.cgColor
      b.layer?.borderWidth = n == i ? 2 : 0
    }
  }
  func endHover() {
    timer?.invalidate()
    timer = nil
    if let i = hovered, let b = cells[i] { zoom(b, to: 1) }
    hovered = nil
    if !covers { select(selection) }
  }
  private func zoom(_ cell: GIFCell, to scale: CGFloat) {
    guard let layer = cell.layer else { return }
    let start = layer.presentation()?.transform ?? layer.transform
    let target = CATransform3DMakeScale(scale, scale, 1)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.transform = target
    layer.zPosition = scale > 1 ? 1 : 0
    CATransaction.commit()
    if motion.preview > 0 {
      let a = CABasicAnimation(keyPath: "transform")
      a.fromValue = NSValue(caTransform3D: start)
      a.toValue = NSValue(caTransform3D: target)
      a.duration = motion.preview
      a.timingFunction = CAMediaTimingFunction(name: .easeOut)
      layer.add(a, forKey: "hover")
    }
  }
  func hover(_ point: NSPoint) {
    let p = doc.convert(point, from: nil)
    let hit = cells.keys.first { frames[$0].contains(p) && scroll.documentVisibleRect.contains(p) }
    guard hit != hovered else { return }
    endHover()
    guard let hit else { return }
    hovered = hit
    select(hit)
    guard prefs.hover else { return }
    timer = Timer.scheduledTimer(withTimeInterval: Double(prefs.hoverDelay) / 1000, repeats: false)
    { [weak self] _ in
      guard let self, self.hovered == hit, let cell = self.cells[hit] else { return }
      self.zoom(cell, to: 1.1)
    }
  }
  func navigate(_ key: UInt16, shift: Bool) -> Bool {
    if key == 36 || key == 76 {
      commit(selection, link: shift)
      return true
    }
    if key == 49 && !covers && query.isEmpty, let cell = cells[selection] {
      toggleStar(cell.star)
      return true
    }
    guard
      let delta = [
        123: -1, 124: 1, 125: columns, 126: -columns, 121: 3 * columns, 116: -3 * columns,
      ][Int(key)]
    else {
      return false
    }
    guard !frames.isEmpty else { return true }
    endHover()
    select(max(0, min(selection + delta, frames.count - 1)))
    doc.scrollToVisible(frames[selection])
    return true
  }
  private func commit(_ i: Int, link: Bool) {
    guard pasteTask == nil, items.indices.contains(i) else { return }
    if covers {
      coverIndex = i
      reload(topics[i].2, delay: false)
      return
    }
    let item = items[i]
    let text = query
    let provider = client
    if link && item.local {
      footer.stringValue = "Links are available for online GIFs."
      return
    }
    let link = link || (preferOnlineLink && !item.local)
    footer.stringValue = link ? "Preparing link…" : "Preparing GIF…"
    pasteTask = Task { [weak self] in
      let entry = try? await KLIPY.entry(item, link: link)
      guard !Task.isCancelled, let self else { return }
      self.pasteTask = nil
      guard let entry else {
        self.footer.stringValue = "GIF unavailable. Try another."
        return
      }
      self.hint()
      self.recent.removeAll { self.same($0, item) }
      self.recent.insert(item, at: 0)
      self.recent = Array(self.recent.prefix(30))
      self.onChoose?(entry)
      if let provider {
        Task.detached {
          _ = try? await KLIPY.bytes(provider.request(query: text, share: item.id), limit: 100_000)
        }
      }
    }
  }
}
