import Foundation

enum DisplayFormat {
  static func relayName(_ team: [String: Any]) -> String {
    if let name = team["name"] as? String { return name }
    let club = team["club"] as? String ?? ""
    return (team["number"] as? Int).map { "\(club) · Staffel \($0)" } ?? club
  }

  static func relayLeg(_ leg: [String: Any]) -> String {
    let number = leg["number"] as? Int ?? 0
    let swimmer = leg["swimmer"] as? [String: Any]
    let name = swimmer.map { "\($0["firstName"] ?? "") \($0["lastName"] ?? "")" } ?? "Nicht angegeben"
    let stroke = leg["stroke"] as? String ?? ""
    let strokes = ["BACK": "Rücken", "BREAST": "Brust", "FLY": "Schmetterling", "FREE": "Freistil"]
    let split = (leg["splitTime"] as? Int).map { time($0) }
    let rt = (leg["reactionTime"] as? Int).map { "\(number == 1 ? "RT" : "Wechsel") \(seconds($0))" }
    return ["\(number). \(name)", strokes[stroke] ?? stroke, split, rt].compactMap { $0 }.joined(separator: " · ")
  }

  static func libraryDates(firstDay: String, lastDay: String, now: Date = Date(),
                           timeZone: TimeZone = .current) -> (text: String, isRunning: Bool)? {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let parser = DateFormatter()
    parser.locale = Locale(identifier: "en_US_POSIX")
    parser.calendar = calendar
    parser.timeZone = timeZone
    parser.dateFormat = "yyyy-MM-dd"
    guard let first = parser.date(from: firstDay), parser.string(from: first) == firstDay,
          let last = parser.date(from: lastDay), parser.string(from: last) == lastDay,
          first <= last else { return nil }

    let formatter = DateIntervalFormatter()
    formatter.locale = Locale(identifier: "de_DE")
    formatter.calendar = calendar
    formatter.timeZone = timeZone
    formatter.dateTemplate = "dMMMy"
    let today = calendar.startOfDay(for: now)
    return (formatter.string(from: first, to: last), (first...last).contains(today))
  }

  static func normalizeGender(_ text: String) -> String {
    var result = text
    let replacements = [(#"\bweiblich\b|\bweibl\."#, "w"), (#"\bmännlich\b|\bmännl\."#, "m")]
    for (pattern, replacement) in replacements {
      result = result.replacingOccurrences(of: pattern, with: replacement,
        options: [.regularExpression, .caseInsensitive])
    }
    return result
  }

  static func cleanEventName(_ name: String) -> String {
    let normalized = normalizeGender(name)
    return normalized.replacingOccurrences(of: #"\s*\((Vorlauf|Finale|Zeitlauf|Halbfinale)\)\s*$"#,
      with: "", options: [.regularExpression, .caseInsensitive])
  }

  static func extractFinalLabel(eventName: String, round: String) -> String? {
    if let match = eventName.range(of: #"\b([A-F]-Finale)\b"#, options: [.regularExpression, .caseInsensitive]) {
      return String(eventName[match])
    }
    return round == "FIN" ? "Finale" : nil
  }

  static func roundName(_ round: String) -> String {
    ["PRE": "Vorlauf", "FIN": "Finale", "SEM": "Halbfinale", "TIM": "Zeitlauf"][round] ?? round
  }

  static func heatStateName(_ state: String) -> String {
    ["scheduled": "Geplant", "running": "Läuft", "finished": "Beendet"][state] ?? state
  }

  static func statusDisplay(_ code: String?) -> String? {
    guard let code else { return nil }
    return code == "DSQ" ? "DQ" : code
  }

  static func time(_ ticks: Int?) -> String {
    guard let ticks else { return "--:--,--" }
    return String(format: "%02d:%02d,%02d", ticks / 6000, ticks / 100 % 60, ticks % 100)
  }

  static func seconds(_ ticks: Int) -> String {
    let sign = ticks < 0 ? "−" : ""
    let fraction = String(format: "%02d", abs(ticks % 100))
    return "\(sign)\(abs(ticks / 100)),\(fraction) s"
  }

  static func delta(_ ticks: Int?, status: String?) -> (text: String, isFaster: Bool, isSlower: Bool)? {
    guard status == nil, let ticks else { return nil }
    let text = (ticks < 0 ? "−" : "+") + seconds(abs(ticks))
    return (text, ticks < 0, ticks > 0)
  }
}
