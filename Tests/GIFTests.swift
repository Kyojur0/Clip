import AppKit
import ImageIO

extension ClipChecks {
  static func gifTests() {
    gifHandoffTests()
    let client = KLIPY(key: "test")
    check(client.request(query: "").path == "/v2/featured", "KLIPY trending route")
    let req = client.request(query: "cat + dog & 💕", position: "A+B")
    check(
      req.path == "/v2/search" && req.absoluteString.contains("%2B")
        && req.absoluteString.contains("%26"), "encoded GIF query and cursor")
    check(client.request(query: "cat", share: "91").path == "/v2/registershare", "share route")
    check(
      KLIPY.media("http://static.klipy.com/image.gif") == nil
        && KLIPY.media("https://klipy.com.example.org/image.gif") == nil,
      "only provider HTTPS media")
    let fixture = """
      {"results":[{"id":"abc","title":"Cats","media_formats":{"tinygif":{"url":"https://static.klipy.com/s.gif","dims":[100,80]},"gif":{"url":"https://static.klipy.com/a.gif?x=1&z=2"}}}],"next":24}
      """
    let page = try! GIFPage.parse(Data(fixture.utf8))
    check(
      page.items.count == 1 && page.next == "24" && page.items.first?.ratio == 0.8,
      "parse KLIPY results")
    check(page.items[0].full.absoluteString.hasSuffix("?x=1&z=2"), "preserve delivery URL")
    check((try? GIFPage.parse(Data("{}".utf8))) == nil, "detect invalid response")
    let empty = try! GIFPage.parse(Data(#"{"results":[],"next":"0"}"#.utf8))
    check(empty.next == nil && empty.items.isEmpty, "end of pagination")
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let history = History(board: board)
    history.insert(Entry(Snapshot(text: "sentinel"))!)
    let panel = Popup(history: history)
    let view = panel.contentView as! ClipboardView
    panel.onPick = { entry, plain, _ in
      check(entry.transient && history.select(entry, plain: plain), "temporary GIF selection")
    }
    let initialCount = board.changeCount
    panel.show(for: nil)
    let original = panel.frame
    view.tabs.choose(.gifs, animate: false)
    view.layoutSubtreeIfNeeded()
    wait(0.4)
    render(view, as: "Discover")
    check(view.gifs.items.count==8,"animated category covers")
    func section(_ name:String) {
      descendants(NSButton.self,in:view.gifs).first{$0.title==name}!.performClick(nil)
    }
    panel.sendEvent(event(36,""))
    wait(0.35)
    render(view, as: "GIFs")
    panel.sendEvent(event(49," "))
    section("Favourites")
    check(view.gifs.items.count==1,"star a GIF")
    section("Discover")
    panel.sendEvent(event(36,""))
    wait(0.35)
    check(view.gifs.items.count == 15 && panel.frame == original, "GIF samples and stable popup")
    let photos = descendants(NSImageView.self, in: view.gifs)
    check(
      !photos.isEmpty && photos.count < 15 && photos.allSatisfy { $0.image != nil },
      "visible GIF previews only")
    let scroll = descendants(NSScrollView.self, in: view.gifs)[0]
    check(
      scroll.documentView!.frame.height > scroll.frame.height && !scroll.hasHorizontalScroller,
      "vertical GIF list")
    panel.sendEvent(event(121, ""))
    wait(0.1)
    check(scroll.documentVisibleRect.minY > 0, "GIF Page Down")
    panel.sendEvent(event(0, "cat crying"))
    check(view.gifs.items.count == 2, "search offline GIFs")
    wait(0.1)
    render(view,as:"GIFSearch")
    panel.sendEvent(event(36, "", .shift))
    check(panel.isVisible && board.changeCount == initialCount, "no link for samples")
    panel.sendEvent(event(36, ""))
    wait(0.35)
    let bytes = board.data(forType: PasteType("com.compuserve.gif"))
    check(bytes != nil && !panel.isVisible, "GIF paste closes panel")
    let src = CGImageSourceCreateWithData(bytes! as CFData, nil)!
    check(CGImageSourceGetCount(src) == 12, "paste retains all GIF frames")
    history.capture()
    check(
      history.entries.count == 1 && history.entries.first?.data.text == "sentinel",
      "no GIF added to history")
    let before = board.changeCount
    panel.show(for: nil)
    view.tabs.choose(.gifs, animate: false)
    section("Recent")
    check(view.gifs.items.first?.title.lowercased().contains("cat")==true,"recent GIFs across opens")
    section("Discover")
    panel.sendEvent(event(125,""))
    panel.sendEvent(event(124,""))
    panel.sendEvent(event(36,""))
    check(view.gifs.items.count == 4, "GIF categories")
    panel.sendEvent(event(36, ""))
    panel.dismiss()
    wait(0.2)
    check(
      board.changeCount == before && view.gifs.items.isEmpty,
      "dismiss cancels paste and clears GIFs")
    panel.show(for: nil)
    view.tabs.choose(.gifs, animate: false)
    panel.sendEvent(event(0, "no-such-sample"))
    panel.sendEvent(event(36, ""))
    check(panel.isVisible && view.gifs.items.isEmpty, "no match never pastes a clipboard item")
    panel.dismiss()
    view.gifs.readKey = { "test" }
    panel.show(for: nil)
    view.tabs.choose(.gifs, animate: false)
    panel.sendEvent(event(36,""))
    wait(0.45)
    check(view.gifs.items.map(\.id) == ["first", "second"], "KLIPY paging and deduplication")
    view.gifs.search("c")
    wait(0.15)
    check(view.gifs.items.first?.id=="c","first letter searches immediately")
    for word in ["ca","cat","cats","cats!"] {view.gifs.search(word);wait(0.11)}
    check(view.gifs.items.first?.id != "c","results advance while typing")
    view.gifs.search("stale")
    view.gifs.search("cats")
    wait(0.65)
    check(view.gifs.items.map(\.id) == ["cats"], "latest GIF query wins")
    panel.sendEvent(event(36, "", .shift))
    wait(0.3)
    check(
      board.string(forType: .string) == "https://static.klipy.com/cats.gif?test=1",
      "Shift Return pastes original URL")
    panel.show(for: nil)
    view.tabs.choose(.gifs, animate: false)
    panel.sendEvent(event(36,""))
    wait(0.45)
    panel.sendEvent(event(36, ""))
    wait(0.4)
    check(
      !panel.isVisible && board.data(forType: PasteType("com.compuserve.gif")) != nil,
      "network fixture pasted as GIF")
    panel.show(for: nil)
    view.tabs.choose(.gifs, animate: false)
    panel.dismiss()
    check(GIFHandoff.prefersLink("com.openai.codex") && !GIFHandoff.prefersLink("com.hnc.Discord"), "route links for Codex only")
    panel.show(for:nil)
    view.gifs.preferOnlineLink = true
    view.tabs.choose(.gifs,animate:false)
    panel.sendEvent(event(36,""))
    wait(0.45)
    panel.sendEvent(event(36,""))
    wait(0.3)
    check(board.string(forType:.string)=="https://static.klipy.com/first.gif?test=1" &&
          board.data(forType:.png)==nil && board.data(forType:GIFHandoff.gif)==nil &&
          board.string(forType:.fileURL)==nil,"Codex Return supplies the original URL only")
    check(!view.gifs.preferOnlineLink,"reset GIF mode on dismissal")
    panel.show(for:nil)
    view.tabs.choose(.gifs,animate:false)
    view.gifs.search("limit")
    wait(0.55)
    check(
      descendants(NSButton.self, in: view.gifs).contains { $0.title == "Retry" && !$0.isHidden },
      "rate limit retry")
    view.gifs.search("cancel")
    view.tabs.choose(.clipboard, animate: false)
    wait(0.5)
    check(view.gifs.items.isEmpty && history.entries.count == 1, "no stale responses on other tabs")
    panel.dismiss()
  }
}

// Intercept every request in the test build, including thumbnail and share requests.
final class GIFTestTransport: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}
  override func startLoading() {
    let url = request.url!
    let args = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    let term = args.first { $0.name == "q" }?.value
    let more = args.contains { $0.name == "pos" }
    let data: Data
    if url.host == "static.klipy.com" {
      data = try! Data(contentsOf: GIFItem.samples("")[0].full)
    } else if url.path == "/v2/registershare" {
      data = Data("{}".utf8)
    } else {
      let ids = term.map { [$0] } ?? (more ? ["first", "second"] : ["first"])
      let results: [[String: Any]] = ids.map { id in
        [
          "id": id,
          "media_formats": [
            "tinygif": ["url": "https://static.klipy.com/preview.gif"],
            "gif": ["url": "https://static.klipy.com/" + id + ".gif?test=1"],
          ],
        ]
      }
      data = try! JSONSerialization.data(withJSONObject: [
        "results": results, "next": more || term != nil ? "0" : "24",
      ])
    }
    let response = HTTPURLResponse(
      url: url, statusCode: term == "limit" ? 429 : 200, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: data)
    client?.urlProtocolDidFinishLoading(self)
  }
}

extension ClipChecks {
    static func gifHandoffTests() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let gif = try! Data(contentsOf: GIFItem.samples("")[0].full)
        let png = NSBitmapImageRep(data: gif)!.representation(using: .png, properties: [:])!
        let both = NSPasteboardItem()
        both.setData(png, forType: .png)
        both.setData(gif, forType: GIFHandoff.gif)
        board.writeObjects([both])
        check(Snapshot.read(board)?.image?.data == gif, "animated GIF beats PNG preview")
        let history = History(board: board)
        let entry = Entry(Snapshot(image: (GIFHandoff.gif, gif)), transient: true)!
        let discord = "com.hnc.Discord"
        check(history.select(entry, plain: false, destinationID: discord), "Discord GIF handoff")
        let fileString = board.string(forType: .fileURL)!
        let file = URL(string: fileString)!
        check(file.isFileURL && file.pathExtension == "gif", "Discord receives a named GIF file")
        let bytes = try! Data(contentsOf: file)
        check(bytes == gif && CGImageSourceGetCount(CGImageSourceCreateWithData(bytes as CFData, nil)!) == 12,
              "Discord attachment preserves exact GIF and animation")
        check(board.data(forType: .png) == nil && board.data(forType: .tiff) == nil &&
              board.data(forType: GIFHandoff.gif) == nil, "no competing clipboard image representations")
        history.capture()
        check(history.entries.isEmpty && Snapshot.read(board) == nil, "temporary paths stay out of clipboard history")
        check(history.select(entry, plain: false, destinationID: "com.apple.TextEdit") &&
              board.data(forType: GIFHandoff.gif) == gif, "other destinations retain standard GIF paste")
        let link = Entry(Snapshot(text: "https://example.org/reaction.gif"), transient: true)!
        check(history.select(link, plain: true, destinationID: discord) &&
              board.string(forType: .string) == link.data.text, "Discord link paste stays text")
        let still = Entry(Snapshot(image: (.png,png)))!
        check(history.select(still, plain: false, destinationID: discord) &&
              board.data(forType: .png) == png, "Discord still images remain PNG")
        check(FileManager.default.fileExists(atPath: file.path), "later copies do not interrupt upload")
        check(history.select(entry,plain:false,destinationID:"com.openai.codex") &&
              board.string(forType:.fileURL)?.hasSuffix(".gif")==true, "Codex offline GIF file fallback")
        history.gifHandoff.cleanUp()
        check(!FileManager.default.fileExists(atPath: file.path), "temporary GIFs removed on cleanup")
    }
}
