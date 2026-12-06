import Foundation

private func timeKey(_ date: String, _ daytime: String?) -> String {
  "\(date)T\(daytime ?? "00:00")"
}
private func sortedHeats(_ event: MeetEvent) -> [Heat] {
  event.heats.sorted { $0.number < $1.number }
}
func sessionHeatStates(_ m: Meet, _ number: Int, _ clock: String,
                    currentTiming: Bool? = nil) -> [String: String] {
  guard let s = m.sessions.first(where: { $0.number == number }) else { return [:] }
  let es = m.events.filter { $0.session == number }.sorted {
    $0.order == $1.order ? $0.number < $1.number : $0.order < $1.order
  }
  let flat = es.flatMap { e in
    sortedHeats(e).map { heat -> (Heat, String?) in
      let daytime = heat.daytime ?? e.daytime ?? s.daytime
      return (heat, currentTiming == false && daytime == nil ? nil : timeKey(s.date, daytime))
    }
  }
  var out = [String: String]()
  for i in flat.indices {
    guard let start = flat[i].1 else {
      out[flat[i].0.id] = "scheduled"
      continue
    }
    let next = flat.dropFirst(i + 1).first { $0.1.map { $0 > start } == true }?.1
    // Current timing can finish a heat ahead of the scheduled next start. Replay cannot
    // use publication as historical evidence: a snapshot has no publication timestamps.
    out[flat[i].0.id] =
      currentTiming != false && flat[i].0.resultStatus != nil && (currentTiming == nil || clock >= start)
      ? "finished"
      : clock < start
      ? "scheduled"
      : ((next != nil && clock < next!) || (next == nil && clock == start) ? "running" : "finished")
  }
  return out
}
private func sessionEvents(_ m: Meet, _ clock: String, currentTiming: Bool? = nil) -> [[String: Any]] {
  let result = Set(
    m.swims.filter {
      $0.heatId != nil && ($0.swimTime != nil || ($0.status != nil && (currentTiming != nil || $0.status != "WDR")))
    }.compactMap { $0.heatId })
  let relayResult = Set((m.relays ?? []).filter {
    $0.swimTime != nil || ($0.status != nil && (currentTiming != nil || $0.status != "WDR"))
  }.compactMap(\.heatId))
  return m.sessions.sorted { $0.date == $1.date ? $0.number < $1.number : $0.date < $1.date }.map {
    s in
    let heatStates = sessionHeatStates(m, s.number, clock, currentTiming: currentTiming)
    let events = m.events.filter { $0.session == s.number }.sorted {
      $0.order == $1.order ? $0.number < $1.number : $0.order < $1.order
    }.map { e -> [String: Any] in
      let hs = sortedHeats(e).map { h -> [String: Any] in
        [
          "id": h.id, "number": h.number, "daytime": h.daytime.map { $0 as Any } ?? NSNull(),
          "state": heatStates[h.id] ?? "scheduled",
          "resultStatus": (currentTiming == nil || heatStates[h.id] == "finished" ? h.resultStatus : nil)
            .map { $0 as Any } ?? NSNull(),
        ]
      }
      let finished = hs.filter { ($0["state"] as? String) == "finished" }
      let f = finished.count
      let st: String
      if hs.isEmpty {
        let t = timeKey(s.date, e.daytime ?? s.daytime)
        st = clock < t ? "scheduled" : (clock == t ? "running" : "finished")
      } else if f == hs.count {
        st = "finished"
      } else if hs.contains(where: {
        ["running", "finished"].contains($0["state"] as? String ?? "")
      }) {
        st = "running"
      } else {
        st = "scheduled"
      }
      return [
        "id": e.id, "number": e.number, "order": e.order, "name": e.name, "round": e.round,
        "gender": e.gender,
        "daytime": (sortedHeats(e).first?.daytime ?? e.daytime ?? s.daytime).map { $0 as Any }
          ?? NSNull(), "state": st, "heats": hs, "finishedHeats": f,
        "hasResults": (currentTiming != nil ? finished : (st == "finished" ? hs : [])).contains {
          let id = $0["id"] as? String ?? ""
          return result.contains(id) || relayResult.contains(id)
        },
      ]
    }
    return ["session": fields(s), "events": events]
  }
}
private func splitProjection(_ swim: SwimRecord, _ distance: Int, _ time: Int) -> [[String: Int]] {
  let splits =
    swim.splits.filter { $0.distance < distance }.sorted { $0.distance < $1.distance } + [
      Split(distance: distance, time: time)
    ]
  var prevD = 0
  var prevT = 0
  return splits.map { x in
    defer {
      prevD = x.distance
      prevT = x.time
    }
    return ["from": prevD, "to": x.distance, "cumulative": x.time, "segment": x.time - prevT]
  }
}
private func eventHeats(_ m: Meet, _ id: String, _ clock: String, currentTiming: Bool? = nil) -> [String: Any]? {
  guard let e = m.events.first(where: { $0.id == id }),
    let s = m.sessions.first(where: { $0.number == e.session })
  else { return nil }
  let sorted = sortedHeats(e)
  let state = sessionHeatStates(m, s.number, clock, currentTiming: currentTiming)
  let over = eventIsOver(m, e, clock) && (currentTiming == nil || sorted.allSatisfy { state[$0.id] == "finished" })
  let relays = (m.relays ?? []).filter { $0.eventId == e.id }
  let heatSwimmers = Dictionary(m.swimmers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
  let heats: [[String: Any]] = sorted.map { h in
    let st = state[h.id] ?? "scheduled"
    let finished = st == "finished"
    let lanes: [[String: Any]] = m.swims.filter { $0.eventId == e.id && $0.heatId == h.id }
      .compactMap { r -> [String: Any]? in
        guard let swimmer = m.swimmers.first(where: { $0.id == r.swimmerId }) else { return nil }
        let t = finished ? r.swimTime : nil
        let valid = finished && r.status == nil && t != nil
        return [
          "lane": r.lane.map { $0 as Any } ?? NSNull(), "swimmer": fields(swimmer), "club": r.club,
          "entryTime": r.entryTime.map { $0 as Any } ?? NSNull(),
          "entryRank": entryRank(m, r).map { $0 as Any } ?? NSNull(),
          "swimTime": t.map { $0 as Any } ?? NSNull(),
          "status": (finished || r.status == "WDR")
            ? (r.status.map { $0 as Any } ?? NSNull()) : NSNull(),
          "reactionTime": (finished ? r.reactionTime : nil).map { $0 as Any } ?? NSNull(),
          "differenceFromEntryTime": (finished && t != nil && r.entryTime != nil)
            ? t! - r.entryTime! as Any : NSNull(),
          "places": finished && r.status == nil && over ? r.places.map { fields($0) } : [],
          "splits": valid && !r.splits.isEmpty ? splitProjection(r, e.distance, t!) : [],
        ]
      }.sorted { ($0["lane"] as? Int ?? Int.max) < ($1["lane"] as? Int ?? Int.max) }
    var projection: [String: Any] = [
      "id": h.id, "number": h.number, "heatCount": sorted.count,
      "daytime": (h.daytime ?? e.daytime ?? s.daytime).map { $0 as Any } ?? NSNull(), "state": st,
      "resultStatus": (currentTiming == nil || finished ? h.resultStatus : nil).map { $0 as Any } ?? NSNull(), "lanes": lanes,
    ]
    if e.relayCount != nil {
      projection["teams"] = relays.filter { $0.heatId == h.id }
        .sorted { ($0.lane ?? Int.max) < ($1.lane ?? Int.max) }.map { team -> [String: Any] in
          ["id": team.id, "club": team.club, "name": team.name as Any? ?? NSNull(),
           "number": team.number as Any? ?? NSNull(), "lane": team.lane as Any? ?? NSNull(),
           "entryTime": team.entryTime as Any? ?? NSNull(),
           "swimTime": (finished ? team.swimTime : nil) as Any? ?? NSNull(),
           "status": (finished || team.status == "WDR" ? team.status : nil) as Any? ?? NSNull(),
           "places": finished && team.status == nil && over ? team.places.map(fields) : [],
           "legs": team.legs.map { leg -> [String: Any] in
             ["number": leg.number, "stroke": leg.stroke,
              "swimmer": leg.swimmerId.flatMap { heatSwimmers[$0] }.map(fields) as Any? ?? NSNull(),
              "splitTime": (finished ? leg.splitTime : nil) as Any? ?? NSNull(),
              "reactionTime": (finished ? leg.reactionTime : nil) as Any? ?? NSNull()]
           }]
        }
    }
    return projection
  }
  return [
    "event": [
      "id": e.id, "number": e.number, "name": e.name, "round": e.round, "gender": e.gender,
      "session": s.number, "date": s.date,
      "daytime": (sorted.first?.daytime ?? e.daytime ?? s.daytime).map { $0 as Any } ?? NSNull(),
      "awardsMedals": (currentTiming == nil || over) && awardsMedals(m, e),
    ], "heats": heats,
  ]
}
func eventResultVisibility(_ m: Meet, _ event: MeetEvent, heatID: String?, clock: String,
                           currentTiming: Bool) -> (heatFinished: Bool, eventOver: Bool) {
  let heatStates = sessionHeatStates(m, event.session, clock, currentTiming: currentTiming)
  return (heatID.flatMap { heatStates[$0] } == "finished",
          event.heats.allSatisfy { heatStates[$0.id] == "finished" } && eventIsOver(m, event, clock))
}

/// The open view includes every finish. Other groups use their official classification
/// or a birth-year match where the meet did not publish a classification for that year.
enum EventResultRanking {
  enum GroupKind: String { case open, published, jahrgang }
  static let open = "Offen"

  static func isOpen(_ group: String) -> Bool {
    ["offen", "offene wertung"].contains(group.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
  }

  static func birthYear(_ group: String) -> Int? {
    let name = group.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return Int(name.hasPrefix("jahrgang ") ? String(name.dropFirst("jahrgang ".count)) : name)
  }

  static func ranked(_ rows: [Projection], group: String, kind: GroupKind, isOver: Bool) -> [Projection] {
    let year = kind == .jahrgang ? birthYear(group) : nil
    func place(_ row: Projection) -> Int? {
      (row["places"] as? [Projection])?.first {
        kind == .open ? isOpen($0["group"] as? String ?? "") : $0["group"] as? String == group
      }?["place"] as? Int
    }
    let candidates = rows.filter { row in
      switch kind {
      case .open: return true
      case .published: return (row["groupKeys"] as? [String])?.contains(group) == true
      case .jahrgang: return year != nil && (row["swimmer"] as? Projection)?["jahrgang"] as? Int == year
      }
    }
    let timed = candidates.filter { $0["status"] as? String == nil && $0["swimTime"] is Int }
      .sorted { ($0["swimTime"] as? Int ?? Int.max) < ($1["swimTime"] as? Int ?? Int.max) }
    let useOfficialPlaces = isOver && timed.allSatisfy { place($0) != nil }
    var lastTime: Int?
    var timeRank = 0
    let ranked = timed.enumerated().map { index, row -> Projection in
      let time = row["swimTime"] as? Int
      if time != lastTime { timeRank = index + 1; lastTime = time }
      var result = row
      result["rank"] = (useOfficialPlaces ? place(row) : nil) ?? timeRank
      result["isOfficialRank"] = useOfficialPlaces
      return result
    }.sorted { ($0["rank"] as? Int ?? Int.max) < ($1["rank"] as? Int ?? Int.max) }
    return ranked + candidates.filter { $0["status"] is String || !($0["swimTime"] is Int) }
  }
}

private func eventTotalResults(_ m: Meet, _ id: String, _ clock: String,
                               usePublished: Bool) -> Projection? {
  guard let event = m.events.first(where: { $0.id == id }),
        let session = m.sessions.first(where: { $0.number == event.session }) else { return nil }
  let heats = sortedHeats(event)
  let heatStates = sessionHeatStates(m, session.number, clock, currentTiming: usePublished)
  let canRevealResults = usePublished || roundPrerequisitesAreFinished(m, event) { prerequisite in
    !prerequisite.heats.isEmpty
      && eventResultVisibility(m, prerequisite, heatID: nil, clock: clock, currentTiming: false).eventOver
  }
  let finished = Dictionary(heats.filter { canRevealResults && heatStates[$0.id] == "finished" }.map { ($0.id, $0) },
                            uniquingKeysWith: { first, _ in first })
  let over = canRevealResults && finished.count == heats.count && eventIsOver(m, event, clock)
  let swimmerByID = Dictionary(m.swimmers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
  let isRelay = event.relayCount != nil
  func result(_ heatID: String?, _ club: String, _ lane: Int?, _ entry: Int?, _ time: Int?,
              _ status: String?, _ reaction: Int?, _ places: [Place]) -> Projection? {
    guard let heatID, let heat = finished[heatID], time != nil || status != nil else { return nil }
    let validTime = status == nil ? time : nil
    return [
      "heatId": heatID, "heatNumber": heat.number, "club": club, "lane": lane as Any? ?? NSNull(),
      "entryTime": entry as Any? ?? NSNull(), "swimTime": validTime as Any? ?? NSNull(),
      "differenceFromEntryTime": validTime.flatMap { time in entry.map { time - $0 } } as Any? ?? NSNull(),
      "status": status as Any? ?? NSNull(), "reactionTime": reaction as Any? ?? NSNull(),
      "groupKeys": places.map(\.group),
      "places": over && validTime != nil ? places.filter { $0.place > 0 }.map(fields) : [],
      "isProvisional": !over || heat.resultStatus == "provisional", "hasDetail": false,
    ]
  }
  let individualSwims = isRelay ? [] : m.swims.filter { $0.eventId == id }
  let rows: [Projection]
  if isRelay {
    rows = (m.relays ?? []).compactMap { team in
      guard team.eventId == id, var row = result(team.heatId, team.club, team.lane, team.entryTime,
        team.swimTime, team.status, nil, team.places) else { return nil }
      row["id"] = team.id
      row["name"] = team.name as Any? ?? NSNull()
      row["number"] = team.number as Any? ?? NSNull()
      row["swimmers"] = team.legs.compactMap { $0.swimmerId.flatMap { swimmerByID[$0] }.map(fields) }
      return row
    }
  } else {
    rows = individualSwims.compactMap { swim in
      guard let swimmer = swimmerByID[swim.swimmerId],
        var row = result(swim.heatId, swim.club, swim.lane, swim.entryTime, swim.swimTime,
                         swim.status, swim.reactionTime, swim.places) else { return nil }
      row["swimmer"] = fields(swimmer)
      row["hasDetail"] = (row["swimTime"] is Int) && (startOfSwim(m, swim).map { $0 < clock } ?? false)
      return row
    }
  }
  let published = Set(rows.flatMap { $0["groupKeys"] as? [String] ?? [] })
    .filter { !EventResultRanking.isOpen($0) }
  let classifiedYears = Set(published.compactMap(EventResultRanking.birthYear))
  let visibleYears = usePublished
    ? individualSwims.compactMap { swimmerByID[$0.swimmerId]?.jahrgang }
    : rows.compactMap { ($0["swimmer"] as? Projection)?["jahrgang"] as? Int }
  let synthesized = Set(visibleYears).subtracting(classifiedYears).map { "Jahrgang \($0)" }
  let ordered = published.union(synthesized).sorted { a, b in
    switch (EventResultRanking.birthYear(a), EventResultRanking.birthYear(b)) {
    case let (x?, y?) where x != y: return x > y
    case (_?, nil): return false
    case (nil, _?): return true
    default: return a.localizedStandardCompare(b) == .orderedAscending
    }
  }
  func groupFields(_ name: String, _ kind: EventResultRanking.GroupKind) -> Projection {
    ["name": name, "kind": kind.rawValue]
  }
  return [
    "event": ["id": id, "number": event.number, "name": event.name, "round": event.round,
              "gender": event.gender, "session": session.number, "date": session.date,
              "daytime": (heats.first?.daytime ?? event.daytime ?? session.daytime) as Any? ?? NSNull(),
              "awardsMedals": over && awardsMedals(m, event), "isOver": over, "isRelay": isRelay],
    "groups": [groupFields(EventResultRanking.open, .open)] + ordered.map {
      groupFields($0, published.contains($0) ? .published : .jahrgang)
    },
    (isRelay ? "teams" : "rows"): EventResultRanking.ranked(rows, group: EventResultRanking.open, kind: .open, isOver: over),
  ]
}

func eventQuery(_ m: Meet, _ name: String, _ args: [Any]) -> Any? {
  let clock = args.last as? String ?? ""
  switch name {
  case "eventsBySession": return sessionEvents(m, clock)
  case "eventSchedule": return sessionEvents(m, clock, currentTiming: args.first as? Bool ?? false)
  case "eventTotalResults":
    // [eventId, clock] is schedule-only. The current snapshot may opt into live timing.
    guard args.count >= 2, let id = args[0] as? String, let resultsClock = args[1] as? String else { return nil }
    return eventTotalResults(m, id, resultsClock, usePublished: args.count > 2 && args[2] as? Bool == true)
  case "liveMeetSnapshot":
    let groups = sessionEvents(m, clock)
    var running: Any = NSNull()
    var next: Any = NSNull()
    var preview = [[String: Any]]()
    for g in groups {
      guard let s = g["session"] as? [String: Any], let es = g["events"] as? [[String: Any]] else {
        continue
      }
      for e in es {
        let hs = e["heats"] as? [[String: Any]] ?? []
        if running is NSNull && e["state"] as? String == "running",
          let h = hs.first(where: { $0["state"] as? String == "running" }) ?? hs.first
        {
          running = ["session": s, "event": e, "heat": h]
        }
        if next is NSNull && e["state"] as? String == "scheduled" {
          next = [
            "session": s, "event": e,
            "heat": (hs.first(where: { $0["state"] as? String == "scheduled" }) ?? hs.first).map {
              $0 as Any
            } ?? NSNull(),
          ]
        }
        if ["running", "scheduled"].contains(e["state"] as? String ?? "") && preview.count < 4 {
          preview.append(["session": s, "event": e])
        }
      }
    }
    return ["running": running, "next": next, "previewEvents": preview]
  case "searchEvents":
    let q = args.first as? String ?? ""
    return m.events.filter {
      matchWords("WK \($0.number) WK\($0.number) \($0.name) \($0.distance)m \($0.stroke)", q)
    }.sorted { $0.session == $1.session ? $0.order < $1.order : $0.session < $1.session }.map {
      fields($0)
    }
  case "eventHeats":
    return eventHeats(m, args.first as? String ?? "", clock, currentTiming: args.count > 2 ? args[1] as? Bool : nil)
  case "heatDetail":
    guard let all = eventHeats(m, args.first as? String ?? "", clock,
                               currentTiming: args.count > 3 ? args[2] as? Bool : nil),
      let hs = all["heats"] as? [[String: Any]],
      let i = hs.firstIndex(where: {
        $0["id"] as? String == (args.count > 1 ? args[1] as? String : nil)
      })
    else { return nil }
    return [
      "event": all["event"]!, "heat": hs[i],
      "prevHeat": i > 0 ? ["id": hs[i - 1]["id"]!, "number": hs[i - 1]["number"]!] : NSNull(),
      "nextHeat": i + 1 < hs.count
        ? ["id": hs[i + 1]["id"]!, "number": hs[i + 1]["number"]!] : NSNull(),
    ]
  default: return nil
  }
}
