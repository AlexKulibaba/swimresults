import Foundation

// File-independent meet model. Times use integer hundredths; clocks are local ISO strings.
struct MeetSummary: Codable { var name, city, course, firstDay, lastDay: String }
struct Swimmer: Codable {
  var id, firstName, lastName: String
  var jahrgang: Int?
  var clubs: [String]
  var license: String?
}
struct Club: Codable { var name: String }
struct Session: Codable {
  var number: Int
  var date: String
  var daytime: String?
}
struct Heat: Codable {
  var id: String
  var number: Int
  var daytime: String?
  /// "official" or "provisional" once live timing has published the heat; nil otherwise.
  var resultStatus: String? = nil
}
struct MeetEvent: Codable {
  var id: String
  var number, order, session: Int
  var name, round, gender, stroke: String
  var distance: Int
  var daytime: String?
  var heats: [Heat]
  var relayCount: Int? = nil
}
struct Split: Codable { var distance, time: Int }
struct Place: Codable {
  var group: String
  var place: Int
}
struct SwimRecord: Codable {
  var swimmerId, eventId, club: String
  var heatId: String?
  var lane: Int?
  var status: String?
  var entryTime, swimTime, reactionTime: Int?
  var splits: [Split]
  var places: [Place]
}
struct RelayLeg: Codable {
  var number: Int
  var swimmerId: String?
  var stroke: String
  var splitTime, reactionTime: Int?
}
struct RelayRecord: Codable {
  var id, eventId, club: String
  var name: String?
  var number: Int?
  var heatId: String?
  var lane: Int?
  var status: String?
  var entryTime, swimTime: Int?
  var places: [Place]
  var legs: [RelayLeg]
}
func relayLegStroke(_ stroke: String, _ number: Int) -> String {
  let medley = ["BACK", "BREAST", "FLY", "FREE"]
  return stroke == "MEDLEY" && (1...medley.count).contains(number) ? medley[number - 1] : stroke
}
struct Meet: Codable {
  var summary: MeetSummary
  var clubs: [Club]
  var swimmers: [Swimmer]
  var sessions: [Session]
  var events: [MeetEvent]
  var swims: [SwimRecord]
  var relays: [RelayRecord]? = nil
}
func fields<T: Encodable>(_ value: T) -> [String: Any] {
  (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(value))) as? [String: Any] ?? [:]
}
