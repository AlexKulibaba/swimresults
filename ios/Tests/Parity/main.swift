import Foundation

// Compare semantic JSON, not serializer output (e.g. Swift Codable omits absent optionals).
func normalized(_ value: Any) -> NSObject {
  if let dict = value as? [String: Any] {
    return dict.compactMapValues { $0 is NSNull ? nil : normalized($0) } as NSDictionary
  }
  if let array = value as? [Any] { return array.map(normalized) as NSArray }
  return value as? NSObject ?? NSNull()
}
let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let fixtures = try JSONSerialization.jsonObject(with: data) as! [[String: Any]]
var failed = 0
var passed = 0
for fixture in fixtures {
  let file = fixture["file"] as! String
  let engine = try MeetEngine(data: Data(contentsOf: URL(fileURLWithPath: file)))
  func compare(_ label: String, _ actual: Any?, _ expected: Any?) {
    if normalized(actual ?? NSNull()).isEqual(normalized(expected ?? NSNull())) {
      passed += 1
    } else {
      failed += 1
      print("Mismatch: \(file) \(label)")
      if ProcessInfo.processInfo.environment["PARITY_DUMP"] != nil {
        for (key, value) in [("actual", actual), ("expected", expected)] {
          try? JSONSerialization.data(
            withJSONObject: normalized(value ?? NSNull()),
            options: [.sortedKeys, .fragmentsAllowed]
          ).write(to: URL(fileURLWithPath: "/tmp/swim-diff-\(failed)-\(key).json"))
        }
      }
    }
  }
  compare("import", fields(engine.meet), fixture["meet"])
  for query in fixture["queries"] as! [[String: Any]] {
    let name = query["name"] as! String
    let args = query["args"] as! [Any]
    compare("\(name) \(args)", engine.query(name, args), query["value"])
  }
}
print("\(passed) passed, \(failed) mismatched")
exit(failed == 0 ? 0 : 1)
