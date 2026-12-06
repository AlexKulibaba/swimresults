import UIKit
import UniformTypeIdentifiers

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool { true }

  func application(
    _ application: UIApplication,
    configurationForConnecting session: UISceneSession,
    options: UIScene.ConnectionOptions
  ) -> UISceneConfiguration {
    let configuration = UISceneConfiguration(name: "Default Configuration", sessionRole: session.role)
    configuration.delegateClass = SceneDelegate.self
    return configuration
  }
}

final class MeetLibraryViewController: UITableViewController, UIDocumentPickerDelegate {
  private let library = MeetLibrary()
  private let io = DispatchQueue(label: "org.swimresults.import", qos: .userInitiated)
  private var current: MeetEngine?
  private var attemptedRestore = false
  private var updates: LiveUpdates?
  private var isLoading = false
  private var pendingURLs: [URL] = []
  private lazy var importButton: UIBarButtonItem = {
    let item = UIBarButtonItem(systemItem: .add, menu: UIMenu(children: [
      UIAction(title: "Datei wählen (.lxf, .lef, .json)", image: UIImage(systemName: "doc")) { [weak self] _ in
        self?.chooseFile()
      },
      UIAction(title: "Link / Webseite importieren …", image: UIImage(systemName: "link")) { [weak self] _ in
        self?.showURLImport()
      },
    ]))
    item.accessibilityLabel = "Wettkampf importieren"
    item.accessibilityIdentifier = "library-import"
    return item
  }()

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    refreshCards()
    // Opening a meet from the live list pops back here while the meet is being presented;
    // only leaving the meet ends its live updates.
    guard presentedViewController == nil || presentedViewController?.isBeingDismissed == true
    else { return }
    updates?.stop()
    updates = nil
  }
  @objc private func pauseUpdates() { updates?.stop() }
  @objc private func startUpdates() { if !isLoading { updates?.start() } }
  @objc private func refreshCards() { tableView.reloadData() }

  override func viewDidLoad() {
    super.viewDidLoad()
    title = "Mediathek"
    navigationController?.navigationBar.prefersLargeTitles = true
    navigationItem.rightBarButtonItem = importButton
    tableView.backgroundColor = DS.Color.canvas
    tableView.separatorStyle = .none
    tableView.rowHeight = UITableView.automaticDimension
    tableView.estimatedRowHeight = 100
    NotificationCenter.default.addObserver(
      self, selector: #selector(refreshCards), name: UIApplication.significantTimeChangeNotification,
      object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(pauseUpdates), name: UIApplication.willResignActiveNotification,
      object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(startUpdates), name: UIApplication.didBecomeActiveNotification,
      object: nil)
  }
  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !attemptedRestore else { return }
    attemptedRestore = true
    load(restoring: true) { try self.library.restore() }
  }
  private func setLoading(_ loading: Bool) {
    isLoading = loading
    tableView.isUserInteractionEnabled = !loading
    if loading {
      let spinner = UIActivityIndicatorView(style: .medium)
      spinner.startAnimating()
      navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
    } else {
      navigationItem.rightBarButtonItem = importButton
    }
  }

  private func load(
    etag: String? = nil, restoring: Bool = false, _ operation: @escaping () throws -> MeetEngine?
  ) {
    guard !isLoading else { return }
    pauseUpdates()
    setLoading(true)
    io.async {
      let result = Result { try operation() }
      DispatchQueue.main.async { self.finishLoad(result, etag: etag, restoring: restoring) }
    }
  }

  private func finishLoad(_ result: Result<MeetEngine?, Error>, etag: String? = nil, restoring: Bool = false) {
    func finished() {
      setLoading(false)
      openPendingURL()
    }
    switch result {
    case .success(let engine):
      current = engine
      refreshCards()
      if let engine, !restoring || pendingURLs.isEmpty {
        display(engine, etag: etag, completion: finished)
      } else {
        finished()
      }
    case .failure(let error):
      setLoading(false)
      if UIApplication.shared.applicationState == .active { startUpdates() }
      if pendingURLs.isEmpty { showError(error, title: "Wettkampf konnte nicht geöffnet werden") }
      openPendingURL()
    }
  }

  private func display(_ engine: MeetEngine, etag: String? = nil, sharedSwimmerKey: String? = nil,
                       completion: (() -> Void)? = nil) {
    guard let navigationController else {
      completion?()
      return
    }
    updates?.stop()
    updates = nil
    if navigationController.presentedViewController != nil {
      navigationController.dismiss(animated: false) {
        self.display(engine, etag: etag, sharedSwimmerKey: sharedSwimmerKey, completion: completion)
      }
      return
    }
    navigationController.popToRootViewController(animated: false)
    let viewer = MeetTabBarController(engine: engine, sourceURL: library.meetSourceURL)
    if let sharedSwimmerKey { viewer.showSharedStarts(swimmerKey: sharedSwimmerKey) }
    if let id = engine.competitionID,
      let base = URL(string: UserDefaults.standard.string(forKey: "liveBackendBaseURL") ?? ""),
      isAllowedLiveBackend(base)
    {
      let library = self.library
      updates = LiveUpdates(
        endpoint: base.appendingPathComponent("api/world-aquatics/\(id)"), etag: etag,
        decode: { data in
          let candidate = try MeetEngine(data: data)
          try library.refresh(data)
          return candidate
        },
        apply: { [weak viewer] candidate in
          engine.adopt(candidate)
          viewer?.refreshSnapshot()
        },
        onState: { [weak viewer] state in viewer?.setLiveState(state) })
      viewer.setLiveState(.connecting)
      updates?.start()
    }
    navigationController.present(viewer, animated: true, completion: completion)
  }
  func openIncomingURL(_ url: URL) {
    pendingURLs.append(url)
    openPendingURL()
  }

  private func openPendingURL() {
    guard attemptedRestore, !isLoading, !pendingURLs.isEmpty else { return }
    let presenter = visiblePresenter
    if let transition = presenter.transitionCoordinator,
      transition.animate(alongsideTransition: nil, completion: { [weak self] _ in self?.openPendingURL() })
    { return }

    let url = pendingURLs.removeFirst()
    do {
      switch try MeetURLImporter.route(url) {
      case .share(let url): handleShareLink(url: url)
      case .file(let url):
        load {
          let scoped = url.startAccessingSecurityScopedResource()
          defer { if scoped { url.stopAccessingSecurityScopedResource() } }
          let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
          guard values.isRegularFile == true, let size = values.fileSize else {
            throw CocoaError(.fileReadUnknown)
          }
          guard size <= MeetURLImporter.byteLimit else { throw MeetURLImporter.ImportError.tooLarge }
          let file = try FileHandle(forReadingFrom: url)
          defer { try? file.close() }
          let data = try file.read(upToCount: MeetURLImporter.byteLimit + 1) ?? Data()
          guard data.count <= MeetURLImporter.byteLimit else { throw MeetURLImporter.ImportError.tooLarge }
          return try self.library.open(data)
        }
      case .remote(let url):
        pauseUpdates()
        setLoading(true)
        Task(priority: .userInitiated) {
          finishLoad(await Self.importRemote(url, into: library))
        }
      }
    } catch {
      showError(error, title: "Wettkampf konnte nicht geöffnet werden")
    }
  }

  private nonisolated static func importRemote(_ url: URL, into library: MeetLibrary) async
    -> sending Result<MeetEngine?, Error>
  {
    do {
      let download = try await MeetURLImporter().download(from: url)
      return .success(try library.save(download))
    } catch {
      return .failure(error)
    }
  }

  func handleShareLink(url: URL) {
    let payload: SharePayloadV1
    do {
      payload = try ShareLinkCodec.decode(url: url)
    } catch {
      showError(error, title: "Geteilte Starts")
      return
    }

    let defaults = UserDefaults.standard
    let followed = defaults.stringArray(forKey: "swimmers") ?? []
    if !followed.contains(payload.k) { defaults.set(followed + [payload.k], forKey: "swimmers") }

    let source = payload.u.flatMap { URL(string: $0) }
    if let current, current.query("findSwimmer", [payload.k]) != nil,
      payload.wa == nil || payload.wa == current.competitionID,
      (source != nil && source == library.meetSourceURL) || payload.wa != nil
      || (source == nil && payload.m == current.meet.summary.name)
    {
      setLoading(true)
      displaySharedMeet(current, payload: payload)
      return
    }

    let liveEndpoint: URL?
    if let id = payload.wa, let base = URL(string: defaults.string(forKey: "liveBackendBaseURL") ?? ""),
      isAllowedLiveBackend(base) {
      liveEndpoint = base.appendingPathComponent("api/world-aquatics/\(id)")
    } else {
      liveEndpoint = nil
    }
    guard source != nil || liveEndpoint != nil else {
      showShareSnapshot(payload)
      return
    }

    pauseUpdates()
    setLoading(true)
    Task(priority: .userInitiated) {
      if let engine = await Self.importSharedMeet(source: source, liveEndpoint: liveEndpoint,
                                                  payload: payload, into: library) {
        current = engine
        refreshCards()
        displaySharedMeet(engine, payload: payload)
      } else {
        setLoading(false)
        if UIApplication.shared.applicationState == .active { startUpdates() }
        showShareSnapshot(payload)
      }
    }
  }

  private nonisolated static func importSharedMeet(source: URL?, liveEndpoint: URL?, payload: SharePayloadV1,
                                                   into library: MeetLibrary) async -> sending MeetEngine? {
    for url in [source, liveEndpoint].compactMap({ $0 }) {
      // Download parses the candidate in memory. Do not persist it until it matches the share.
      guard let download = try? await MeetURLImporter().download(from: url),
        payload.wa == nil || download.engine.competitionID == payload.wa,
        download.engine.query("findSwimmer", [payload.k]) != nil
      else { continue }
      if let engine = try? library.save(download) { return engine }
    }
    return nil
  }

  private func displaySharedMeet(_ engine: MeetEngine, payload: SharePayloadV1) {
    display(engine, sharedSwimmerKey: payload.k) {
      self.setLoading(false)
      self.openPendingURL()
    }
  }

  private func showShareSnapshot(_ payload: SharePayloadV1) {
    let presenter = visiblePresenter
    if let transition = presenter.transitionCoordinator,
      transition.animate(alongsideTransition: nil, completion: { [weak self] _ in
        self?.showShareSnapshot(payload)
      }) { return }
    if presenter is UIAlertController {
      presenter.dismiss(animated: false) { self.showShareSnapshot(payload) }
      return
    }
    presenter.present(ShareStartsSheetController(payload: payload, snapshot: true), animated: true) {
      self.openPendingURL()
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    if let url = urls.first { openIncomingURL(url) }
  }

  private func chooseFile() {
    guard !isLoading else { return }
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: [.json, UTType(importedAs: "org.swimresults.lenex"),
        UTType(importedAs: "org.swimresults.lenex-archive")], asCopy: true)
    picker.delegate = self
    present(picker, animated: true)
  }

  private func showURLImport() {
    guard !isLoading else { return }
    let alert = UIAlertController(title: "Link / Webseite importieren", message: "Füge einen Link zu einer Wettkampfdatei oder Webseite ein.", preferredStyle: .alert)
    alert.addTextField { field in
      field.placeholder = "https://…"
      field.keyboardType = .URL
      field.autocapitalizationType = .none
      field.autocorrectionType = .no
      field.accessibilityIdentifier = "library-import-url"
    }
    alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel))
    alert.addAction(UIAlertAction(title: "Importieren", style: .default) { [weak self, weak alert] _ in
      self?.importURLText(alert?.textFields?.first?.text)
    })
    let pasteboard = UIPasteboard.general
    if pasteboard.hasURLs || pasteboard.hasStrings {
      alert.addAction(UIAlertAction(title: "Aus Zwischenablage importieren", style: .default) { [weak self] _ in
        self?.importURLText(pasteboard.url?.absoluteString ?? pasteboard.string)
      })
    }
    present(alert, animated: true)
  }

  private func importURLText(_ value: String?) {
    // Let the input alert dismiss before handling the new route or showing an error.
    DispatchQueue.main.async {
      guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines),
        let url = URL(string: text), !url.isFileURL
      else {
        self.showError(MeetURLImporter.ImportError.invalidURL, title: "Ungültiger Link")
        return
      }
      self.openIncomingURL(url)
    }
  }

  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 2 }

  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath)
    -> UITableViewCell
  {
    if indexPath.row == 1 {
      let cell = cardCell([DS.label("Live-Wettkämpfe", style: .headline)], opens: true)
      cell.accessibilityIdentifier = "library-live"
      cell.accessibilityLabel = "Live-Wettkämpfe"
      return cell
    }
    guard let summary = current?.meet.summary else {
      let link = UIButton(type: .system, primaryAction: UIAction(title: "Link / Webseite importieren …") { [weak self] _ in
        self?.showURLImport()
      })
      link.contentHorizontalAlignment = .leading
      link.titleLabel?.adjustsFontForContentSizeCategory = true
      link.titleLabel?.numberOfLines = 0
      link.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
      return cardCell([
        DS.label("Noch kein Wettkampf", style: .headline),
        DS.label("Importiere per Link oder wähle über + eine Datei (.lxf, .lef, .json).",
                 style: .subheadline, color: DS.Color.inkSecondary),
        link,
      ], opens: false)
    }

    let title = summary.name.isEmpty ? "Wettkampf" : summary.name
    let dates = DisplayFormat.libraryDates(firstDay: summary.firstDay, lastDay: summary.lastDay)
    let course = ["SCM": "25m", "LCM": "50m"][summary.course]
    var content: [UIView] = [DS.label(title, style: .title3, weight: .semibold)]
    var spoken = [title]
    for detail in [summary.city, dates?.text ?? ""] where !detail.isEmpty {
      content.append(DS.label(detail, style: .subheadline, color: DS.Color.inkSecondary))
      spoken.append(detail)
    }
    var badges: [UIView] = []
    if let course {
      badges.append(DS.badge(course, tone: .blue))
      spoken.append(course == "25m" ? "25 Meter" : "50 Meter")
    }
    if dates?.isRunning == true {
      badges.append(DS.badge("● Läuft", tone: .amber))
      spoken.append("Läuft")
    }
    if !badges.isEmpty {
      let row = DS.stack(badges, axis: .horizontal, spacing: 6, alignment: .center)
      content.append(DS.stack([row], alignment: .leading))
    }
    let cell = cardCell(content, opens: true)
    cell.accessibilityIdentifier = "library-meet"
    cell.accessibilityLabel = spoken.joined(separator: ", ")
    cell.accessibilityCustomActions = [
      UIAccessibilityCustomAction(name: "Teilen") { [weak self] _ in
        self?.shareMeet() ?? false
      },
      UIAccessibilityCustomAction(name: "Löschen") { [weak self] _ in
        self?.deleteMeet() ?? false
      },
    ]
    return cell
  }

  private func cardCell(_ content: [UIView], opens: Bool) -> UITableViewCell {
    let cell = UITableViewCell()
    cell.backgroundColor = .clear
    let card = DS.card()
    card.isLayoutMarginsRelativeArrangement = true
    card.directionalLayoutMargins = .init(top: 14, leading: 16, bottom: 14, trailing: 16)
    let details = DS.stack(content, spacing: 5)
    details.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    if opens {
      let chevron = UIImageView(image: UIImage(systemName: "chevron.forward",
        withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote, scale: .small)))
      chevron.tintColor = DS.Color.inkMuted
      chevron.adjustsImageSizeForAccessibilityContentSizeCategory = true
      chevron.setContentHuggingPriority(.required, for: .horizontal)
      chevron.setContentCompressionResistancePriority(.required, for: .horizontal)
      card.addArrangedSubview(DS.stack([details, chevron], axis: .horizontal, spacing: 12, alignment: .center))
      cell.isAccessibilityElement = true
      cell.accessibilityTraits = .button
    } else {
      card.addArrangedSubview(details)
      cell.selectionStyle = .none
      cell.isAccessibilityElement = false
    }
    cell.contentView.addSubview(card)
    card.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      card.leadingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.leadingAnchor),
      card.trailingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.trailingAnchor),
      card.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 5),
      card.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -5),
    ])
    return cell
  }

  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    guard !isLoading else { return }
    if indexPath.row == 0 {
      if let current { display(current) }
    } else {
      let live = LiveLibraryController { [weak self] data, etag in
        guard let self else { return }
        self.load(etag: etag) { try self.library.open(data) }
      }
      navigationController?.pushViewController(live, animated: true)
    }
  }

  override func tableView(
    _ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
  ) -> UISwipeActionsConfiguration? {
    guard indexPath.row == 0, current != nil, !isLoading else { return nil }
    let delete = UIContextualAction(style: .destructive, title: "Löschen") { [weak self] _, _, done in
      done(self?.deleteMeet() ?? false)
    }
    delete.image = UIImage(systemName: "trash")
    let share = UIContextualAction(style: .normal, title: "Teilen") { [weak self] _, _, done in
      done(self?.shareMeet() ?? false)
    }
    share.image = UIImage(systemName: "square.and.arrow.up")
    share.backgroundColor = .systemBlue
    let actions = UISwipeActionsConfiguration(actions: [delete, share])
    actions.performsFirstActionWithFullSwipe = false
    return actions
  }

  private func deleteMeet() -> Bool {
    guard current != nil, !isLoading else { return false }
    pauseUpdates()
    do {
      try library.remove()
      current = nil
      refreshCards()
      UIAccessibility.post(notification: .layoutChanged, argument: nil)
      return true
    } catch {
      showError(error, title: "Wettkampf konnte nicht gelöscht werden")
      return false
    }
  }

  private func shareMeet() -> Bool {
    guard let format = current?.sourceFormat, !isLoading else { return false }
    setLoading(true)
    io.async {
      let result = Result { try self.library.makeExportCopy(format: format) }
      DispatchQueue.main.async {
        self.setLoading(false)
        switch result {
        case .success(let export):
          let sheet = UIActivityViewController(activityItems: [export], applicationActivities: nil)
          sheet.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: export.deletingLastPathComponent())
          }
          if let popover = sheet.popoverPresentationController {
            popover.sourceView = self.tableView
            popover.sourceRect = self.tableView.rectForRow(at: IndexPath(row: 0, section: 0))
          }
          self.present(sheet, animated: true)
        case .failure(let error): self.showError(error, title: "Wettkampf konnte nicht geteilt werden")
        }
        self.openPendingURL()
      }
    }
    return true
  }

  private var visiblePresenter: UIViewController {
    var presenter: UIViewController = navigationController ?? self
    while let presented = presenter.presentedViewController { presenter = presented }
    return presenter
  }

  private func showError(_ error: Error, title: String) {
    showMessage(title: title, message: error.localizedDescription)
  }

  private func showMessage(title: String, message: String) {
    let presenter = visiblePresenter
    if let transition = presenter.transitionCoordinator,
      transition.animate(alongsideTransition: nil, completion: { [weak self] _ in
        self?.showMessage(title: title, message: message)
      }) { return }
    if presenter is UIAlertController {
      presenter.dismiss(animated: false) { self.showMessage(title: title, message: message) }
      return
    }
    let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
      DispatchQueue.main.async { self?.openPendingURL() }
    })
    presenter.present(alert, animated: true)
  }
}
