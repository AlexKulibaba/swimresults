import Foundation

/// Like device/meetLibrary.ts: validate before replacing the one locally retained meet.
struct MeetLibrary {
  private let file: URL
  init(
    directory: URL = FileManager.default.urls(
      for: .applicationSupportDirectory, in: .userDomainMask)[0]
  ) {
    file = directory.appendingPathComponent("SwimResults", isDirectory: true)
      .appendingPathComponent("meet-file")
  }
  func restore() throws -> MeetEngine? {
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    return try MeetEngine(data: Data(contentsOf: file))
  }
  func open(_ data: Data) throws -> MeetEngine {
    let engine = try MeetEngine(data: data)
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: file, options: .atomic)
    return engine
  }
  func remove() throws {
    if FileManager.default.fileExists(atPath: file.path) {
      try FileManager.default.removeItem(at: file)
    }
  }
}
