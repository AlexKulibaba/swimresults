import Foundation

enum DisplayFormat {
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

  static func seconds(_ ticks: Int) -> String { String(format: "%d,%02d s", ticks / 100, ticks % 100) }

  static func delta(_ ticks: Int?, status: String?) -> (text: String, isFaster: Bool, isSlower: Bool)? {
    guard status == nil, let ticks else { return nil }
    let text = (ticks < 0 ? "−" : "+") + seconds(abs(ticks))
    return (text, ticks < 0, ticks > 0)
  }
}
