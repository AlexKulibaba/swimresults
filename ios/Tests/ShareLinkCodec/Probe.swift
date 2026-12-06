import Foundation

@main struct Probe {
  static func main() throws {
    let fixture = CommandLine.arguments[1]
    let sample = SharePayloadV1(m: "Frühjahr 🏊", s: "Zoë Müller", k: "42",
                                e: [ShareSwimV1(d: "2026-11-12", t: "08:05", n: "200m Schmetterling m", wk: 1)])
    let fromWeb = try ShareLinkCodec.decode(fragment: "#" + fixture)
    precondition(fromWeb == sample)
    for input in [fixture, "#" + fixture, "swimresults://s#" + fixture, "https://meet.example/s#" + fixture] {
      let decoded = try ShareLinkCodec.decode(url: URL(string: input)!)
      precondition(decoded == sample)
    }

    var full = sample
    full.c = "SC Süd"
    full.y = 2008
    full.u = "https://meet.example/starts.lxf"
    full.wa = 5052
    full.g = "2026-11-12"
    full.e[0] = ShareSwimV1(d: "2026-11-12", t: "08:05", n: "200m Schmetterling m", wk: 1,
                            r: "Vorlauf", h: 2, l: 0, et: 66000, st: 66530, q: "DQ", p: 8)
    for compressed in [true, false] {
      let fragment = try ShareLinkCodec.encodeFragment(full, compressed: compressed)
      precondition(fragment.hasPrefix(compressed ? "z1." : "u1."))
      let decoded = try ShareLinkCodec.decode(fragment: fragment)
      precondition(decoded == full)
      if compressed {
        try fragment.write(toFile: CommandLine.arguments[2], atomically: true, encoding: .utf8)
      }
    }
    let universal = try ShareLinkCodec.encode(full, baseURL: URL(string: "https://share.example:8443/path?q=hidden#previous"))
    precondition(universal.absoluteString.hasPrefix("https://share.example:8443/s#z1."))
    let fallback = try ShareLinkCodec.encode(full, baseURL: URL(string: "http://share.example"))
    precondition(fallback.absoluteString.hasPrefix("swimresults://s#z1."))
    let decodedURL = try ShareLinkCodec.decode(url: universal)
    precondition(decodedURL == full)
    rejects { try ShareLinkCodec.decode(url: URL(string: "https://meet.example/not-share#" + fixture)!) }

    for malformed in ["", "#", "u2.e30", "u1.e30=", "u1.e31", "u1.A", "u1._w", "z1.e30", String(fixture.dropLast(4))] {
      rejects { try ShareLinkCodec.decode(fragment: malformed) }
    }
    let invalidPatches: [[String: Any]] = [
      ["v": 2], ["s": 7], ["m": " \n\u{FEFF}"], ["g": "2026-02-29"], ["u": NSNull()],
      ["u": "http://meet.example"], ["u": "https://name:password@meet.example"],
      ["wa": 9_007_199_254_740_992], ["wa": true], ["y": 1.5], ["e": [NSNull()]],
      ["e": [["d": "2026-11-31", "n": "100m Freistil"]]],
      ["e": [["d": "2026-11-30", "n": "100m Freistil", "t": "24:00"]]],
      ["e": [["d": "2026-11-30", "n": "100m Freistil", "l": NSNull()]]],
      ["e": [["d": "2026-11-30", "n": "100m Freistil", "et": -1]]],
    ]
    for patch in invalidPatches {
      let fields = ["v": 1, "m": "Meet", "s": "Swimmer", "k": "Key", "e": []] as [String: Any]
      let json = try JSONSerialization.data(withJSONObject: fields.merging(patch) { _, patched in patched })
      rejects { try ShareLinkCodec.decode(fragment: fragment(json, compressed: false)) }
    }
    var invalid = sample
    invalid.u = "http://meet.example"
    rejects { try ShareLinkCodec.encode(invalid, baseURL: nil) }

    var atLimit = sample
    let encoder = JSONEncoder()
    atLimit.m += String(repeating: "x", count: 65_536 - (try encoder.encode(sample)).count)
    var oversized = atLimit
    oversized.m += "ü"
    for compressed in [true, false] {
      let encoded = try ShareLinkCodec.encodeFragment(atLimit, compressed: compressed)
      let decoded = try ShareLinkCodec.decode(fragment: encoded)
      precondition(decoded == atLimit)
      let largeFragment = try fragment(encoder.encode(oversized), compressed: compressed)
      rejects { try ShareLinkCodec.decode(fragment: largeFragment) }
      rejects { try ShareLinkCodec.encodeFragment(oversized, compressed: compressed) }
    }

    let start: Projection = ["date": "2026-11-12", "time": "08:05", "eventName": "200m Schmetterling m",
                             "eventNumber": 1, "round": "PRE", "heat": 2, "lane": 0, "entryTime": 6600,
                             "entryRank": ["overall": ["rank": 1]], "phase": "next", "places": []]
    let completed = start.merging(["phase": "done", "swimTime": 6653, "places": [["place": 8]]]) { _, visible in visible }
    let withdrawn = start.merging(["status": "WDR"]) { _, visible in visible }
    let built = ShareLinkCodec.buildPayload(meetName: full.m,
      swimmer: ["firstName": "Zoë", "lastName": "Müller", "clubs": ["SC Süd"], "jahrgang": 2008],
      swimmerKey: "42", swims: [start, completed, withdrawn], sourceURL: URL(string: full.u!),
      worldAquaticsID: full.wa, generatedDate: Date())
    precondition(built.s == full.s && built.c == full.c && built.wa == full.wa && built.u == full.u)
    precondition(built.e[0].et == 66000 && built.e[0].l == 0 && built.e[0].r == "Vorlauf")
    precondition(built.e[0].st == nil && built.e[0].p == nil && built.e[0].q == nil)
    precondition(built.e[1].st == 66530 && built.e[1].p == 8)
    precondition(built.e[2].q == "WDR" && built.e[2].st == nil && built.e[2].p == nil)
    for source in ["https://meet.example/file.lxf?X-Amz-Signature=secret", "https://meet.example/file.lxf?ToKeN=secret",
                   "https://meet.example/file.lxf?year=2026", "https://127.0.0.1/file.lxf"] {
      let snapshot = ShareLinkCodec.buildPayload(meetName: full.m, swimmer: ["firstName": "Zoë"],
        swimmerKey: "42", swims: [start], sourceURL: URL(string: source),
        worldAquaticsID: full.wa, generatedDate: Date())
      precondition(snapshot.u == nil && snapshot.wa == full.wa && snapshot.e.count == 1)
    }
    print("ShareLinkCodec: fixed web fixture, z1/u1 round trips, schema/size rejection and visible projection passed")
  }

  static func fragment(_ json: Data, compressed: Bool) throws -> String {
    let bytes = compressed ? try (json as NSData).compressed(using: .zlib) as Data : json
    return (compressed ? "z1." : "u1.") + bytes.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }

  static func rejects<T>(_ operation: () throws -> T, line: UInt = #line) {
    do {
      _ = try operation()
      preconditionFailure("Accepted invalid share payload at line \(line)")
    } catch { }
  }
}
