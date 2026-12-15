import AppKit
import ImageIO
import Security

enum GIFAccess {
  static let flag = "clip.klipy.enabled"
  private static let match: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "local.cutiegpt.Clip.klipy",
    kSecAttrAccount as String: "API key",
  ]
  static var enabled: Bool { UserDefaults.standard.bool(forKey: flag) }
  static func key() -> String? {
    #if CLIP_TEST
      return nil
    #else
      guard enabled else { return nil }
      var query = match
      query[kSecReturnData as String] = true
      var value: CFTypeRef?
      guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess,
        let data = value as? Data
      else { return nil }
      return String(data: data, encoding: .utf8)
    #endif
  }
  static func save(_ key: String?) -> Bool {
    let status: OSStatus
    if let key {
      let data = [kSecValueData as String: Data(key.utf8)]
      let update = SecItemUpdate(match as CFDictionary, data as CFDictionary)
      status =
        update == errSecItemNotFound
        ? SecItemAdd(match.merging(data) { _, v in v } as CFDictionary, nil) : update
    } else {
      UserDefaults.standard.set(false, forKey: flag)
      status = SecItemDelete(match as CFDictionary)
    }
    guard status == errSecSuccess || (key == nil && status == errSecItemNotFound) else {
      return false
    }
    UserDefaults.standard.set(key != nil, forKey: flag)
    return true
  }
}

struct GIFItem {
  let id: String
  let title: String
  let preview: URL
  let full: URL
  let ratio: CGFloat
  var local: Bool { full.isFileURL }
  static func samples(_ query: String) -> [GIFItem] {
    #if CLIP_TEST
      let folder = URL(fileURLWithPath: ".build/GIFSamples", isDirectory: true)
    #else
      guard let folder = Bundle.main.resourceURL?.appendingPathComponent("GIFSamples") else {
        return []
      }
    #endif
    let index =
      (try? String(contentsOf: folder.appendingPathComponent("index.tsv"), encoding: .utf8)) ?? ""
    return index.split(separator: "\n").compactMap { line in
      let f = line.components(separatedBy: "\t")
      guard f.count == 4, let height = Double(f[3]),
        query.lowercased().split(separator: " ").allSatisfy({ line.lowercased().contains($0) })
      else { return nil }
      let url = folder.appendingPathComponent(f[0] + ".gif")
      return GIFItem(id: f[0], title: f[1], preview: url, full: url, ratio: height / 140)
    }
  }
}

struct GIFPage {
  let items: [GIFItem]
  let next: String?
  static func parse(_ data: Data) throws -> GIFPage {
    guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let results = root["results"] as? [[String: Any]]
    else { throw GIFError.response }
    let items = results.compactMap { row -> GIFItem? in
      guard let formats = row["media_formats"] as? [String: [String: Any]],
        let tiny = formats["tinygif"] ?? formats["nanogif"],
        let preview = KLIPY.media(tiny["url"]), let full = KLIPY.media(formats["gif"]?["url"]),
        let id = (row["id"] as? String) ?? (row["id"] as? NSNumber)?.stringValue, !id.isEmpty
      else { return nil }
      let dims = tiny["dims"] as? [Int] ?? []
      let ratio: CGFloat = dims.count == 2 && dims[0] > 0 ? CGFloat(dims[1]) / CGFloat(dims[0]) : 1
      let title = (row["content_description"] as? String) ?? (row["title"] as? String) ?? ""
      return GIFItem(
        id: id, title: title.isEmpty ? "GIF" : title, preview: preview, full: full,
        ratio: max(0.6, min(1.45, ratio)))
    }
    if !results.isEmpty && items.isEmpty { throw GIFError.response }
    let token = (root["next"] as? String) ?? (root["next"] as? NSNumber)?.stringValue ?? ""
    return GIFPage(items: items, next: token.isEmpty || token == "0" ? nil : token)
  }
}

enum GIFError: Error {
  case key, limit, response, size
}

// Never forward credentials through redirects or persist queries, cookies or media.
private final class GIFTransfer: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

struct KLIPY {
  let key: String
  static func media(_ raw: Any?) -> URL? {
    guard let s = raw as? String, let url = URL(string: s), url.scheme == "https",
      let host = url.host?.lowercased(),
      host.hasSuffix(".klipy.com"), url.user == nil, url.password == nil, url.port == nil
    else { return nil }
    return url
  }
  static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    #if CLIP_TEST
    config.protocolClasses = [GIFTestTransport.self]
    #endif
    config.urlCache = nil
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    config.timeoutIntervalForRequest = 12
    config.timeoutIntervalForResource = 30
    config.httpMaximumConnectionsPerHost = 5
    return URLSession(configuration: config)
  }()
  func request(query: String, position: String? = nil, share: String? = nil) -> URL {
    let endpoint = share != nil ? "registershare" : query.isEmpty ? "featured" : "search"
    var parts = URLComponents(string: "https://api.klipy.com/v2/" + endpoint)!
    var fields = [URLQueryItem(name: "key", value: key)]
    if !query.isEmpty { fields.append(.init(name: "q", value: query)) }
    if let share {
      fields.append(.init(name: "id", value: share))
    } else {
      fields += [
        .init(name: "limit", value: "24"), .init(name: "contentfilter", value: "medium"),
        .init(name: "media_filter", value: "gif,tinygif,nanogif"),
      ]
      if let position { fields.append(.init(name: "pos", value: position)) }
    }
    parts.queryItems = fields
    parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(
      of: "+", with: "%2B")
    return parts.url!
  }
  func page(_ query: String, _ position: String?) async throws -> GIFPage {
    try await GIFPage.parse(Self.bytes(request(query: query, position: position), limit: 2_000_000))
  }
  static func bytes(_ url: URL, limit: Int) async throws -> Data {
    try Task.checkCancellation()
    if url.isFileURL { return try Data(contentsOf: url) }
    let (stream, response) = try await session.bytes(
      for: URLRequest(url: url), delegate: GIFTransfer())
    defer { stream.task.cancel() }
    switch (response as? HTTPURLResponse)?.statusCode {
    case 200: break
    case 401, 403: throw GIFError.key
    case 429: throw GIFError.limit
    default: throw GIFError.response
    }
    guard response.expectedContentLength <= limit else { throw GIFError.size }
    var data = Data()
    if response.expectedContentLength > 0 {
      data.reserveCapacity(Int(response.expectedContentLength))
    }
    for try await byte in stream {
      if data.count % 16384 == 0 { try Task.checkCancellation() }
      guard data.count < limit else { throw GIFError.size }
      data.append(byte)
    }
    return data
  }
  static func gif(_ url: URL, preview: Bool) async throws -> Data {
    let data = try await bytes(url, limit: preview ? 3_000_000 : 24_000_000)
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
      CGImageSourceGetType(src) as String? == "com.compuserve.gif",
      let info = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
      let w = info[kCGImagePropertyPixelWidth] as? Int,
      let h = info[kCGImagePropertyPixelHeight] as? Int,
      (1...4096).contains(w), (1...4096).contains(h)
    else { throw GIFError.response }
    if preview && w * h * min(10000, CGImageSourceGetCount(src)) > 16_000_000 {
      throw GIFError.size
    }
    return data
  }
  static func entry(_ item: GIFItem, link: Bool) async throws -> Entry? {
    if link {
      return item.local ? nil : Entry(Snapshot(text: item.full.absoluteString), transient: true)
    }
    let data = try await gif(item.full, preview: false)
    return Entry(Snapshot(image: (PasteType("com.compuserve.gif"), data)), transient: true)
  }
}
