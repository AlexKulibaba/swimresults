import Foundation

private final class Node {
  let attributes: [String: String]
  var children = [String: [Node]]()
  init(_ attributes: [String: String]) { self.attributes = attributes }
  subscript(_ name: String) -> String? { attributes[name] }
  func list(_ parent: String, _ element: String) -> [Node] {
    children[parent]?.first?.children[element] ?? []
  }
}
private final class Tree: NSObject, XMLParserDelegate {
  var stack = [Node](), root: Node?
  func parser(
    _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
    qualifiedName: String?, attributes: [String: String]
  ) {
    let node = Node(attributes)
    if let parent = stack.last {
      parent.children[name, default: []].append(node)
    } else if name == "LENEX" {
      root = node
    }
    stack.append(node)
  }
  func parser(
    _ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?
  ) { _ = stack.popLast() }
}
private func hundredths(_ raw: String?) -> Int? {
  guard let raw, raw.range(of: #"^\d+:\d+:\d+\.\d+$"#, options: .regularExpression) != nil else {
    return nil
  }
  let parts = raw.split { $0 == ":" || $0 == "." }.compactMap { Int(String($0)) }
  guard parts.count == 4, parts.allSatisfy({ $0 < 1_000_000 }) else { return nil }
  return ((parts[0] * 60 + parts[1]) * 60 + parts[2]) * 100 + parts[3]
}
func parseLENEX(_ data: Data) throws -> Meet {
  let parser = XMLParser(data: data)
  let tree = Tree()
  parser.delegate = tree
  parser.shouldResolveExternalEntities = false
  guard parser.parse(), let meet = tree.root?.list("MEETS", "MEET").first else {
    throw CocoaError(.fileReadCorruptFile)
  }
  let sessionNodes = meet.list("SESSIONS", "SESSION")
  let clubNodes = meet.list("CLUBS", "CLUB")
  let sessions = sessionNodes.map {
    Session(number: Int($0["number"] ?? "") ?? 0, date: $0["date"] ?? "", daytime: $0["daytime"])
  }
  let dates = sessions.map(\.date).sorted()
  guard let first = dates.first, let last = dates.last else {
    throw CocoaError(.fileReadCorruptFile)
  }
  let strokes = [
    "FREE": "Freistil", "BACK": "Rücken", "BREAST": "Brust", "FLY": "Schmetterling",
    "MEDLEY": "Lagen",
  ]
  let genders = ["F": "weiblich", "M": "männlich", "X": "mixed"]
  var events = [MeetEvent]()
  var places = [String: [Place]]()
  for (node, session) in zip(sessionNodes, sessions) {
    for e in node.list("EVENTS", "EVENT") {
      for g in e.list("AGEGROUPS", "AGEGROUP") {
        for r in g.list("RANKINGS", "RANKING") {
          if let id = r["resultid"], let place = Int(r["place"] ?? ""), place > 0 {
            places[id, default: []].append(Place(group: g["name"] ?? "Wertung", place: place))
          }
        }
      }
      guard let style = e.children["SWIMSTYLE"]?.first else { continue }
      let count = Int(style["relaycount"] ?? "") ?? 1
      let relayCount = (2...16).contains(count) ? count : nil
      let legDistance = min(max(Int(style["distance"] ?? "") ?? 0, 0), 1_000_000)
      let distance = legDistance * (relayCount ?? 1)
      let stroke = style["stroke"] ?? ""
      let gender = e["gender"] ?? ""
      let prefix = relayCount.map { "\($0)x" } ?? ""
      let name = ["\(prefix)\(legDistance)m", strokes[stroke] ?? stroke, genders[gender]].compactMap { $0 }
        .joined(separator: " ")
      let heats = e.list("HEATS", "HEAT").map {
        Heat(id: $0["heatid"] ?? "", number: Int($0["number"] ?? "") ?? 0, daytime: $0["daytime"])
      }
      events.append(
        MeetEvent(
          id: e["eventid"] ?? "", number: Int(e["number"] ?? "") ?? 0,
          order: Int(e["order"] ?? e["number"] ?? "") ?? 0, session: session.number,
          name: style["name"] ?? name, round: e["round"] ?? "TIM", gender: gender, stroke: stroke,
          distance: distance, daytime: e["daytime"], heats: heats, relayCount: relayCount))
    }
  }
  let valid = Set(events.filter { $0.relayCount == nil }.map(\.id))
  var swimmerIDs = [String: String]()
  var swimmers = [Swimmer]()
  var swims = [SwimRecord]()
  var licenses = [String: Int]()
  for c in clubNodes {
    let club = c["name"] ?? ""
    for a in c.list("ATHLETES", "ATHLETE") {
      let original = a["athleteid"] ?? ""
      let license = a["license"].flatMap { $0.isEmpty ? nil : $0 }
      var id = original
      if let license, let i = licenses[license] {
        id = swimmers[i].id
        if !swimmers[i].clubs.contains(club) { swimmers[i].clubs.append(club) }
      } else {
        if let license { licenses[license] = swimmers.count }
        swimmers.append(
          Swimmer(
            id: id, firstName: a["firstname"] ?? "", lastName: a["lastname"] ?? "",
            jahrgang: a["birthdate"].flatMap { Int($0.prefix(4)) }, clubs: [club], license: license)
        )
      }
      swimmerIDs[original] = id
      var order = [String]()
      var records = [String: SwimRecord]()
      func store(_ row: SwimRecord) {
        if records[row.eventId] == nil { order.append(row.eventId) }
        records[row.eventId] = row
      }
      for e in a.list("ENTRIES", "ENTRY") {
        guard let event = e["eventid"], valid.contains(event) else { continue }
        store(
          SwimRecord(
            swimmerId: id, eventId: event, club: club, heatId: e["heatid"],
            lane: Int(e["lane"] ?? ""), status: nil, entryTime: hundredths(e["entrytime"]),
            swimTime: nil, reactionTime: nil, splits: [], places: []))
      }
      for r in a.list("RESULTS", "RESULT") {
        guard let event = r["eventid"], valid.contains(event) else { continue }
        let entry = records[event]
        let splits = r.list("SPLITS", "SPLIT").compactMap { s -> Split? in
          guard let t = hundredths(s["swimtime"]), t != 0 else { return nil }
          return Split(distance: Int(s["distance"] ?? "") ?? 0, time: t)
        }
        store(
          SwimRecord(
            swimmerId: id, eventId: event, club: club, heatId: r["heatid"] ?? entry?.heatId,
            lane: Int(r["lane"] ?? "") ?? entry?.lane, status: r["status"],
            entryTime: entry?.entryTime, swimTime: hundredths(r["swimtime"]),
            reactionTime: Int(r["reactiontime"] ?? ""), splits: splits,
            places: places[r["resultid"] ?? ""] ?? []))
      }
      swims.append(contentsOf: order.compactMap { records[$0] })
    }
  }
  let relayEvents = Dictionary(events.filter { $0.relayCount != nil }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
  let relays = clubNodes.enumerated().flatMap { clubIndex, club in
    club.list("RELAYS", "RELAY").enumerated().flatMap { index, relay -> [RelayRecord] in
      let entryRows = relay.list("ENTRIES", "ENTRY")
      let resultRows = relay.list("RESULTS", "RESULT")
      let entries = Dictionary(entryRows.compactMap { row in row["eventid"].map { ($0, row) } }, uniquingKeysWith: { _, last in last })
      let results = Dictionary(resultRows.compactMap { row in row["eventid"].map { ($0, row) } }, uniquingKeysWith: { _, last in last })
      var seen = Set<String>()
      return (entryRows + resultRows).compactMap { row in
        guard let eventID = row["eventid"], seen.insert(eventID).inserted,
          let event = relayEvents[eventID], let count = event.relayCount else { return nil }
        let entry = entries[eventID], result = results[eventID]
        var times = [0: 0]
        for split in result?.list("SPLITS", "SPLIT") ?? [] {
          if let distance = Int(split["distance"] ?? ""), let time = hundredths(split["swimtime"]), time > 0 {
            times[distance] = time
          }
        }
        let swimTime = hundredths(result?["swimtime"])
        if let swimTime, swimTime > 0 { times[event.distance] = swimTime }
        let lineup = result?.children["RELAYPOSITIONS"] == nil ? entry : result
        let positions = Dictionary((lineup?.list("RELAYPOSITIONS", "RELAYPOSITION") ?? []).compactMap { position in
          Int(position["number"] ?? "").map { ($0, position) }
        }, uniquingKeysWith: { _, last in last })
        let legDistance = event.distance / count
        let legs = (1...count).map { number in
          let position = positions[number]
          let splitTime: Int?
          if let start = times[(number - 1) * legDistance], let finish = times[number * legDistance], finish > start {
            splitTime = finish - start
          } else { splitTime = nil }
          return RelayLeg(
            number: number, swimmerId: position?["athleteid"].flatMap { swimmerIDs[$0] },
            stroke: relayLegStroke(event.stroke, number), splitTime: splitTime,
            reactionTime: Int(position?["reactiontime"] ?? (number == 1 ? result?["reactiontime"] : nil) ?? ""))
        }
        return RelayRecord(
          id: "lenex-\(clubIndex)-\(index)", eventId: eventID, club: club["name"] ?? "",
          name: relay["name"].flatMap { $0.isEmpty ? nil : $0 }, number: Int(relay["number"] ?? ""),
          heatId: result?["heatid"] ?? entry?["heatid"], lane: Int(result?["lane"] ?? entry?["lane"] ?? ""),
          status: result?["status"], entryTime: hundredths(entry?["entrytime"]), swimTime: swimTime,
          places: places[result?["resultid"] ?? ""] ?? [], legs: legs)
      }
    }
  }
  return Meet(
    summary: MeetSummary(
      name: meet["name"] ?? "", city: meet["city"] ?? "", course: meet["course"] ?? "",
      firstDay: first, lastDay: last), clubs: clubNodes.map { Club(name: $0["name"] ?? "") },
    swimmers: swimmers, sessions: sessions, events: events, swims: swims, relays: relays)
}
