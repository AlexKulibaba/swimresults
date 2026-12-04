import Foundation

/// The immutable, file-independent meet is shared by the native projections.
final class MeetEngine {
  private(set) var meet: Meet
  private(set) var competitionID: Int?
  func adopt(_ snapshot: MeetEngine) {
    meet = snapshot.meet
    competitionID = snapshot.competitionID
  }
  var summary: [String: Any] { fields(meet.summary) }
  init(data: Data) throws {
    if data.starts(with: [0x50, 0x4b]) {
      meet = try parseLENEX(extractLEF(data))
    } else if data.drop(while: { [9, 10, 13, 32].contains($0) }).first == 123 {
      meet = try parseAquatics(data)
      competitionID =
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["competitionId"] as? Int
    } else {
      meet = try parseLENEX(data)
    }
  }
  func query(_ name: String, _ args: [Any]) -> Any? {
    eventQuery(meet, name, args) ?? scheduleQuery(meet, name, args) ?? resultQuery(meet, name, args)
  }
}
