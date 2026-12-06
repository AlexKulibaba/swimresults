import Foundation

@main
struct Probe {
  static func main() async throws {
    let page = URL(string: "https://meet.example/2026/sub/index.html")!
    let html = #"""
      <A HREF='entries.lxf'>Entries</a>
      <a href=../result.LEF>Result</a>
      <button data-download="/files/ergebnisse.lxf?year=2026&amp;day=1">Download</button>
      <script>const file = "https:\/\/files.example\/2026\/meet.lxf";</script>
      <a href="plain.lef">LENEX</a>
      <a href="../result.LEF#fragment">Duplicate</a>
      <a href="//files.example/other.lef">Another LENEX</a>
      <a href="file:///tmp/bad.lxf">Reject</a>
      <a href="ftp://meet.example/bad.lxf">Reject</a>
      <a href="javascript:bad.lxf">Reject</a>
      <a href="http://meet.example/bad.lxf">Reject</a>
      <a href="https://alice:secret@meet.example/bad.lxf">Reject</a>
      <a href="https://localhost/bad.lxf">Reject</a>
      <a href="ranking.json">Not a LENEX file</a>
      <a title="Ignore href='fake.lef'">No href</a>
      <!-- <a href="comment.lef">Ignore</a> -->
      """#
    let links = MeetURLImporter.discoverLinks(in: html, pageURL: page).map(\.absoluteString)
    precondition(links == [
      "https://meet.example/files/ergebnisse.lxf?year=2026&day=1",
      "https://meet.example/2026/result.LEF",
      "https://files.example/2026/meet.lxf",
      "https://meet.example/2026/sub/plain.lef",
      "https://files.example/other.lef",
      "https://meet.example/2026/sub/entries.lxf",
    ], "Unexpected candidate order: \(links)")

    for value in ["swimresults://s#payload", "https://meet.example/s#payload"] {
      let url = URL(string: value)!
      guard case .share(let routed) = try MeetURLImporter.route(url), routed == url else {
        preconditionFailure("Share links must not be fetched")
      }
    }
    let wrapped = URL(string: "swimresults://import?url=https%3A%2F%2Fmeet.example%2Ffile.lxf%3Fa%3D1%26b%3D2")!
    guard case .remote(let target) = try MeetURLImporter.route(wrapped) else { preconditionFailure() }
    precondition(target.absoluteString == "https://meet.example/file.lxf?a=1&b=2")
    let invalid = URL(string: "swimresults://import?url=file%3A%2F%2F%2Ftmp%2Ffile.lxf")!
    precondition((try? MeetURLImporter.route(invalid)) == nil)
    let file = URL(fileURLWithPath: "/tmp/MEET.LXF")
    guard case .file(let picked) = try MeetURLImporter.route(file), file == picked else { preconditionFailure() }

    let importer = MeetURLImporter()
    for host in ["10.1.2.3", "172.31.0.1", "192.168.0.1", "127.0.0.1", "127.1", "169.254.9.9",
                 "0.0.0.0", "100.64.0.1", "224.0.0.1", "240.0.0.1", "[::1]", "[::]", "[fc00::1]",
                 "[fe80::1]", "[ff02::1]", "[::ffff:192.168.0.1]", "[::ffff:a9fe:909]",
                 "device.local.", "test.INTERNAL", "test.localhost", "localhost", "printer"] {
      let url = URL(string: "https://\(host)/blocked.lef")!
      precondition((try? MeetURLImporter.route(url)) == nil, "Routed blocked host \(host)")
      precondition(MeetURLImporter.discoverLinks(in: "<a href='\(url.absoluteString)'>Blocked</a>", pageURL: page).isEmpty,
                   "Discovered blocked host \(host)")
      do {
        _ = try await importer.download(from: url)
        preconditionFailure("Fetched blocked host \(host)")
      } catch MeetURLImporter.ImportError.invalidURL {}
    }
    for host in ["8.8.8.8", "[2606:4700:4700::1111]"] {
      let url = URL(string: "https://\(host)/public.lef")!
      guard case .remote = try MeetURLImporter.route(url) else { preconditionFailure("Rejected public IP") }
    }

    let data = Data("<LENEX><MEETS><MEET name='Probe'><SESSIONS><SESSION date='2026-01-01'/></SESSIONS></MEET></MEETS></LENEX>".utf8)
    let engine = try MeetEngine(data: data)
    let id = UUID().uuidString
    let defaults = UserDefaults(suiteName: id)!
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(id)
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: directory)
    }
    let library = MeetLibrary(directory: directory, defaults: defaults)
    _ = try library.save(.init(data: data, engine: engine, sourceURL: target))
    precondition(library.meetSourceURL == target)
    let restored = try MeetLibrary(directory: directory, defaults: defaults).restore()
    precondition(restored?.meet.summary.name == "Probe")
    try library.refresh(data)
    precondition(library.meetSourceURL == target)
    let stoppedRefresh = Task.detached {
      withUnsafeCurrentTask { $0?.cancel() }
      try library.refresh(Data("stale revision".utf8))
    }
    do {
      try await stoppedRefresh.value
      preconditionFailure("Cancelled live refresh must not overwrite the saved meet")
    } catch is CancellationError {}
    let afterCancellation = try library.restore()
    precondition(afterCancellation?.meet.summary.name == "Probe")
    precondition((try? library.open(Data("invalid".utf8))) == nil)
    precondition(library.meetSourceURL == target)
    _ = try library.open(data)
    precondition(library.meetSourceURL == nil)
    _ = try library.save(.init(data: data, engine: engine, sourceURL: target))
    try library.remove()
    precondition(library.meetSourceURL == nil)
    print("Meet URL discovery, routing and source persistence passed.")

    let loopback = URL(string: CommandLine.arguments[1])!
    let source = loopback.appendingPathComponent("final/ergebnis.lef")
    let pageSource = loopback.appendingPathComponent("meet")
    do {
      _ = try await importer.download(from: source)
      preconditionFailure("Loopback must be opt-in")
    } catch MeetURLImporter.ImportError.invalidURL {}
    let direct = try await importer.download(from: source, allowLoopback: true)
    var namedSource = URLComponents(url: source, resolvingAgainstBaseURL: true)!
    namedSource.host = "localhost"
    let named = try await importer.download(from: namedSource.url!, allowLoopback: true)
    let discovered = try await importer.download(from: pageSource, allowLoopback: true)
    precondition(direct.sourceURL == source && discovered.sourceURL == pageSource)
    precondition(direct.engine.meet.summary.name == "Loopback" && direct.data == discovered.data && direct.data == named.data)
    for path in ["too-large.lef", "too-large-stream.lef"] {
      do {
        _ = try await importer.download(from: loopback.appendingPathComponent(path), allowLoopback: true)
        preconditionFailure("Oversized responses must be rejected: \(path)")
      } catch MeetURLImporter.ImportError.tooLarge {}
    }
    do {
      _ = try await importer.download(from: loopback.appendingPathComponent("invalid.lef"), allowLoopback: true)
      preconditionFailure("Invalid meet bytes must be rejected")
    } catch CocoaError.fileReadCorruptFile {}
    for path in ["off-device.lef", "private-redirect.lef"] {
      do {
        _ = try await importer.download(from: loopback.appendingPathComponent(path), allowLoopback: true)
        preconditionFailure("Redirect must be rejected: \(path)")
      } catch MeetURLImporter.ImportError.invalidResponse {}
    }
    print("Loopback download, redirected webpage discovery, size limit and validation passed.")
  }
}
