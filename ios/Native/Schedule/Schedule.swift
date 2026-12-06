import Foundation

func swimmerKey(_ s: Swimmer) -> String {
  if let license = s.license, !license.isEmpty { return "license:\(license)" }
  return
    "name:\(s.lastName)|\(s.firstName)|\(s.jahrgang.map(String.init) ?? "")|\(s.clubs.first ?? "")"
}

func entryRank(_ m: Meet, _ s: SwimRecord) -> [String: Any]? {
  guard let e = m.events.first(where: { $0.id == s.eventId }), e.round != "FIN",
    let time = s.entryTime
  else { return nil }
  let entries = m.swims.filter { $0.eventId == s.eventId && $0.entryTime != nil }
  func rank(_ records: [SwimRecord]) -> [String: Int] {
    ["rank": 1 + records.filter { ($0.entryTime ?? Int.max) < time }.count, "of": records.count]
  }
  guard let swimmer = m.swimmers.first(where: { $0.id == s.swimmerId }) else {
    return ["jahrgang": NSNull(), "overall": rank(entries)]
  }
  let year = swimmer.jahrgang
  let age =
    year.map { y -> Any in
      ["jahrgang": y].merging(
        rank(
          entries.filter { record in
            m.swimmers.first(where: { $0.id == record.swimmerId })?.jahrgang == y
          })
      ) { $1 }
    } ?? NSNull()
  return ["jahrgang": age, "overall": rank(entries)]
}

func awardsMedals(_ m: Meet, _ e: MeetEvent) -> Bool {
  if e.round != "PRE" && e.round != "SEM" { return true }
  return !m.events.contains {
    $0.gender == e.gender && $0.stroke == e.stroke && $0.distance == e.distance && $0.relayCount == e.relayCount && $0.round == "FIN"
      && eventBefore(m, e, $0)
  }
}
func eventBefore(_ m: Meet, _ a: MeetEvent, _ b: MeetEvent) -> Bool {
  let ad = m.sessions.first(where: { $0.number == a.session })?.date ?? ""
  let bd = m.sessions.first(where: { $0.number == b.session })?.date ?? ""
  return (bd, b.session, b.order) > (ad, a.session, a.order)
}
func eventIsOver(_ m: Meet, _ e: MeetEvent, _ clock: String) -> Bool {
  if !e.heats.isEmpty && e.heats.allSatisfy({ $0.resultStatus != nil }) { return true }
  let session = m.sessions.first(where: { $0.number == e.session })
  let t = e.heats.last?.daytime ?? e.daytime ?? session?.daytime ?? "00:00"
  return "\(session?.date ?? "")T\(t)" < clock
}
func startOfSwim(_ m: Meet, _ s: SwimRecord) -> String? {
  guard let e = m.events.first(where: { $0.id == s.eventId }),
    let session = m.sessions.first(where: { $0.number == e.session })
  else { return nil }
  let t =
    e.heats.first(where: { $0.id == s.heatId })?.daytime ?? e.daytime ?? session.daytime ?? "00:00"
  return "\(session.date)T\(t)"
}

func matchWords(_ text: String, _ query: String) -> Bool {
  let normalized = text.folding(
    options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de"))
  let q = query.folding(
    options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de"))
  let words = q.split(whereSeparator: { $0.isWhitespace })
  return words.isEmpty || words.allSatisfy { normalized.contains($0) }
}

func scheduleQuery(_ m: Meet, _ name: String, _ args: [Any]) -> Any? {
  func str(_ i: Int) -> String { i < args.count ? (args[i] as? String ?? "") : "" }
  let currentTiming = args.count > 2 ? args[2] as? Bool : nil
  switch name {
  case "swimmerKey":
    let id = (args.first as? Projection)?["id"] as? String ?? str(0)
    return m.swimmers.first(where: { $0.id == id }).map(swimmerKey)
  case "findSwimmer":
    return m.swimmers.first(where: { swimmerKey($0) == str(0) }).map { fields($0) }
  case "searchSwimmers":
    return m.swimmers.filter { matchWords("\($0.firstName) \($0.lastName)", str(0)) }.sorted {
      let last = $0.lastName.compare($1.lastName, locale: Locale(identifier: "de"))
      if last != .orderedSame { return last == .orderedAscending }
      let first = $0.firstName.compare($1.firstName, locale: Locale(identifier: "de"))
      if first != .orderedSame { return first == .orderedAscending }
      return ($0.jahrgang ?? 0) < ($1.jahrgang ?? 0)
    }.map { fields($0) }
  case "searchClubs":
    return m.clubs.filter { matchWords($0.name, str(0)) }.sorted {
      $0.name.localizedCompare($1.name) == .orderedAscending
    }.map { club in
      ["name": club.name, "swimmerCount": m.swimmers.filter { $0.clubs.contains(club.name) }.count]
        as [String: Any]
    }
  case "awardsMedals":
    guard let e = m.events.first(where: { $0.id == str(0) }) else { return nil }
    return awardsMedals(m, e)
  case "eventIsOver":
    guard let e = m.events.first(where: { $0.id == str(0) }) else { return nil }
    return eventIsOver(m, e, str(1))
  case "entryRank":
    guard let s = m.swims.first(where: { $0.swimmerId == str(0) && $0.eventId == str(1) }) else {
      return nil
    }
    return entryRank(m, s)
  case "startOfSwim":
    guard let s = m.swims.first(where: { $0.swimmerId == str(0) && $0.eventId == str(1) }) else {
      return nil
    }
    return startOfSwim(m, s)
  case "swimmerSchedule":
    guard let s = m.swimmers.first(where: { $0.id == str(0) }) else { return nil }
    return ["swimmer": fields(s), "swims": starts(m, s, str(1), includePerson: false, currentTiming: currentTiming)] as Projection
  case "clubSchedule":
    let club = str(0)
    guard m.clubs.contains(where: { $0.name == club }) else { return nil }
    let members = m.swimmers.filter { $0.clubs.contains(club) }
    let swims = sortedStarts(m, members.flatMap { starts(m, $0, str(1), includePerson: true, currentTiming: currentTiming) })
      .filter { $0["club"] as? String == club }
    return [
      "club": ["name": club, "swimmerCount": members.count],
      "upcoming": swims.filter { ($0["phase"] as? String) != "done" },
      "completed": Array(swims.filter { ($0["phase"] as? String) == "done" }.reversed()),
    ]
  case "homePage":
    let clock = str(1)
    let f = args.first as? Projection ?? [:]
    let keys = Set(f["swimmers"] as? [String] ?? [])
    let clubs = Set(f["clubs"] as? [String] ?? [])
    let me = m.swimmers.first { swimmerKey($0) == f["me"] as? String }
    var home = Projection()
    if let me {
      home["me"] =
        ["swimmer": fields(me), "swims": starts(m, me, clock, includePerson: true, currentTiming: currentTiming)] as Projection
    }
    let others = m.swimmers.filter {
      $0.id != me?.id && (keys.contains(swimmerKey($0)) || !clubs.isDisjoint(with: $0.clubs))
    }
    let followed = sortedStarts(
      m,
      others.flatMap { s in
        starts(m, s, clock, includePerson: true, currentTiming: currentTiming).filter {
          keys.contains(swimmerKey(s)) || clubs.contains($0["club"] as? String ?? "")
        }
      })
    if !followed.isEmpty {
      home["followed"] = [
        "upcoming": followed.filter { $0["phase"] as? String != "done" },
        "recent": Array(followed.filter { $0["phase"] as? String == "done" }.reversed()),
      ]
    }
    return home
  default: return nil
  }
}
