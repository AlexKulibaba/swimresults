import Foundation

typealias Projection = [String: Any]
func prelimOf(_ m: Meet, _ e: MeetEvent) -> MeetEvent? {
  m.events.filter {
    $0.round == "PRE" && $0.gender == e.gender && $0.stroke == e.stroke && $0.distance == e.distance
      && $0.relayCount == e.relayCount && eventBefore(m, $0, e)
  }.sorted { eventBefore(m, $0, $1) }.last
}
func starts(_ m: Meet, _ person: Swimmer, _ clock: String, includePerson: Bool,
            currentTiming: Bool? = nil) -> [Projection] {
  func prelimIsOver(_ event: MeetEvent) -> Bool {
    guard let currentTiming, !event.heats.isEmpty else { return eventIsOver(m, event, clock) }
    let states = sessionHeatStates(m, event.session, clock, currentTiming: currentTiming)
    return event.heats.allSatisfy { states[$0.id] == "finished" }
  }
  var rows = [Projection]()
  for r in m.swims where r.swimmerId == person.id {
    guard let e = m.events.first(where: { $0.id == r.eventId }) else { continue }
    if e.round == "FIN", let pre = prelimOf(m, e), !prelimIsOver(pre) { continue }
    var events = [e]
    if e.round == "PRE", r.status == nil, !prelimIsOver(e) {
      events += m.events.filter { $0.round == "FIN" && prelimOf(m, $0)?.id == e.id }
    }
    for candidate in events {
      guard let s = m.sessions.first(where: { $0.number == candidate.session }) else { continue }
      let possible = e.id != candidate.id
      let heat =
        possible ? candidate.heats.first : candidate.heats.first(where: { $0.id == r.heatId })
      let time = heat?.daytime ?? candidate.daytime ?? s.daytime
      let started = s.date + "T" + (time ?? "00:00") < clock
      let visibility = possible ? nil : currentTiming.map {
        eventResultVisibility(m, candidate, heatID: heat?.id, clock: clock, currentTiming: $0)
      }
      let finished = visibility?.heatFinished ?? started
      let over = visibility?.eventOver ?? eventIsOver(m, candidate, clock)
      var row: Projection = [
        "eventId": candidate.id, "session": s.number, "club": r.club,
        "eventNumber": candidate.number, "eventName": candidate.name, "round": candidate.round,
        "ifQualified": possible, "date": s.date,
        "timeApproximate": time != nil && heat?.daytime == nil, "heatCount": candidate.heats.count,
        "phase": finished ? "done" : "later",
        "awardsMedals": (visibility?.eventOver ?? true) && awardsMedals(m, candidate),
      ]
      row["time"] = time
      row["entryTime"] = r.entryTime
      if possible {
        let finals = m.swims.filter { $0.eventId == candidate.id }.compactMap(\.lane)
        let seeds = m.swims.filter { $0.eventId == e.id }
        let maxLane = finals.max() ?? seeds.compactMap(\.lane).max() ?? 8
        let lanes = maxLane >= 10 ? 10 : maxLane >= 6 ? min(maxLane, 8) : 8
        let tier =
          ["B", "C", "D"].firstIndex {
            candidate.name.range(
              of: "\\b\($0)-?Finale\\b|\\bFinale\\s+\($0)\\b",
              options: [.regularExpression, .caseInsensitive]) != nil
          }.map { $0 + 1 } ?? 0
        let cutoff = (tier + 1) * lanes
        let times = seeds.filter { $0.status != "WDR" }.compactMap(\.entryTime).sorted()
        var estimate: Projection = [
          "lanes": lanes, "minRank": tier * lanes + 1, "cutoffRank": cutoff,
        ]
        estimate["seedRank"] = r.entryTime.map { t in 1 + times.filter { $0 < t }.count }
        estimate["cutoffTime"] = times.isEmpty ? nil : times[min(times.count, cutoff) - 1]
        row["qualificationEstimate"] = estimate
      } else {
        row["heatId"] = heat?.id
        row["heat"] = heat?.number
        row["lane"] = r.lane
        row["entryRank"] = entryRank(m, r)
        row["swimTime"] = finished ? r.swimTime : nil
        row["status"] = finished || r.status == "WDR" ? r.status : nil
      }
      row["places"] =
        !possible && r.status == nil && over ? r.places.map(fields) : []
      if includePerson { row["swimmer"] = fields(person) }
      rows.append(row)
    }
  }
  rows = sortedStarts(m, rows)
  if let i = rows.firstIndex(where: {
    $0["phase"] as? String == "later" && $0["status"] == nil && $0["ifQualified"] as? Bool == false
  }) {
    rows[i]["phase"] = "next"
  }
  return rows
}
func sortedStarts(_ m: Meet, _ rows: [Projection]) -> [Projection] {
  let orders = Dictionary(m.events.map { ($0.id, $0.order) }, uniquingKeysWith: { a, _ in a })
  func key(_ row: Projection) -> (String, Int, Int, Int) {
    (
      row["date"] as? String ?? "", row["session"] as? Int ?? 0,
      orders[row["eventId"] as? String ?? ""] ?? 0, row["heat"] as? Int ?? 0
    )
  }
  return rows.sorted { key($0) < key($1) }
}
