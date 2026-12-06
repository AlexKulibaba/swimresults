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
  /// ETag of a snapshot just opened from the live list, so live updates don't fetch it again.
  private var openedETag: String?
  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    // Opening a meet from the live list pops back here while the meet is being presented;
    // only leaving the meet ends its live updates.
    guard presentedViewController == nil || presentedViewController?.isBeingDismissed == true
    else { return }
    updates?.stop()
    updates = nil
  }
  @objc private func pauseUpdates() { updates?.stop() }
  @objc private func startUpdates() { updates?.start() }
  override func viewDidLoad() {
    super.viewDidLoad()
    title = "SwimResults"
    navigationController?.navigationBar.prefersLargeTitles = true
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
  private func load(_ operation: @escaping () throws -> MeetEngine?) {
    tableView.isUserInteractionEnabled = false
    let spinner = UIActivityIndicatorView(style: .medium)
    spinner.startAnimating()
    navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
    io.async {
      let result = Result { try operation() }
      DispatchQueue.main.async {
        self.tableView.isUserInteractionEnabled = true
        self.navigationItem.rightBarButtonItem = nil
        switch result {
        case .success(let engine):
          self.current = engine
          self.tableView.reloadData()
          if let engine { self.display(engine) }
        case .failure(let error): self.showError(error)
        }
      }
    }
  }
  private func display(_ engine: MeetEngine) {
    guard let navigationController else { return }
    navigationController.popToRootViewController(animated: false)
    updates?.stop()
    updates = nil
    let viewer = MeetTabBarController(engine: engine)
    let etag = openedETag
    openedETag = nil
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
  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
    current == nil ? 2 : 3
  }
  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath)
    -> UITableViewCell
  {
    let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
    cell.textLabel?.text =
      [
        "Import a meet file", "Live competitions",
        current?.summary["name"] as? String ?? "Current meet",
      ][indexPath.row]
    if indexPath.row == 0 {
      cell.detailTextLabel?.text = "LENEX (.lef, .lxf) or World Aquatics JSON"
    }
    cell.accessoryType = .disclosureIndicator
    return cell
  }
  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    switch indexPath.row {
    case 0:
      let picker = UIDocumentPickerViewController(
        forOpeningContentTypes: [.json]
          + ["lef", "lxf"].compactMap { UTType(filenameExtension: $0) }, asCopy: true)
      picker.delegate = self
      present(picker, animated: true)
    case 1:
      let live = LiveLibraryController { [weak self] data, etag in
        guard let self else { return }
        self.openedETag = etag
        self.load { try self.library.open(data) }
      }
      navigationController?.pushViewController(live, animated: true)
    default: if let current { display(current) }
    }
  }
  override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
    indexPath.row == 2
  }
  override func tableView(
    _ tableView: UITableView, commit style: UITableViewCell.EditingStyle,
    forRowAt indexPath: IndexPath
  ) {
    guard style == .delete else { return }
    do {
      try library.remove()
      current = nil
      tableView.reloadData()
    } catch { showError(error) }
  }
  private func showError(_ error: Error) {
    let alert = UIAlertController(
      title: "Unable to open meet", message: error.localizedDescription, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "OK", style: .default))
    (navigationController?.topViewController ?? self).present(alert, animated: true)
  }
}
