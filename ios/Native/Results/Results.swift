import Foundation

func resultQuery(_ m: Meet, _ name: String, _ args: [Any]) -> Any? {
  func string(_ i: Int) -> String? { i < args.count ? args[i] as? String : nil }
  func clock(_ i: Int) -> String? { string(i) }
  func ref(_ i: Int) -> (String, String)? {
    guard i < args.count, let d = args[i] as? [String: Any], let s = d["swimmerId"] as? String,
      let e = d["eventId"] as? String
    else { return nil }
    return (s, e)
  }
  // As in swimDetail, an optional Bool opts into finished-heat visibility:
  // false uses replay timing, true also accepts published live results.
  let currentTiming = args.count > 3 ? args[3] as? Bool : nil
  var heatStatesBySession: [Int: [String: String]] = [:]
  func visible(_ swim: SwimRecord, _ event: MeetEvent, _ clock: String) -> Bool {
    guard let start = startOfSwim(m, swim), start < clock else { return false }
    guard let currentTiming else { return true }
    guard let heatID = swim.heatId else { return false }
    if heatStatesBySession[event.session] == nil {
      heatStatesBySession[event.session] = sessionHeatStates(m, event.session, clock, currentTiming: currentTiming)
    }
    return heatStatesBySession[event.session]?[heatID] == "finished"
  }
  switch name {
  case "comparableSwims":
    guard let r = ref(0), let c = clock(1) else { return [] }
    guard let event = m.events.first(where: { $0.id == r.1 }) else { return [] }
    if currentTiming != nil {
      guard let source = m.swims.first(where: { $0.swimmerId == r.0 && $0.eventId == r.1 }),
        visible(source, event, c) else { return [] }
    }
    let query = string(2)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return m.swims.filter { !($0.swimmerId == r.0 && $0.eventId == r.1) }.compactMap {
      other -> [String: Any]? in
      guard let e = m.events.first(where: { $0.id == other.eventId }), e.stroke == event.stroke,
        e.distance == event.distance,
        visible(other, e, c), other.status == nil,
        let time = other.swimTime,
        let swimmer = m.swimmers.first(where: { $0.id == other.swimmerId }),
        query.isEmpty || matchWords("\(swimmer.firstName) \(swimmer.lastName)", query)
      else { return nil }
      return [
        "swimmer": fields(swimmer), "eventId": e.id, "eventNumber": e.number, "eventName": e.name,
        "round": e.round, "swimTime": time,
      ]
    }.sorted { ($0["swimTime"] as? Int ?? 0) < ($1["swimTime"] as? Int ?? 0) }
  case "compareSwims":
    guard let a = ref(0), let b = ref(1), let c = clock(2) else { return nil }
    guard let ea = m.events.first(where: { $0.id == a.1 }),
      let eb = m.events.first(where: { $0.id == b.1 }), ea.stroke == eb.stroke,
      ea.distance == eb.distance
    else { return ["ok": false, "reason": "different-stroke-or-distance"] }
    guard let x = m.swims.first(where: { $0.swimmerId == a.0 && $0.eventId == a.1 }),
      let y = m.swims.first(where: { $0.swimmerId == b.0 && $0.eventId == b.1 }),
      visible(x, ea, c), visible(y, eb, c)
    else { return ["ok": false, "reason": "not-swum-yet"] }
    guard x.status == nil, y.status == nil, let xt = x.swimTime, let yt = y.swimTime else {
      return ["ok": false, "reason": "no-valid-time"]
    }
    func measured(_ swim: SwimRecord, _ event: MeetEvent, _ time: Int) -> [Int: Int] {
      Dictionary(
        swim.splits.filter { $0.distance < event.distance }.map { ($0.distance, $0.time) } + [
          (event.distance, time)
        ], uniquingKeysWith: { _, latest in latest })
    }
    let mx = measured(x, ea, xt)
    let my = measured(y, eb, yt)
    let gaps = mx.keys.sorted().compactMap { d -> [String: Int]? in
      guard let f = mx[d], let s = my[d] else { return nil }
      return ["distance": d, "first": f, "second": s, "gap": s - f]
    }
    return [
      "ok": true,
      "first": [
        "swimmer": fields(m.swimmers.first(where: { $0.id == a.0 })!), "eventId": ea.id,
        "eventNumber": ea.number, "eventName": ea.name, "round": ea.round, "swimTime": xt,
      ],
      "second": [
        "swimmer": fields(m.swimmers.first(where: { $0.id == b.0 })!), "eventId": eb.id,
        "eventNumber": eb.number, "eventName": eb.name, "round": eb.round, "swimTime": yt,
      ], "difference": yt - xt, "splits": gaps,
    ]
  case "swimDetail":
    guard let s = string(0), let e = string(1), let c = clock(2),
      let swimmer = m.swimmers.first(where: { $0.id == s }),
      let event = m.events.first(where: { $0.id == e }),
      let swim = m.swims.first(where: { $0.swimmerId == s && $0.eventId == e }),
      let start = startOfSwim(m, swim), start < c
    else { return nil }
    let visibility = currentTiming.map {
      eventResultVisibility(m, event, heatID: swim.heatId, clock: c, currentTiming: $0)
    }
    if visibility?.heatFinished == false { return nil }
    let valid = swim.status == nil
    let prelimEvent = event.round == "FIN" ? prelimOf(m, event) : nil
    let prelim = prelimEvent.flatMap { pe in
      m.swims.first(where: { $0.swimmerId == s && $0.eventId == pe.id })
    }
    let entry = event.round == "FIN" ? prelim?.entryTime : swim.entryTime
    let pt = prelim?.status == nil ? prelim?.swimTime : nil
    let segments: [[String: Any]] =
      valid && swim.swimTime != nil
      ? (swim.splits.filter { $0.distance < event.distance }.sorted { $0.distance < $1.distance }
        + (swim.swimTime.map { [Split(distance: event.distance, time: $0)] } ?? [])).enumerated()
        .map { i, split in
          let prev =
            i > 0
            ? swim.splits.filter { $0.distance < event.distance }.sorted {
              $0.distance < $1.distance
            }[i - 1] : nil
          return [
            "from": prev?.distance ?? 0, "to": split.distance, "cumulative": split.time,
            "segment": split.time - (prev?.time ?? 0),
          ]
        } : []
    return [
      "swimmer": fields(swimmer), "eventNumber": event.number, "eventName": event.name,
      "round": event.round, "status": swim.status as Any? ?? NSNull(),
      "swimTime": valid ? (swim.swimTime as Any? ?? NSNull()) : NSNull(), "official": true,
      "places": valid && (visibility?.eventOver ?? eventIsOver(m, event, c)) ? swim.places.map(fields) : [],
      "awardsMedals": (visibility?.eventOver ?? true) && awardsMedals(m, event), "entryTime": entry as Any? ?? NSNull(),
      "differenceFromEntryTime": (valid ? swim.swimTime.flatMap { t in entry.map { t - $0 } } : nil)
        as Any? ?? NSNull(), "entryRank": entryRank(m, swim) as Any? ?? NSNull(),
      "prelimTime": pt as Any? ?? NSNull(),
      "differenceFromPrelim": (valid ? swim.swimTime.flatMap { t in pt.map { t - $0 } } : nil)
        as Any? ?? NSNull(), "reactionTime": swim.reactionTime as Any? ?? NSNull(),
      "splits": segments,
    ]
  default: return nil
  }
}
