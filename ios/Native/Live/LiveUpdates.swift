import Foundation

/// The backend announces revisions via SSE. Fetch full snapshots conditionally; a network
/// failure leaves the last validated local version intact. Cancellation closes the stream.
@MainActor final class LiveUpdates {
  private var task: Task<Void, Never>?
  private let endpoint: URL
  private let apply: (Data) throws -> Void
  private var etag: String?
  init(endpoint: URL, apply: @escaping (Data) throws -> Void) {
    self.endpoint = endpoint
    self.apply = apply
  }
  func start() {
    stop()
    task = Task { [weak self] in
      guard let self else { return }
      while !Task.isCancelled {
        do {
          try await refresh()
          var req = URLRequest(url: endpoint.appendingPathComponent("stream"))
          req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
          let (stream, response) = try await URLSession.shared.bytes(for: req)
          guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
          }
          var update = false
          for try await line in stream.lines {
            try Task.checkCancellation()
            if line.hasPrefix("event:") {
              update = line.dropFirst(6).trimmingCharacters(in: .whitespaces) == "update"
            } else if update && line.hasPrefix("data:") {
              try await refresh()
              update = false
            }
          }
        } catch { if Task.isCancelled { return } }
        try? await Task.sleep(nanoseconds: 5_000_000_000)
      }
    }
  }
  private func refresh() async throws {
    var req = URLRequest(url: endpoint)
    req.setValue(etag, forHTTPHeaderField: "If-None-Match")
    let (data, response) = try await URLSession.shared.data(for: req)
    try Task.checkCancellation()
    guard let http = response as? HTTPURLResponse, http.statusCode != 304 else { return }
    guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
    try apply(data)
    etag = http.value(forHTTPHeaderField: "ETag")
  }
  func stop() {
    task?.cancel()
    task = nil
  }
}
