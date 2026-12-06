import Foundation

private func timeKey(_ date: String, _ daytime: String?) -> String {
  "\(date)T\(daytime ?? "00:00")"
}
private func sortedHeats(_ event: MeetEvent) -> [Heat] {
  event.heats.sorted { $0.number < $1.number }
}
private func states(_ m: Meet, _ number: Int, _ clock: String) -> [String: String] {
  guard let s = m.sessions.first(where: { $0.number == number }) else { return [:] }
  let es = m.events.filter { $0.session == number }.sorted {
    $0.order == $1.order ? $0.number < $1.number : $0.order < $1.order
  }
  let flat = es.flatMap { e in
    sortedHeats(e).map { ($0, timeKey(s.date, $0.daytime ?? e.daytime ?? s.daytime)) }
  }
  var out = [String: String]()
  for i in flat.indices {
    let start = flat[i].1
    let next = flat.dropFirst(i + 1).first { $0.1 > start }?.1
    // Published live results finish a heat even if the schedule says the next one hasn't started.
    out[flat[i].0.id] =
      flat[i].0.resultStatus != nil
      ? "finished"
      : clock < start
      ? "scheduled"
      : ((next != nil && clock < next!) || (next == nil && clock == start) ? "running" : "finished")
  }
  return out
}
private func sessionEvents(_ m: Meet, _ clock: String) -> [[String: Any]] {
  let result = Set(
    m.swims.filter {
      $0.heatId != nil && ($0.swimTime != nil || ($0.status != nil && $0.status != "WDR"))
    }.compactMap { $0.heatId })
  let relayResult = Set((m.relays ?? []).filter {
    $0.swimTime != nil || ($0.status != nil && $0.status != "WDR")
  }.compactMap(\.heatId))
  return m.sessions.sorted { $0.date == $1.date ? $0.number < $1.number : $0.date < $1.date }.map {
    s in
    let heatStates = states(m, s.number, clock)
    let events = m.events.filter { $0.session == s.number }.sorted {
      $0.order == $1.order ? $0.number < $1.number : $0.order < $1.order
    }.map { e -> [String: Any] in
      let hs = sortedHeats(e).map { h -> [String: Any] in
        [
          "id": h.id, "number": h.number, "daytime": h.daytime.map { $0 as Any } ?? NSNull(),
          "state": heatStates[h.id] ?? "scheduled",
          "resultStatus": h.resultStatus.map { $0 as Any } ?? NSNull(),
        ]
      }
      let f = hs.filter { ($0["state"] as? String) == "finished" }.count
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
        "hasResults": st == "finished"
          && hs.contains {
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
private func eventHeats(_ m: Meet, _ id: String, _ clock: String) -> [String: Any]? {
  guard let e = m.events.first(where: { $0.id == id }),
    let s = m.sessions.first(where: { $0.number == e.session })
  else { return nil }
  let sorted = sortedHeats(e)
  let state = states(m, s.number, clock)
  let over = eventIsOver(m, e, clock)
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
      "resultStatus": h.resultStatus.map { $0 as Any } ?? NSNull(), "lanes": lanes,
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
      "awardsMedals": awardsMedals(m, e),
    ], "heats": heats,
  ]
}
func eventQuery(_ m: Meet, _ name: String, _ args: [Any]) -> Any? {
  let clock = args.last as? String ?? ""
  switch name {
  case "eventsBySession": return sessionEvents(m, clock)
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
  case "eventHeats": return eventHeats(m, args.first as? String ?? "", clock)
  case "heatDetail":
    guard let all = eventHeats(m, args.first as? String ?? "", clock),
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
