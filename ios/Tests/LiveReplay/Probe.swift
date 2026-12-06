import Foundation

// Exercise the app's actual SSE/conditional-fetch and snapshot decoder, without UIKit.
@main struct Probe {
  @MainActor static func main() async throws {
    let base = URL(string: CommandLine.arguments[1])!.appendingPathComponent("api/world-aquatics")
    let (list, _) = try await URLSession.shared.data(from: base.appendingPathComponent("competitions"))
    let rows = try JSONSerialization.jsonObject(with: list) as? [[String: Any]]
    precondition(rows?.contains { $0["id"] as? Int == 5052 && $0["name"] as? String == "Replay Championships" } == true)
    var stages: [String] = []
    var selected: String?
    let client = LiveUpdates(endpoint: base.appendingPathComponent("5052"), decode: { try MeetEngine(data: $0) }, apply: { engine in
      let heat = engine.meet.events[0].heats[0]
      if let selected { precondition(selected == heat.id) } else { selected = heat.id }
      let stage = heat.resultStatus ?? "start-list"
      stages.append(stage)
      print("\(Date().ISO8601Format()) native applied \(stage)")
    }, onState: { _ in })
    client.start()
    for _ in 0..<900 {
      if stages == ["start-list", "provisional", "official"] { client.stop(); return }
      try await Task.sleep(nanoseconds: 100_000_000)
    }
    fatalError("Expected three revisions, got \(stages)")
  }
}
