import Foundation

/// Like device/meetLibrary.ts: validate before replacing the one locally retained meet.
struct MeetLibrary {
  private let file: URL
  private let defaults: UserDefaults
  private let writeLock = NSLock()
  private static let meetSourceURLKey = "meetSourceURL"

  var meetSourceURL: URL? {
    defaults.string(forKey: Self.meetSourceURLKey).flatMap { URL(string: $0) }
  }

  init(
    directory: URL = FileManager.default.urls(
      for: .applicationSupportDirectory, in: .userDomainMask)[0],
    defaults: UserDefaults = .standard
  ) {
    self.defaults = defaults
    file = directory.appendingPathComponent("SwimResults", isDirectory: true)
      .appendingPathComponent("meet-file")
  }
  func restore() throws -> MeetEngine? {
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    return try MeetEngine(data: Data(contentsOf: file))
  }
  func open(_ data: Data) throws -> MeetEngine {
    let engine = try MeetEngine(data: data)
    try saveImport(data, sourceURL: nil)
    return engine
  }
  func save(_ download: MeetURLImporter.Download) throws -> MeetEngine {
    try saveImport(download.data, sourceURL: download.sourceURL)
    return download.engine
  }
  private func saveImport(_ data: Data, sourceURL: URL?) throws {
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try refresh(data)
    defaults.set(sourceURL?.absoluteString, forKey: Self.meetSourceURLKey)
  }
  /// A validated live revision still belongs to the same import and retains its source URL.
  func refresh(_ data: Data) throws {
    try writeLock.withLock {
      // A stopped live refresh must not overwrite an import that acquired the lock first.
      try Task.checkCancellation()
      try data.write(to: file, options: .atomic)
    }
  }
  /// Stage an independent copy so the share sheet never exposes the library's stored file.
  func makeExportCopy(format: MeetEngine.SourceFormat) throws -> URL {
    let fm = FileManager.default
    let directory = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let export = directory.appendingPathComponent("Wettkampf").appendingPathExtension(format.rawValue)
    try fm.createDirectory(at: directory, withIntermediateDirectories: false)
    do {
      try fm.copyItem(at: file, to: export)
      return export
    } catch {
      try? fm.removeItem(at: directory)
      throw error
    }
  }
  func remove() throws {
    try writeLock.withLock {
      if FileManager.default.fileExists(atPath: file.path) {
        try FileManager.default.removeItem(at: file)
      }
      defaults.removeObject(forKey: Self.meetSourceURLKey)
    }
  }
}
