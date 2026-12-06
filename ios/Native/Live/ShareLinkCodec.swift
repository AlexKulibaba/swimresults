import Compression
import Foundation

// Wire keys and units are defined by src/share/payload.ts and src/share/ics.ts.
struct SharePayloadV1: Codable, Equatable {
  var v = 1
  var m: String
  var s: String
  var k: String
  var c: String? = nil
  var y: Int? = nil
  var u: String? = nil
  var wa: Int? = nil
  var g: String? = nil
  var e: [ShareSwimV1]
}

struct ShareSwimV1: Codable, Equatable {
  var d: String
  var t: String? = nil
  var n: String
  var wk: Int? = nil
  var r: String? = nil
  var h: Int? = nil
  var l: Int? = nil
  var et: Int? = nil // milliseconds
  var st: Int? = nil // milliseconds
  var q: String? = nil
  var p: Int? = nil
}

enum ShareLinkCodec {
  private static let jsonLimit = 65_536
  private static let deflateLimit = jsonLimit + 1024
  private static let maxSafeInteger = 9_007_199_254_740_991

  enum Failure: LocalizedError {
    case invalid, tooLarge

    var errorDescription: String? {
      switch self {
      case .invalid: return "Der Link zu den geteilten Starts ist unvollständig oder ungültig."
      case .tooLarge: return "Die geteilten Starts sind zu umfangreich für einen Link."
      }
    }
  }

  static func encode(_ payload: SharePayloadV1, baseURL: URL?) throws -> URL {
    let fragment = try encodeFragment(payload)
    let base = baseURL.flatMap { httpsURL($0.absoluteString) }
    var parts = base.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: true) }
      ?? URLComponents(string: "swimresults://s")!
    parts.path = base == nil ? "" : "/s"
    parts.query = nil
    parts.fragment = fragment
    guard let url = parts.url else { throw Failure.invalid }
    return url
  }

  static func encodeFragment(_ payload: SharePayloadV1, compressed: Bool = true) throws -> String {
    guard valid(payload) else { throw Failure.invalid }
    let encoder = JSONEncoder()
    encoder.outputFormatting = .withoutEscapingSlashes
    let json = try encoder.encode(payload)
    guard json.count <= jsonLimit else { throw Failure.tooLarge }
    if compressed, let bytes = try? (json as NSData).compressed(using: .zlib), bytes.count <= deflateLimit {
      return "z1." + base64URL(bytes as Data)
    }
    return "u1." + base64URL(json)
  }

  static func decode(url: URL) throws -> SharePayloadV1 {
    if url.scheme == nil { return try decode(fragment: url.absoluteString) }
    guard MeetURLImporter.isShareURL(url),
      let fragment = URLComponents(url: url, resolvingAgainstBaseURL: true)?.percentEncodedFragment
    else { throw Failure.invalid }
    return try decode(fragment: fragment)
  }

  static func decode(fragment: String) throws -> SharePayloadV1 {
    let input = fragment.first == "#" ? fragment.dropFirst() : fragment[...]
    let prefix = input.prefix(3)
    guard prefix == "z1." || prefix == "u1." else { throw Failure.invalid }
    let limit = prefix == "z1." ? deflateLimit : jsonLimit
    let encoded = input.dropFirst(3)
    guard encoded.utf8.count <= (limit * 4 + 2) / 3 else { throw Failure.tooLarge }
    guard matches(String(encoded), #"\A[A-Za-z0-9_-]+\z"#) else { throw Failure.invalid }
    let base64 = encoded.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    let padded = base64 + String(repeating: "=", count: (4 - base64.utf8.count % 4) % 4)
    guard let data = Data(base64Encoded: padded), data.count <= limit, base64URL(data) == encoded
    else { throw Failure.invalid }
    let json = prefix == "z1." ? try inflate(data) : data
    guard let text = String(data: json, encoding: .utf8) else { throw Failure.invalid }
    let utf8 = Data((text.first == "\u{FEFF}" ? text.dropFirst() : text[...]).utf8)
    // JSONDecoder treats explicit null as absent for optional fields, unlike the web schema.
    guard let record = (try? JSONSerialization.jsonObject(with: utf8)) as? [String: Any],
      let events = record["e"] as? [[String: Any]],
      !["c", "y", "u", "wa", "g"].contains(where: { record[$0] is NSNull }),
      !events.contains(where: { swim in
        ["t", "wk", "r", "h", "l", "et", "st", "q", "p"].contains { swim[$0] is NSNull }
      }),
      let payload = try? JSONDecoder().decode(SharePayloadV1.self, from: utf8), valid(payload)
    else { throw Failure.invalid }
    return payload
  }

  static func buildPayload(meetName: String, swimmer: Projection, swimmerKey: String,
                           swims: [Projection], sourceURL: URL?, worldAquaticsID: Int?,
                           generatedDate: Date) -> SharePayloadV1 {
    let name = [swimmer["firstName"], swimmer["lastName"]].compactMap { $0 as? String }
      .filter(isName).joined(separator: " ")
    let club = (swimmer["clubs"] as? [String])?.first(where: isName)
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.dateFormat = "yyyy-MM-dd"
    let roundLabels = ["PRE": "Vorlauf", "FIN": "Finale", "SEM": "Halbfinale", "TIM": "Zeitlauf"]
    let events = swims.compactMap { swim -> ShareSwimV1? in
      guard let day = swim["date"] as? String, validDate(day),
        let event = swim["eventName"] as? String, isName(event)
      else { return nil }
      let time = (swim["time"] as? String).flatMap { validTime($0) ? $0 : nil }
      let round = swim["round"] as? String
      // Do not query the engine for results here: starts(...) already applies the meet clock.
      let place = (swim["places"] as? [Projection])?.first?["place"] as? Int
      return ShareSwimV1(d: day, t: time, n: event, wk: shareInt(swim["eventNumber"] as? Int),
                         r: round.map { roundLabels[$0] ?? $0 }, h: shareInt(swim["heat"] as? Int),
                         l: shareInt(swim["lane"] as? Int), et: milliseconds(swim["entryTime"]),
                         st: milliseconds(swim["swimTime"]), q: swim["status"] as? String, p: shareInt(place))
    }
    return SharePayloadV1(m: isName(meetName) ? meetName : "Wettkampf", s: name, k: swimmerKey,
                          c: club, y: shareInt(swimmer["jahrgang"] as? Int),
                          u: sourceURL.flatMap(shareableSourceURL),
                          wa: shareInt(worldAquaticsID), g: formatter.string(from: generatedDate), e: events)
  }

  private static func shareableSourceURL(_ url: URL) -> String? {
    guard MeetURLImporter.allowedNetworkURL(url),
      var parts = URLComponents(url: url, resolvingAgainstBaseURL: true), parts.percentEncodedQuery == nil
    else { return nil }
    parts.fragment = nil
    return parts.url?.absoluteString
  }

  private static func milliseconds(_ value: Any?) -> Int? {
    guard let ticks = shareInt(value as? Int), ticks <= maxSafeInteger / 10 else { return nil }
    return ticks * 10
  }

  private static func shareInt(_ value: Int?) -> Int? {
    value.flatMap { (0...maxSafeInteger).contains($0) ? $0 : nil }
  }

  private static func valid(_ payload: SharePayloadV1) -> Bool {
    payload.v == 1 && [payload.m, payload.s, payload.k].allSatisfy(isName)
      && [payload.y, payload.wa].allSatisfy { $0 == shareInt($0) }
      && (payload.g.map(validDate) ?? true)
      && (payload.u.map { httpsURL($0) != nil } ?? true)
      && payload.e.allSatisfy { swim in
        validDate(swim.d) && isName(swim.n) && (swim.t.map(validTime) ?? true)
          && [swim.wk, swim.h, swim.l, swim.et, swim.st, swim.p].allSatisfy { $0 == shareInt($0) }
      }
  }

  private static func httpsURL(_ text: String) -> URL? {
    guard text.lowercased().hasPrefix("https://"), let parts = URLComponents(string: text),
      parts.host?.isEmpty == false, parts.user == nil, parts.password == nil,
      parts.port.map({ (0...65_535).contains($0) }) ?? true
    else { return nil }
    return parts.url
  }

  private static func isName(_ value: String) -> Bool {
    // ECMAScript String.trim whitespace (including BOM, but not U+0085 or U+200B).
    let whitespace = CharacterSet(charactersIn: "\u{9}\u{A}\u{B}\u{C}\u{D} \u{A0}\u{1680}\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200A}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}")
    return !value.trimmingCharacters(in: whitespace).isEmpty
  }

  private static func validDate(_ value: String) -> Bool {
    guard matches(value, #"\A[0-9]{4}-[0-9]{2}-[0-9]{2}\z"#) else { return false }
    let parts = value.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return false }
    let (year, month, day) = (parts[0], parts[1], parts[2])
    guard year > 0, (1...12).contains(month), day > 0 else { return false }
    let leap = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
    return day <= [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
  }

  private static func validTime(_ value: String) -> Bool {
    matches(value, #"\A(?:[01][0-9]|2[0-3]):[0-5][0-9]\z"#)
  }

  private static func matches(_ value: String, _ pattern: String) -> Bool {
    value.range(of: pattern, options: .regularExpression) != nil
  }

  private static func base64URL(_ bytes: Data) -> String {
    bytes.base64EncodedString().replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
  }

  private static func inflate(_ bytes: Data) throws -> Data {
    // COMPRESSION_ZLIB is raw RFC 1951. Stream into a bounded buffer so a small
    // fragment cannot allocate arbitrarily large output before we enforce the limit.
    guard !bytes.isEmpty else { throw Failure.invalid }
    return try bytes.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
      var output = Data(count: jsonLimit + 1)
      let written = try output.withUnsafeMutableBytes { (destination: UnsafeMutableRawBufferPointer) in
        let input = source.bindMemory(to: UInt8.self).baseAddress!
        let result = destination.bindMemory(to: UInt8.self).baseAddress!
        var stream = compression_stream(dst_ptr: result, dst_size: 0, src_ptr: input, src_size: 0, state: nil)
        guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK
        else { throw Failure.invalid }
        defer { compression_stream_destroy(&stream) }
        stream.src_ptr = input
        stream.src_size = bytes.count
        stream.dst_ptr = result
        stream.dst_size = destination.count
        let status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
        let count = destination.count - stream.dst_size
        guard count <= jsonLimit else { throw Failure.tooLarge }
        guard status == COMPRESSION_STATUS_END else { throw Failure.invalid }
        return count
      }
      output.removeSubrange(written..<output.count)
      return output
    }
  }
}
