import Foundation

typealias Projection = [String: Any]

private struct StartDiscipline: Equatable {
  let gender, stroke: String
  let distance: Int
  let relayCount: Int?

  init(_ event: MeetEvent) {
    gender = event.gender
    stroke = event.stroke
    distance = event.distance
    relayCount = event.relayCount
  }
}

func prelimOf(_ m: Meet, _ e: MeetEvent) -> MeetEvent? {
  m.events.filter {
    $0.round == "PRE" && $0.gender == e.gender && $0.stroke == e.stroke && $0.distance == e.distance
      && $0.relayCount == e.relayCount && eventBefore(m, $0, e)
  }.sorted { eventBefore(m, $0, $1) }.last
}
func roundPrerequisitesAreFinished(_ m: Meet, _ event: MeetEvent, includeSemifinals: Bool = true,
                                   isFinished: (MeetEvent) -> Bool) -> Bool {
  guard event.round == "FIN" || (includeSemifinals && event.round == "SEM") else { return true }
  let prelim = prelimOf(m, event)
  if let prelim, !isFinished(prelim) { return false }
  guard includeSemifinals, event.round == "FIN" else { return true }
  let discipline = StartDiscipline(event)
  return !m.events.contains { semi in
    semi.round == "SEM" && StartDiscipline(semi) == discipline && eventBefore(m, semi, event)
      && (prelim.map { eventBefore(m, $0, semi) } ?? true) && !isFinished(semi)
  }
}

func starts(_ m: Meet, _ person: Swimmer, _ clock: String, includePerson: Bool,
            currentTiming: Bool? = nil) -> [Projection] {
  func roundIsFinished(_ event: MeetEvent) -> Bool {
    guard let currentTiming, !event.heats.isEmpty else { return eventIsOver(m, event, clock) }
    let states = sessionHeatStates(m, event.session, clock, currentTiming: currentTiming)
    return event.heats.allSatisfy { states[$0.id] == "finished" }
  }
  var rows = [Projection]()
  for r in m.swims where r.swimmerId == person.id {
    guard let e = m.events.first(where: { $0.id == r.eventId }),
          roundPrerequisitesAreFinished(m, e, includeSemifinals: currentTiming != nil, isFinished: roundIsFinished)
    else { continue }
    var events = [e]
    if e.round == "PRE", !roundIsFinished(e) {
      let statusHidden = currentTiming.map {
        !eventResultVisibility(m, e, heatID: r.heatId, clock: clock, currentTiming: $0).heatFinished && r.status != "WDR"
      } ?? false
      if r.status == nil || statusHidden {
        events += m.events.filter { $0.round == "FIN" && prelimOf(m, $0)?.id == e.id }
      }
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
      let finished = visibility?.heatFinished ?? (currentTiming == nil && started)
      let over = visibility?.eventOver ?? eventIsOver(m, candidate, clock)
      var row: Projection = [
        "eventId": candidate.id, "session": s.number, "club": r.club,
        "eventNumber": candidate.number, "eventName": candidate.name, "round": candidate.round,
        "ifQualified": possible, "date": s.date,
        "timeApproximate": time != nil && heat?.daytime == nil, "heatCount": candidate.heats.count,
        "phase": finished ? "done" : "later",
        "awardsMedals": (visibility.map { $0.eventOver && $0.heatFinished } ?? (currentTiming == nil)) && awardsMedals(m, candidate),
      ]
      row["time"] = time
      row["entryTime"] = r.entryTime
      if possible {
        let finals = currentTiming == nil ? m.swims.filter { $0.eventId == candidate.id }.compactMap(\.lane) : []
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
      var places: [Projection] = []
      if !possible && r.status == nil && over && (currentTiming == nil || finished) {
        places = r.places.map(fields)
        if currentTiming != nil && r.swimTime != nil && !places.isEmpty {
          // Match the timed participants in Gesamtergebnis. At this point all event heats are visible.
          let heatIDs = Set(candidate.heats.map(\.id))
          let swimmerIDs = Set(m.swimmers.map(\.id))
          let finishers = m.swims.filter {
            $0.eventId == candidate.id && $0.status == nil && $0.swimTime != nil
              && $0.heatId.map(heatIDs.contains) == true && swimmerIDs.contains($0.swimmerId)
          }
          for (index, place) in r.places.enumerated() {
            let total = EventResultRanking.isOpen(place.group) ? finishers.count : finishers.count { swim in
              swim.places.contains { $0.group == place.group && $0.place > 0 }
            }
            // Some snapshots have incomplete classifications. Do not invent a denominator.
            if place.place > 0 && place.place <= total { places[index]["of"] = total }
          }
        }
      }
      row["places"] = places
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
  if currentTiming != nil {
    let startEventIDs = Set(rows.compactMap { $0["eventId"] as? String })
    let cycleByEventID = Dictionary(m.events.filter { startEventIDs.contains($0.id) }.map { event in
      let prelim = event.round == "SEM" || event.round == "FIN" ? prelimOf(m, event) : nil
      return (event.id, prelim?.id ?? event.id)
    }, uniquingKeysWith: { first, _ in first })
    func cycleID(_ row: Projection) -> String? {
      (row["eventId"] as? String).flatMap { cycleByEventID[$0] }
    }
    let cycleRows = Dictionary(grouping: rows, by: cycleID)
    // Reuse already visibility-checked starts, in eventBefore order. Do not copy heat assignments
    // (or a nested progression) into the comparison rows.
    let progressionKeys: Set<String> = ["eventId", "eventName", "round", "phase", "ifQualified", "time", "timeApproximate",
                                        "entryTime", "entryRank", "swimTime", "status", "places", "awardsMedals"]
    let progressions = cycleRows.mapValues { $0.map { row in row.filter { progressionKeys.contains($0.key) } } }
    for i in rows.indices {
      rows[i]["progression"] = progressions[cycleID(rows[i])]
    }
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
