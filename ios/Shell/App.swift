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
  private lazy var importButton: UIBarButtonItem = {
    let item = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(importMeet))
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
  @objc private func startUpdates() { updates?.start() }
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
    load { try self.library.restore() }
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

  private func load(etag: String? = nil, _ operation: @escaping () throws -> MeetEngine?) {
    guard !isLoading else { return }
    setLoading(true)
    io.async {
      let result = Result { try operation() }
      DispatchQueue.main.async {
        self.setLoading(false)
        switch result {
        case .success(let engine):
          self.current = engine
          self.refreshCards()
          if let engine { self.display(engine, etag: etag) }
        case .failure(let error): self.showError(error, title: "Wettkampf konnte nicht geöffnet werden")
        }
      }
    }
  }
  private func display(_ engine: MeetEngine, etag: String? = nil) {
    guard let navigationController else { return }
    navigationController.popToRootViewController(animated: false)
    updates?.stop()
    updates = nil
    let viewer = MeetTabBarController(engine: engine)
    if let id = engine.competitionID,
      let base = URL(string: UserDefaults.standard.string(forKey: "liveBackendBaseURL") ?? ""),
      isAllowedLiveBackend(base)
    {
      let library = self.library
      updates = LiveUpdates(
        endpoint: base.appendingPathComponent("api/world-aquatics/\(id)"), etag: etag,
        decode: { try library.open($0) },
        apply: { [weak viewer] candidate in
          engine.adopt(candidate)
          viewer?.refreshSnapshot()
        },
        onState: { [weak viewer] state in viewer?.setLiveState(state) })
      viewer.setLiveState(.connecting)
      updates?.start()
    }
    navigationController.present(viewer, animated: true)
  }
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL])
  {
    guard let url = urls.first else { return }
    load { try self.library.open(Data(contentsOf: url)) }
  }
  @objc private func importMeet() {
    guard !isLoading else { return }
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: [.json]
        + ["lef", "lxf"].compactMap { UTType(filenameExtension: $0) }, asCopy: true)
    picker.delegate = self
    present(picker, animated: true)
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
      return cardCell([
        DS.label("Noch kein Wettkampf", style: .headline),
        DS.label("Tippe auf +, um eine LENEX-Datei (.lef, .lxf) oder eine World-Aquatics-JSON-Datei zu importieren.",
                 style: .subheadline, color: DS.Color.inkSecondary),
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
      }
    }
    return true
  }

  private func showError(_ error: Error, title: String) {
    let alert = UIAlertController(
      title: title, message: error.localizedDescription, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "OK", style: .default))
    (navigationController?.topViewController ?? self).present(alert, animated: true)
  }
}
