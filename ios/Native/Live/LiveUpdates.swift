import Foundation

/// Live backends must use HTTPS. Debug builds also accept plain http on this machine, so the
/// Simulator can follow a local replay (`scripts/wa-replay-upstream.mjs`) without a tunnel.
func isAllowedLiveBackend(_ url: URL) -> Bool {
  guard let host = url.host, url.user == nil, url.password == nil else { return false }
  if url.scheme?.lowercased() == "https" { return true }
  #if DEBUG
    return url.scheme?.lowercased() == "http" && ["localhost", "127.0.0.1"].contains(host)
  #else
    return false
  #endif
}

/// The backend announces revisions via SSE. Fetch full snapshots conditionally; a network
/// failure leaves the last validated local version intact and marks it stale until a fetch
/// succeeds again. Cancellation closes the stream.
@MainActor final class LiveUpdates {
  enum State: Equatable {
    case connecting
    /// Connected; the shown snapshot is current.
    case live
    /// Showing the last snapshot confirmed at that moment (nil: none confirmed this session).
    case stale(Date?)
  }

  private var task: Task<Void, Never>?
  private let endpoint: URL
  private let decode: @Sendable (Data) throws -> MeetEngine
  private let apply: (MeetEngine) -> Void
  private let onState: (State) -> Void
  private var etag: String?
  private var confirmed: Date?
  private(set) var state = State.connecting {
    didSet { if state != oldValue { onState(state) } }
  }

  /// `decode` runs off the main actor; `apply` adopts the decoded meet on it.
  init(
    endpoint: URL, etag: String? = nil,
    decode: @escaping @Sendable (Data) throws -> MeetEngine,
    apply: @escaping (MeetEngine) -> Void, onState: @escaping (State) -> Void
  ) {
    self.endpoint = endpoint
    self.etag = etag
    self.decode = decode
    self.apply = apply
    self.onState = onState
  }

  func start() {
    stop()
    task = Task { [weak self] in
      var failures = 0
      while !Task.isCancelled {
        guard let self else { return }
        do {
          // Catch up first: after a reconnect this delivers any correction missed while offline.
          try await refresh()
          failures = 0
          var req = URLRequest(url: endpoint.appendingPathComponent("stream"))
          req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
          // The backend pings every 25 s; a silent minute means the connection is gone.
          req.timeoutInterval = 60
          let (stream, response) = try await URLSession.shared.bytes(for: req)
          guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
          }
          var update = false
          for try await line in stream.lines {
            try Task.checkCancellation()
            // Any line, heartbeats included, confirms nothing was missed so far.
            confirmed = Date()
            if line.hasPrefix("event:") {
              update = line.dropFirst(6).trimmingCharacters(in: .whitespaces) == "update"
            } else if update && line.hasPrefix("data:") {
              try await refresh()
              update = false
            }
          }
          throw URLError(.networkConnectionLost)
        } catch {
          if Task.isCancelled { return }
          state = .stale(confirmed)
          failures += 1
        }
        let delay = min(30, 1 << min(failures, 5))
        try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
      }
    }
  }

  private func refresh() async throws {
    var req = URLRequest(url: endpoint)
    req.setValue(etag, forHTTPHeaderField: "If-None-Match")
    let (data, response) = try await URLSession.shared.data(for: req)
    try Task.checkCancellation()
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    if http.statusCode == 200 {
      let decode = self.decode
      let worker = Task.detached { try decode(data) }
      let engine = try await withTaskCancellationHandler {
        try await worker.value
      } onCancel: {
        worker.cancel()
      }
      try Task.checkCancellation()
      apply(engine)
      etag = http.value(forHTTPHeaderField: "ETag")
    } else if http.statusCode != 304 {
      throw URLError(.badServerResponse)
    }
    confirmed = Date()
    state = .live
  }

  func stop() {
    task?.cancel()
    task = nil
  }
}
