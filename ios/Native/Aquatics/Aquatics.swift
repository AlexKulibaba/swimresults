import Foundation

extension String { fileprivate var nilIfEmpty: String? { isEmpty ? nil : self } }
private func num(_ value: Any?) -> Double {
  if let n = value as? NSNumber { return n.doubleValue }
  return Double(value as? String ?? "") ?? 0
}
private func clock(_ raw: String?) -> String? {
  guard let raw = raw, let r = raw.range(of: #"^\d{2}:\d{2}"#, options: .regularExpression) else {
    return nil
  }
  return String(raw[r])
}
private func phase(_ p: String?, _ h: String?) -> Int {
  let p = (p ?? "").lowercased()
  let h = (h ?? "").lowercased()
  if h.contains("timed final") { return 3 }
  if p.contains("semi") { return 1 }
  if p.contains("final") { return 2 }
  if p.contains("heat") || p.contains("prelim") { return 0 }
  return 3
}
private typealias Discipline = (gender: String, stroke: String, distance: Int, name: String, count: Int)
private func discipline(_ name: String) -> Discipline? {
  let pattern = #"^(Women|Men|Mixed)(?:'s)?\s+(?:(\d+)\s*[x×]\s*)?(\d+)m\s+(.+)$"#
  guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
    let match = regex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name))
  else { return nil }
  func part(_ index: Int) -> String {
    Range(match.range(at: index), in: name).map { String(name[$0]) } ?? ""
  }
  let count = Int(part(2).isEmpty ? "1" : part(2)) ?? 0
  let legDistance = Int(part(3)) ?? 0
  let gender = part(1).lowercased()
  let stroke = part(4).trimmingCharacters(in: .whitespaces).lowercased()
    .replacingOccurrences(of: #"\s+relay$"#, with: "", options: .regularExpression)
  let genders = ["women": ("F", "weiblich"), "men": ("M", "männlich"), "mixed": ("X", "mixed")]
  let strokes = [
    "freestyle": ("FREE", "Freistil"), "backstroke": ("BACK", "Rücken"),
    "breaststroke": ("BREAST", "Brust"), "butterfly": ("FLY", "Schmetterling"),
    "medley": ("MEDLEY", "Lagen"), "individual medley": ("MEDLEY", "Lagen"),
  ]
  guard let g = genders[gender], let s = strokes[stroke], (1...16).contains(count),
    (1...1_000_000).contains(legDistance) else { return nil }
  let prefix = count > 1 ? "\(count)x" : ""
  return (g.0, s.0, count * legDistance, "\(prefix)\(legDistance)m \(s.1) \(g.1)", count)
}
private func waTime(_ raw: String?) -> Int? {
  guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
    return nil
  }
  let p = raw.split(separator: ":", omittingEmptySubsequences: false).compactMap { Double($0) }
  guard p.count == raw.filter({ $0 == ":" }).count + 1 else { return nil }
  let total: Double
  if p.count == 1 {
    total = p[0]
  } else if p.count == 2 {
    total = p[0] * 60 + p[1]
  } else if p.count == 3 {
    total = p[0] * 3600 + p[1] * 60 + p[2]
  } else {
    return nil
  }
  guard total.isFinite, total > 0, total < 1e12 else { return nil }
  let v = Int((total * 100).rounded())
  return v > 0 ? v : nil
}
private func reaction(_ raw: String?) -> Int? {
  guard let raw = raw else { return nil }
  let n = Double(raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "+", with: ""))
  return n.flatMap { $0.isFinite && abs($0) < 1e12 ? Int(floor($0 * 100 + 0.5)) : nil }
}
private func splitDistance(_ raw: String?) -> Int? {
  guard let raw = raw, let r = raw.range(of: #"\d+"#, options: .regularExpression) else {
    return nil
  }
  return Int(raw[r])
}
private func status(_ raw: String?, _ time: Int?) -> String? {
  guard time == nil, let code = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
    !code.isEmpty
  else { return nil }
  return code == "DQ" ? "DSQ" : code
}
private func makeSwimmer(_ id: String, _ row: [String: Any], _ club: String, _ year: Int) -> Swimmer
{
  let first = row["FirstName"] as? String ?? ""
  let last = row["LastName"] as? String ?? ""
  let full = (row["FullName"] as? String ?? "").trimmingCharacters(in: .whitespaces)
  let parts = full.split(whereSeparator: { $0.isWhitespace }).map(String.init)
  let names: (String, String)
  if !first.isEmpty && !last.isEmpty {
    names = (
      first.trimmingCharacters(in: .whitespaces),
      titleSurname(last.trimmingCharacters(in: .whitespaces))
    )
  } else if parts.isEmpty {
    names = ("", "Unbekannt")
  } else if parts.count == 1 {
    names = ("", titleSurname(parts[0]))
  } else if let i = parts.firstIndex(where: { $0 != $0.uppercased() }), i > 0 {
    names = (parts[i...].joined(separator: " "), titleSurname(parts[..<i].joined(separator: " ")))
  } else {
    names = (parts.dropLast().joined(separator: " "), titleSurname(parts.last!))
  }
  let age = row["AthleteResultAge"] as? Int
  return Swimmer(
    id: id, firstName: names.0, lastName: names.1,
    jahrgang: age.flatMap { $0 > 0 ? year - $0 : nil }, clubs: [club],
    license: (row["GmsId"] as? String) ?? (row["PersonId"] as? String))
}
private func titleSurname(_ raw: String) -> String {
  guard raw == raw.uppercased() else { return raw }
  var capitalize = true
  var result = ""
  for ch in raw.lowercased() {
    result += capitalize ? ch.uppercased() : String(ch)
    capitalize = ch.isWhitespace || ch == "'" || ch == "-"
  }
  return result
}

func parseAquatics(_ data: Data) throws -> Meet {
  guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
    root["format"] as? String == "world-aquatics-v1",
    let competition = root["competition"] as? [String: Any]
  else { throw CocoaError(.fileReadCorruptFile) }
  let rawEvents = root["events"] as? [[String: Any]] ?? []
  let title = "\(competition["Name"] ?? "") \(competition["EventTypeName"] ?? "")"
  let course =
    title.range(of: #"\(25m\)|short\s*course"#, options: [.regularExpression, .caseInsensitive])
      == nil ? "LCM" : "SCM"
  let year =
    Int((competition["From"] as? String ?? "").prefix(4))
    ?? Calendar.current.component(.year, from: Date())
  typealias Row = [String: Any]
  struct Group {
    var name: String
    var style: Discipline
    var slot: String
    var time: String
    var round: String
    var heats: [Row]
  }
  var groups = [String: Group]()
  for event in rawEvents {
    guard let name = event["DisciplineName"] as? String, let style = discipline(name),
      let disciplineID = event["Id"] as? String
    else { continue }
    for heat in event["Heats"] as? [Row] ?? [] {
      guard heat["IsSummary"] as? Bool != true, heat["PhaseName"] as? String != "Summary",
        let raw = heat["Date"] as? String, !raw.isEmpty
      else { continue }
      let date = String(raw.prefix(10))
      let time = clock(heat["Time"] as? String) ?? "09:00"
      let evening = time >= "16:00"
      let round = ["PRE", "SEM", "FIN", "TIM"][
        phase(heat["PhaseName"] as? String, heat["Name"] as? String)]
      let key = "\(disciplineID)|\(round)|\(date)|\(evening ? "E" : "M")"
      var g =
        groups[key]
        ?? Group(
          name: name, style: style, slot: date + (evening ? "|1" : "|0"), time: time, round: round,
          heats: [])
      g.heats.append(heat)
      g.time = min(g.time, time)
      groups[key] = g
    }
  }
  let slots = Set(groups.values.map(\.slot)).sorted()
  guard !slots.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
  let sessions = slots.enumerated().map { i, slot in
    Session(
      number: i + 1, date: String(slot.prefix(10)),
      daytime: groups.values.filter { $0.slot == slot }.map(\.time).min())
  }
  var events = [MeetEvent]()
  var swims = [SwimRecord]()
  var relays = [RelayRecord]()
  var swimmers = [Swimmer]()
  var index = [String: Int]()
  var clubs = Set<String>()
  var orders = [Int: Int]()
  func upsert(_ row: Row, _ club: String) -> String {
    clubs.insert(club)
    let person = (row["PersonId"] as? String)?.nilIfEmpty ?? (row["GmsId"] as? String)?.nilIfEmpty
      ?? "\(club):\(row["FullName"] ?? "unknown")"
    if let j = index[person] {
      if !swimmers[j].clubs.contains(club) { swimmers[j].clubs.append(club) }
    } else {
      index[person] = swimmers.count
      swimmers.append(makeSwimmer(person, row, club, year))
    }
    return person
  }
  for (key, g) in groups.sorted(by: {
    ($0.value.slot, $0.value.time, $0.value.name, $0.key) < (
      $1.value.slot, $1.value.time, $1.value.name, $1.key
    )
  }) {
    let session = slots.firstIndex(of: g.slot)! + 1
    let id = "wa-" + key
    orders[session, default: 0] += 1
    let sorted = g.heats.sorted {
      (num($0["UnitCode"] ?? $0["Order"]), $0["Time"] as? String ?? "") < (
        num($1["UnitCode"] ?? $1["Order"]), $1["Time"] as? String ?? ""
      )
    }
    var heats = [Heat]()
    for (i, h) in sorted.enumerated() {
      let n = Int(String(describing: h["UnitCode"] ?? "")) ?? 0
      let number = n == 0 ? i + 1 : n
      let heat = id + "-h\(number)"
      var published = false
      for (rowIndex, row) in (h["Results"] as? [Row] ?? []).enumerated() {
        let club =
          (row["NAT"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
          ?? "INT"
        clubs.insert(club)
        let time = waTime(row["Time"] as? String)
        let rowStatus = status(row["ScoringAbbr"] as? String, time)
        if time != nil || (rowStatus != nil && rowStatus != "WDR") { published = true }
        let rank = row["Rank"] as? Int ?? 0
        let places = rank > 0 ? [Place(group: "Offene Wertung", place: rank)] : []
        if g.style.count > 1 {
          let members = row["SubResults"] as? [Row] ?? []
          let legs = (1...g.style.count).map { number in
            let member = number <= members.count ? members[number - 1] : [:]
            let known = ["PersonId", "GmsId", "FullName", "FirstName", "LastName"].contains {
              (member[$0] as? String)?.isEmpty == false
            }
            let nation = (member["NAT"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? club
            return RelayLeg(
              number: number, swimmerId: known ? upsert(member, nation) : nil,
              stroke: relayLegStroke(g.style.stroke, number),
              splitTime: waTime(member["SubResultTime"] as? String), reactionTime: reaction(member["RT"] as? String))
          }
          let name = ["NATName", "FullName"].compactMap {
            (row[$0] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
          }.first
          relays.append(RelayRecord(
            id: "wa-\(heat)-\(rowIndex)", eventId: id, club: club, name: name, number: nil,
            heatId: heat, lane: row["Lane"] as? Int, status: rowStatus, entryTime: nil,
            swimTime: time, places: places, legs: legs))
          continue
        }
        let person = upsert(row, club)
        let splits = (row["Splits"] as? [Row] ?? []).compactMap { s -> Split? in
          guard let d = splitDistance(s["Distance"] as? String),
            let t = waTime(s["Time"] as? String)
          else { return nil }
          return Split(distance: d, time: t)
        }.sorted { $0.distance < $1.distance }
        swims.append(
          SwimRecord(
            swimmerId: person, eventId: id, club: club, heatId: heat, lane: row["Lane"] as? Int,
            status: rowStatus, entryTime: nil, swimTime: time,
            reactionTime: reaction(row["RT"] as? String), splits: splits,
            places: places))
      }
      // Official once World Aquatics marks it so; provisional while published results await that.
      let resultStatus =
        h["ResultStatus"] as? String == "OFFICIAL" ? "official" : published ? "provisional" : nil
      heats.append(
        Heat(
          id: heat, number: number, daytime: clock(h["Time"] as? String),
          resultStatus: resultStatus))
    }
    events.append(
      MeetEvent(
        id: id, number: events.count + 1, order: orders[session]!, session: session,
        name: g.style.name, round: g.round, gender: g.style.gender, stroke: g.style.stroke, distance: g.style.distance,
        daytime: g.time, heats: heats, relayCount: g.style.count > 1 ? g.style.count : nil))
  }
  let summary = MeetSummary(
    name: (competition["OfficialName"] as? String)?.nilIfEmpty ?? competition["Name"] as? String
      ?? "World Aquatics Championships",
    city: (competition["City"] as? String)?.nilIfEmpty ?? competition["CountryCode"] as? String
      ?? "", course: course, firstDay: sessions.first!.date, lastDay: sessions.last!.date)
  return Meet(
    summary: summary, clubs: clubs.sorted().map { Club(name: $0) }, swimmers: swimmers,
    sessions: sessions, events: events, swims: swims, relays: relays)
}
