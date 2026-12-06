import Foundation

@main struct EventTotalResultsProbe {
  static func main() {
    let day = "2026-03-01T"
    let session = Session(number: 1, date: "2026-03-01", daytime: "09:00")
    let heats = [Heat(id: "h1", number: 1, daytime: "09:00", resultStatus: "provisional"),
                 Heat(id: "h2", number: 2, daytime: "09:05", resultStatus: "official")]
    let event = MeetEvent(id: "event", number: 1, order: 1, session: 1, name: "100m Brust",
                          round: "TIM", gender: "F", stroke: "BREAST", distance: 100, daytime: nil, heats: heats)
    let relay = MeetEvent(id: "relay", number: 2, order: 2, session: 1, name: "4x100m Freistil",
                          round: "FIN", gender: "X", stroke: "FREE", distance: 400, daytime: nil,
                          heats: [Heat(id: "h3", number: 1, daytime: "09:10")], relayCount: 4)
    let swimmers = (1...6).map {
      Swimmer(id: "s\($0)", firstName: "Swimmer", lastName: "\($0)", jahrgang: $0 == 3 ? 2008 : 2009, clubs: ["Club"])
    }
    func swim(_ n: Int, heat: String, time: Int?, status: String? = nil, places: [Place] = []) -> SwimRecord {
      SwimRecord(swimmerId: "s\(n)", eventId: event.id, club: "Club", heatId: heat, lane: n,
                 status: status, entryTime: 6600, swimTime: time, reactionTime: 69, splits: [], places: places)
    }
    let records = [
      swim(1, heat: "h1", time: 6512, places: [Place(group: "Offene Wertung", place: 2), Place(group: "Jahrgang 2009", place: 1),
                                             Place(group: "U23-Wertung", place: 2)]),
      swim(2, heat: "h1", time: 6512, places: [Place(group: "Offene Wertung", place: 2), Place(group: "Jahrgang 2009", place: 1)]),
      swim(3, heat: "h2", time: 6600, places: [Place(group: "Offen", place: 1), Place(group: "U23-Wertung", place: 1)]),
      swim(4, heat: "h2", time: 6400, status: "DQ", places: [Place(group: "Offen", place: 1)]),
      swim(5, heat: "h1", time: nil, status: "DNS"),
      swim(6, heat: "h2", time: nil, status: "WDR"),
    ]
    let team = RelayRecord(id: "team", eventId: relay.id, club: "Club", name: nil, number: 1, heatId: "h3",
      lane: 2, status: nil, entryTime: 20_000, swimTime: 19_500, places: [Place(group: "Offen", place: 1)],
      legs: [RelayLeg(number: 1, swimmerId: "s1", stroke: "FREE", splitTime: 4700, reactionTime: 65)])
    let meet = Meet(summary: MeetSummary(name: "Test", city: "", course: "LCM", firstDay: session.date, lastDay: session.date),
                    clubs: [Club(name: "Club")], swimmers: swimmers, sessions: [session], events: [event, relay],
                    swims: records, relays: [team])
    func query(_ event: MeetEvent, _ clock: String, live: Bool = false, in snapshot: Meet? = nil) -> Projection {
      let args: [Any] = live ? [event.id, day + clock, true] : [event.id, day + clock]
      return eventQuery(snapshot ?? meet, "eventTotalResults", args) as! Projection
    }
    func meta(_ projection: Projection) -> Projection { projection["event"] as! Projection }
    func rows(_ projection: Projection) -> [Projection] { projection["rows"] as! [Projection] }
    func places(_ row: Projection) -> [Projection] { row["places"] as! [Projection] }
    func swimmerID(_ row: Projection) -> String? { (row["swimmer"] as? Projection)?["id"] as? String }
    func groups(_ projection: Projection) -> [Projection] { projection["groups"] as! [Projection] }
    func groupRows(_ projection: Projection, _ name: String) -> [Projection] {
      let group = groups(projection).first { $0["name"] as? String == name }!
      let kind = EventResultRanking.GroupKind(rawValue: group["kind"] as! String)!
      return EventResultRanking.ranked(rows(projection), group: name, kind: kind,
                                      isOver: meta(projection)["isOver"] as? Bool == true)
    }
    func schedule(_ clock: String) -> Projection {
      let sessions = eventQuery(meet, "eventSchedule", [false, day + clock]) as! [Projection]
      return (sessions[0]["events"] as! [Projection])[0]
    }

    precondition(rows(query(event, "08:59", live: true)).isEmpty, "Published snapshots cannot expose a future heat")
    precondition(rows(query(event, "09:03")).isEmpty, "Replay must not use the snapshot as a publication timestamp")
    precondition(rows(query(event, "09:03", live: true)).count == 3, "Published live heat should be visible")
    precondition(schedule("09:03")["hasResults"] as? Bool == false)
    let partial = query(event, "09:06")
    let partialRows = rows(partial)
    precondition(meta(partial)["isOver"] as? Bool == false && meta(partial)["awardsMedals"] as? Bool == false)
    precondition(partialRows.count == 3 && partialRows.allSatisfy {
      ($0["heatId"] as? String == "h1") && places($0).isEmpty && ($0["isProvisional"] as? Bool == true)
    })
    precondition(partialRows.compactMap { $0["rank"] as? Int } == [1, 1])
    precondition(partialRows[0]["hasDetail"] as? Bool == true && partialRows[0]["differenceFromEntryTime"] as? Int == -88)
    precondition(partialRows[2]["status"] as? String == "DNS" && partialRows[2]["hasDetail"] as? Bool == false)
    precondition(schedule("09:06")["hasResults"] as? Bool == true && schedule("09:06")["state"] as? String == "running")
    let partialGroup = groupRows(partial, "U23-Wertung")
    precondition(partialGroup.compactMap(swimmerID) == ["s1"])
    precondition(partialGroup[0]["rank"] as? Int == 1 && partialGroup[0]["isOfficialRank"] as? Bool == false)
    precondition(places(partialGroup[0]).isEmpty)

    let drillDown = resultQuery(meet, "swimDetail", ["s1", event.id, day + "09:06", false]) as! Projection
    precondition(places(drillDown).isEmpty && drillDown["awardsMedals"] as? Bool == false)
    precondition(resultQuery(meet, "swimDetail", ["s3", event.id, day + "09:06", false]) == nil)

    let replayClock = day + "09:06"
    let s1 = ["swimmerId": "s1", "eventId": event.id]
    let s2 = ["swimmerId": "s2", "eventId": event.id]
    let s3 = ["swimmerId": "s3", "eventId": event.id]
    func comparableIDs(_ args: [Any]) -> [String] {
      (resultQuery(meet, "comparableSwims", args) as! [Projection]).compactMap(swimmerID)
    }
    precondition(comparableIDs([s1, replayClock]) == ["s2", "s3"], "Legacy comparisons use start time")
    precondition(comparableIDs([s1, replayClock, "", false]) == ["s2"])
    precondition(comparableIDs([s3, replayClock, "", false]).isEmpty)
    precondition(comparableIDs([s1, replayClock, "", true]) == ["s2", "s3"])
    func compare(_ args: [Any]) -> Projection { resultQuery(meet, "compareSwims", args) as! Projection }
    precondition(compare([s1, s3, replayClock])["ok"] as? Bool == true)
    for (first, second) in [(s1, s3), (s3, s1)] {
      let guarded = compare([first, second, replayClock, false])
      precondition(guarded["reason"] as? String == "not-swum-yet" && guarded["second"] == nil)
    }
    precondition(compare([s1, s2, replayClock, false])["ok"] as? Bool == true)

    func profileStart(_ args: [Any]) -> Projection {
      let profile = scheduleQuery(meet, "swimmerSchedule", args) as! Projection
      return (profile["swims"] as! [Projection])[0]
    }
    precondition(profileStart(["s3", replayClock])["swimTime"] as? Int == 6600)
    let runningStart = profileStart(["s3", replayClock, false])
    precondition(runningStart["swimTime"] == nil && places(runningStart).isEmpty)
    precondition(profileStart(["s4", replayClock, false])["status"] == nil)
    let finishedStart = profileStart(["s1", replayClock, false])
    precondition(finishedStart["swimTime"] as? Int == 6512 && places(finishedStart).isEmpty)

    var prelim = event
    prelim.round = "PRE"
    let final = MeetEvent(id: "final", number: 3, order: 3, session: 1, name: "100m Brust Finale",
                          round: "FIN", gender: event.gender, stroke: event.stroke, distance: event.distance, daytime: nil,
                          heats: [Heat(id: "final-heat", number: 1, daytime: "09:15", resultStatus: "official")])
    let nextEvent = MeetEvent(id: "next", number: 2, order: 2, session: 1, name: relay.name,
                              round: relay.round, gender: relay.gender, stroke: relay.stroke, distance: relay.distance,
                              daytime: nil, heats: [Heat(id: "next-heat", number: 1, daytime: "09:10")])
    var qualificationMeet = meet
    qualificationMeet.events = [prelim, nextEvent, final]
    var finalSwim = records[0]
    finalSwim.eventId = final.id
    finalSwim.heatId = final.heats[0].id
    finalSwim.lane = 4
    qualificationMeet.swims.append(finalSwim)
    func finalStart(_ clock: String, replaySafe: Bool = true) -> Projection {
      let args: [Any] = replaySafe ? ["s1", day + clock, false] : ["s1", day + clock]
      let profile = scheduleQuery(qualificationMeet, "swimmerSchedule", args) as! Projection
      let finalRows = (profile["swims"] as! [Projection]).filter { $0["eventId"] as? String == final.id }
      precondition(finalRows.count == 1, "Show either a possible final or a confirmed final, not both")
      return finalRows[0]
    }
    precondition(finalStart("08:59", replaySafe: false)["lane"] as? Int == 4, "Legacy qualification uses publication")
    for clock in ["08:59", "09:06"] {
      let possible = finalStart(clock)
      precondition(possible["ifQualified"] as? Bool == true && possible["qualificationEstimate"] != nil)
      precondition(possible["heatId"] == nil && possible["heat"] == nil && possible["lane"] == nil,
                   "Replay must hide confirmed assignments until all prelim heats finish")
    }
    let confirmed = finalStart("09:10")
    precondition(confirmed["ifQualified"] as? Bool == false && confirmed["heatId"] as? String == "final-heat")
    precondition(confirmed["lane"] as? Int == 4 && confirmed["swimTime"] == nil)

    let complete = query(event, "09:10")
    precondition(meta(complete)["isOver"] as? Bool == true && meta(complete)["awardsMedals"] as? Bool == true)
    precondition(groups(complete) as? [[String: String]] == [
      ["name": "Offen", "kind": "open"], ["name": "U23-Wertung", "kind": "published"],
      ["name": "Jahrgang 2009", "kind": "published"], ["name": "Jahrgang 2008", "kind": "jahrgang"],
    ])
    let completeRows = rows(complete)
    precondition(completeRows.compactMap { $0["rank"] as? Int } == [1, 2, 2])
    precondition(completeRows.prefix(3).allSatisfy { $0["isOfficialRank"] as? Bool == true })
    precondition(completeRows.first?["swimTime"] as? Int == 6600, "Official open place must beat speed")
    precondition(completeRows.first?["isProvisional"] as? Bool == false && completeRows[1]["isProvisional"] as? Bool == true)
    precondition(completeRows.suffix(3).compactMap { $0["status"] as? String } == ["DQ", "DNS", "WDR"])
    precondition(completeRows.suffix(3).allSatisfy { !($0["swimTime"] is Int) && places($0).isEmpty })
    precondition(groupRows(complete, "Jahrgang 2009").compactMap { $0["rank"] as? Int } == [1, 1])
    var sameYearNonmember = meet
    sameYearNonmember.swimmers[2].jahrgang = 2009
    sameYearNonmember.swims[2].swimTime = 6400
    let withNonmember = query(event, "09:10", in: sameYearNonmember)
    let publishedYear = groupRows(withNonmember, "Jahrgang 2009")
    precondition(Set(publishedYear.compactMap(swimmerID)) == ["s1", "s2"], "Published groups exclude same-year nonmembers")
    precondition(publishedYear.compactMap { $0["rank"] as? Int } == [1, 1])
    precondition(meta(withNonmember)["awardsMedals"] as? Bool == true && publishedYear.allSatisfy {
      $0["isOfficialRank"] as? Bool == true
    }, "Published birth-year ranks remain eligible for medals")
    let synthesized = groupRows(complete, "Jahrgang 2008")
    precondition(synthesized.compactMap { $0["rank"] as? Int } == [1])
    precondition(synthesized[0]["isOfficialRank"] as? Bool == false)

    var mixed = meet
    for index in 0...1 { mixed.swims[index].places.removeAll { EventResultRanking.isOpen($0.group) } }
    let mixedResult = query(event, "09:10", in: mixed)
    let mixedRows = rows(mixedResult)
    precondition(meta(mixedResult)["awardsMedals"] as? Bool == true)
    precondition(mixedRows.prefix(3).compactMap(swimmerID) == ["s1", "s2", "s3"])
    precondition(mixedRows.compactMap { $0["rank"] as? Int } == [1, 1, 3])
    precondition(mixedRows.prefix(3).allSatisfy { $0["isOfficialRank"] as? Bool == false })
    let officialGroup = groupRows(mixedResult, "U23-Wertung")
    precondition(officialGroup.compactMap(swimmerID) == ["s3", "s1"])
    precondition(officialGroup.allSatisfy { $0["isOfficialRank"] as? Bool == true })
    precondition((query(relay, "09:09")["teams"] as? [Projection])?.isEmpty == true)
    let relayResult = query(relay, "09:11")
    let teamRows = relayResult["teams"] as! [Projection]
    precondition(meta(relayResult)["isRelay"] as? Bool == true && teamRows.count == 1)
    precondition(teamRows[0]["differenceFromEntryTime"] as? Int == -500 && teamRows[0]["hasDetail"] as? Bool == false)
    precondition(teamRows[0]["isOfficialRank"] as? Bool == true)
    var fasterTeam = team
    fasterTeam.id = "faster"
    fasterTeam.swimTime = 19_000
    fasterTeam.places = []
    mixed.relays = [team, fasterTeam]
    let mixedTeams = query(relay, "09:11", in: mixed)["teams"] as! [Projection]
    precondition(mixedTeams.compactMap { $0["id"] as? String } == ["faster", "team"])
    precondition(mixedTeams.compactMap { $0["rank"] as? Int } == [1, 2])
    precondition(mixedTeams.allSatisfy { $0["isOfficialRank"] as? Bool == false })
    print("Event total results: replay, partial/official ranking, groups, statuses, drill-down and relay passed")
  }
}
