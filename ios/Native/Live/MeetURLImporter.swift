import CoreFoundation
import Darwin
import Foundation

/// Fetch a public meet on-device, without executing the webpage or forwarding its URL to a server.
struct MeetURLImporter {
  enum Route {
    case file(URL)
    case remote(URL)
    case share(URL)
  }

  struct Download {
    let data: Data
    let engine: MeetEngine
    let sourceURL: URL
  }

  enum ImportError: LocalizedError {
    case invalidURL, invalidResponse, tooLarge, noLinks

    var errorDescription: String? {
      switch self {
      case .invalidURL: return "Verwende einen gültigen HTTPS-Link oder eine LENEX- oder JSON-Datei."
      case .invalidResponse: return "Der Server konnte die Datei oder Webseite nicht liefern."
      case .tooLarge: return "Die Datei oder Webseite ist größer als 25 MB."
      case .noLinks: return "Auf dieser Webseite wurde keine LENEX-Datei (.lxf oder .lef) gefunden."
      }
    }
  }

  static let fileExtensions = ["lxf", "lef", "json"]
  private static let lenexExtensions = ["lxf", "lef"]
  static let byteLimit = 25_000_000

  static func isShareURL(_ url: URL) -> Bool {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
      let fragment = parts.fragment, !fragment.isEmpty,
      parts.user == nil, parts.password == nil
    else { return false }
    switch parts.scheme?.lowercased() {
    case "swimresults": return parts.host?.lowercased() == "s" && parts.path.isEmpty && parts.port == nil
    case "https": return parts.host?.isEmpty == false && parts.path == "/s"
    default: return false
    }
  }

  static func route(_ url: URL) throws -> Route {
    if isShareURL(url) { return .share(url) }
    if url.isFileURL, fileExtensions.contains(url.pathExtension.lowercased()) { return .file(url) }
    if url.scheme?.lowercased() == "swimresults" {
      guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
        parts.host?.lowercased() == "import", parts.path.isEmpty, parts.port == nil,
        parts.user == nil, parts.password == nil,
        let value = parts.queryItems?.first(where: { $0.name == "url" })?.value,
        let target = URL(string: value)
      else { throw ImportError.invalidURL }
      if isShareURL(target), target.scheme?.lowercased() == "https" { return .share(target) }
      guard allowedNetworkURL(target) else { throw ImportError.invalidURL }
      return .remote(target)
    }
    guard allowedNetworkURL(url) else { throw ImportError.invalidURL }
    return .remote(url)
  }

  private enum Destination {
    case publicAddress, loopback, blocked
  }

  private static func destination(_ address: in_addr) -> Destination {
    let ip = UInt32(bigEndian: address.s_addr)
    let first = ip >> 24, second = (ip >> 16) & 255, third = (ip >> 8) & 255
    if first == 127 { return .loopback }
    if first == 0 || first == 10 || first >= 224
      || first == 172 && (16...31).contains(second)
      || first == 192 && (second == 168 || second == 0 && (third == 0 || third == 2))
      || first == 169 && second == 254 || first == 100 && (64...127).contains(second)
      || first == 198 && (second == 18 || second == 19 || second == 51 && third == 100)
      || first == 203 && second == 0 && third == 113
    { return .blocked }
    return .publicAddress
  }

  private static func destination(_ address: in6_addr) -> Destination {
    let bytes = withUnsafeBytes(of: address) { Array($0) }
    if bytes.prefix(15).allSatisfy({ $0 == 0 }) && bytes[15] == 1 { return .loopback }
    if bytes.prefix(10).allSatisfy({ $0 == 0 }) && bytes[10] == 0xff && bytes[11] == 0xff {
      let ip = bytes.suffix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
      return destination(in_addr(s_addr: ip.bigEndian))
    }
    // Fail closed on non-global unicast, plus documentation and transition ranges.
    guard bytes[0] & 0xe0 == 0x20, !(bytes[0] == 0x20 && bytes[1] == 0x02),
      !bytes.starts(with: [0x20, 0x01, 0x0d, 0xb8]), !bytes.starts(with: [0x20, 0x01, 0, 0]),
      !(bytes[0] == 0x3f && bytes[1] & 0xf0 == 0xf0)
    else { return .blocked }
    return .publicAddress
  }

  private static func networkHost(_ url: URL) -> String? {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
      var host = parts.percentEncodedHost?.removingPercentEncoding?.lowercased(), !host.isEmpty,
      !host.utf8.contains(0), parts.user == nil, parts.password == nil,
      parts.port.map({ (0...65_535).contains($0) }) ?? true
    else { return nil }
    if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
    if host.hasSuffix(".") { host.removeLast() }
    return host.isEmpty ? nil : host
  }

  private static func literalDestination(_ host: String) -> Destination? {
    var ipv4 = in_addr()
    // inet_aton also recognizes the legacy numeric IPv4 forms accepted by network stacks.
    if inet_aton(host, &ipv4) != 0 { return destination(ipv4) }
    var ipv6 = in6_addr()
    if inet_pton(AF_INET6, host, &ipv6) == 1 { return destination(ipv6) }
    return nil
  }

  private static func isLoopback(_ host: String) -> Bool {
    host == "localhost" || literalDestination(host) == .loopback
  }

  static func allowedNetworkURL(_ url: URL, allowLoopback: Bool = false) -> Bool {
    guard let host = networkHost(url) else { return false }
    let scheme = url.scheme?.lowercased()
    if isLoopback(host) { return allowLoopback && (scheme == "http" || scheme == "https") }
    guard scheme == "https" else { return false }
    if let literal = literalDestination(host) { return literal == .publicAddress }
    return host.contains(".") && !host.contains(":") && !host.contains("%")
      && ![".local", ".internal", ".localhost"].contains(where: host.hasSuffix)
  }

  private static func resolvesToAllowedDestination(_ url: URL, allowLoopback: Bool) -> Bool {
    guard allowedNetworkURL(url, allowLoopback: allowLoopback), let host = networkHost(url) else { return false }
    // Preserve an explicit DNS root label for the resolver, but never let it hide a blocked suffix above.
    let resolverHost = url.host?.hasSuffix(".") == true ? host + "." : host
    var hints = addrinfo()
    hints.ai_family = AF_UNSPEC
    hints.ai_socktype = SOCK_STREAM
    var result: UnsafeMutablePointer<addrinfo>?
    guard getaddrinfo(resolverHost, nil, &hints, &result) == 0, let result else { return false }
    defer { freeaddrinfo(result) }
    let expected: Destination = allowLoopback && isLoopback(host) ? .loopback : .publicAddress
    var entry: UnsafeMutablePointer<addrinfo>? = result
    while let info = entry?.pointee {
      guard let address = info.ai_addr else { return false }
      let resolved: Destination
      switch info.ai_family {
      case AF_INET:
        resolved = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { destination($0.pointee.sin_addr) }
      case AF_INET6:
        resolved = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { destination($0.pointee.sin6_addr) }
      default: return false
      }
      guard resolved == expected else { return false }
      entry = info.ai_next
    }
    return true
  }

  private static func allowsNavigation(from original: URL, to target: URL, allowLoopback: Bool) -> Bool {
    guard allowedNetworkURL(target, allowLoopback: allowLoopback) else { return false }
    if original.scheme?.lowercased() == "https", target.scheme?.lowercased() != "https" { return false }
    return !isLoopback(networkHost(target) ?? "") || isLoopback(networkHost(original) ?? "")
  }

  private final class RedirectPolicy: NSObject, URLSessionTaskDelegate {
    let allowLoopback: Bool

    init(allowLoopback: Bool) { self.allowLoopback = allowLoopback }

    func urlSession(
      _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
      newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
      guard let original = task.originalRequest?.url, let previous = response.url, let target = request.url,
        MeetURLImporter.allowsNavigation(from: original, to: target, allowLoopback: allowLoopback),
        MeetURLImporter.allowsNavigation(from: previous, to: target, allowLoopback: allowLoopback),
        MeetURLImporter.resolvesToAllowedDestination(target, allowLoopback: allowLoopback)
      else { return completionHandler(nil) }
      completionHandler(request)
    }
  }

  func download(from url: URL, allowLoopback: Bool = false) async throws -> Download {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 15
    configuration.timeoutIntervalForResource = 15
    configuration.httpShouldSetCookies = false
    configuration.urlCredentialStorage = nil
    let session = URLSession(configuration: configuration, delegate: RedirectPolicy(allowLoopback: allowLoopback), delegateQueue: nil)
    defer { session.invalidateAndCancel() }

    guard var source = URLComponents(url: url, resolvingAgainstBaseURL: true) else { throw ImportError.invalidURL }
    source.fragment = nil
    guard let sourceURL = source.url else { throw ImportError.invalidURL }
    let (data, finalURL, response) = try await Self.fetch(sourceURL, using: session, allowLoopback: allowLoopback)
    if Self.fileExtensions.contains(url.pathExtension.lowercased())
      || Self.fileExtensions.contains(finalURL.pathExtension.lowercased())
    {
      return Download(data: data, engine: try MeetEngine(data: data), sourceURL: sourceURL)
    }
    // Extensionless links can also serve a meet, including as text/plain.
    if response.mimeType != "text/html", response.mimeType != "application/xhtml+xml",
      let engine = try? MeetEngine(data: data)
    {
      return Download(data: data, engine: engine, sourceURL: sourceURL)
    }
    let html = Self.decodeHTML(data, encodingName: response.textEncodingName)
    let candidates = Self.discoverLinks(in: html, pageURL: finalURL, allowLoopback: allowLoopback)
    var failure: Error = ImportError.noLinks
    // Discovery filters URL syntax; fetch resolves each candidate just before making a request.
    for candidate in candidates.prefix(3) {
      try Task.checkCancellation()
      do {
        let (file, _, _) = try await Self.fetch(candidate, using: session, allowLoopback: allowLoopback)
        return Download(data: file, engine: try MeetEngine(data: file), sourceURL: sourceURL)
      } catch {
        try Task.checkCancellation()
        failure = error
      }
    }
    throw failure
  }

  private static func fetch(_ url: URL, using session: URLSession, allowLoopback: Bool) async throws
    -> (Data, URL, HTTPURLResponse)
  {
    guard resolvesToAllowedDestination(url, allowLoopback: allowLoopback) else { throw ImportError.invalidURL }
    try Task.checkCancellation()
    let (bytes, response) = try await session.bytes(for: URLRequest(url: url, timeoutInterval: 15))
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
      let finalURL = http.url, allowsNavigation(from: url, to: finalURL, allowLoopback: allowLoopback)
    else { throw ImportError.invalidResponse }
    guard http.expectedContentLength <= byteLimit else { throw ImportError.tooLarge }
    var data = Data()
    if http.expectedContentLength > 0 { data.reserveCapacity(Int(http.expectedContentLength)) }
    for try await byte in bytes {
      guard data.count < byteLimit else { throw ImportError.tooLarge }
      data.append(byte)
    }
    return (data, finalURL, http)
  }

  private static func decodeHTML(_ data: Data, encodingName: String?) -> String {
    if let encodingName {
      let cfEncoding = CFStringConvertIANACharSetNameToEncoding(encodingName as CFString)
      if cfEncoding != kCFStringEncodingInvalidId,
        let text = String(data: data, encoding: .init(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEncoding)))
      { return text }
    }
    return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? ""
  }

  private static let tags = try! NSRegularExpression(
    pattern: #"<!--.*?-->|<script\b[^>]*>(.*?)</script\s*>|<([a-z][\w:-]*)\b((?:[^>"']++|"[^"]*"|'[^']*')*+)>"#,
    options: [.caseInsensitive, .dotMatchesLineSeparators])
  private static let attributes = try! NSRegularExpression(
    pattern: #"(?:^|\s)([^\s=]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#,
    options: .caseInsensitive)
  private static let scriptLinks = try! NSRegularExpression(
    pattern: #"["']([^\s"'<>]+\.(?:lxf|lef)(?:[?#][^\s"'<>]*)?)["']"#, options: .caseInsensitive)
  private static let entities = try! NSRegularExpression(pattern: #"&(?:amp|quot|apos|lt|gt|#\d+|#[xX][0-9a-fA-F]+);"#)

  static func discoverLinks(in html: String, pageURL: URL, allowLoopback: Bool = false) -> [URL] {
    let source = html as NSString
    var seen = Set<URL>()
    var links: [(url: URL, rank: Int)] = []
    func add(_ value: String) {
      let literal = decodeEntities(value).replacingOccurrences(of: "\\/", with: "/")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard let resolved = URL(string: literal, relativeTo: pageURL)?.absoluteURL,
        allowsNavigation(from: pageURL, to: resolved, allowLoopback: allowLoopback),
        lenexExtensions.contains(resolved.pathExtension.lowercased()),
        var parts = URLComponents(url: resolved, resolvingAgainstBaseURL: true)
      else { return }
      parts.fragment = nil
      guard let url = parts.url, seen.insert(url).inserted else { return }
      let name = url.lastPathComponent.lowercased()
      let results = ["result", "ergebnis", "protokoll"].contains { name.contains($0) }
      let entries = ["entry", "entries", "meldung", "melde", "startlist", "startliste"].contains { name.contains($0) }
      let rank = (results ? 2 : entries ? -2 : 0) + (url.pathExtension.lowercased() == "lxf" ? 1 : 0)
      links.append((url, rank))
    }

    tags.enumerateMatches(in: html, range: NSRange(location: 0, length: source.length)) { match, _, _ in
      guard let match else { return }
      if match.range(at: 1).location != NSNotFound {
        let script = source.substring(with: match.range(at: 1))
        let text = script as NSString
        scriptLinks.enumerateMatches(in: script, range: NSRange(location: 0, length: text.length)) { link, _, _ in
          if let link { add(text.substring(with: link.range(at: 1))) }
        }
      }
      guard match.range(at: 2).location != NSNotFound else { return }
      let tag = source.substring(with: match.range(at: 2)).lowercased()
      let body = source.substring(with: match.range(at: 3))
      let text = body as NSString
      attributes.enumerateMatches(in: body, range: NSRange(location: 0, length: text.length)) { attr, _, _ in
        guard let attr else { return }
        let name = text.substring(with: attr.range(at: 1)).lowercased()
        guard name.hasPrefix("data-") || (tag == "a" && name == "href"),
          let group = (2...4).first(where: { attr.range(at: $0).location != NSNotFound })
        else { return }
        add(text.substring(with: attr.range(at: group)))
      }
    }
    return links.enumerated().sorted {
      $0.element.rank == $1.element.rank ? $0.offset < $1.offset : $0.element.rank > $1.element.rank
    }.map { $0.element.url }
  }

  private static func decodeEntities(_ string: String) -> String {
    let decoded = NSMutableString(string: string)
    for match in entities.matches(in: string, range: NSRange(location: 0, length: decoded.length)).reversed() {
      let entity = decoded.substring(with: match.range)
      let number = entity.dropFirst(2).dropLast()
      let hex = number.first?.lowercased() == "x"
      let scalar = UInt32(hex ? number.dropFirst() : number, radix: hex ? 16 : 10).flatMap(UnicodeScalar.init)
      let named = ["&amp;": "&", "&quot;": "\"", "&apos;": "'", "&lt;": "<", "&gt;": ">"]
      if let replacement = named[entity] ?? scalar.map(String.init) {
        decoded.replaceCharacters(in: match.range, with: replacement)
      }
    }
    return decoded as String
  }
}
