import UIKit

/// Native discovery for an explicitly supplied compatible live-backend HTTPS base URL.
/// Snapshot data stays on-device and is labeled provisional.
final class LiveLibraryController: UITableViewController {
  private let onOpen: (Data, String) -> Void
  private let defaultsKey = "liveBackendBaseURL"
  private var baseURL: URL?
  private var competitions: [Competition] = []
  private var selected: Competition?
  private var etag: String?
  private var timer: Timer?
  private var loading = false

  private struct Competition: Decodable {
    let id: Int
    let name: String
    let city: String
    let country: String
    let dateFrom: String
    let dateTo: String
    let status: String
  }

  init(onOpen: @escaping (Data, String) -> Void) {
    self.onOpen = onOpen
    super.init(style: .insetGrouped)
    title = "Live-Wettkämpfe"
    baseURL = Self.validBase(UserDefaults.standard.string(forKey: defaultsKey) ?? "")
    navigationItem.rightBarButtonItem = UIBarButtonItem(
      title: "Server", style: .plain, target: self, action: #selector(editServer))
    refreshControl = UIRefreshControl()
    refreshControl?.addTarget(self, action: #selector(refreshList), for: .valueChanged)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  override func viewDidLoad() {
    super.viewDidLoad()
    tableView.register(UITableViewCell.self, forCellReuseIdentifier: "competition")
    tableView.backgroundView = UILabel()
    (tableView.backgroundView as? UILabel)?.textAlignment = .center
    (tableView.backgroundView as? UILabel)?.textColor = .secondaryLabel
    showMessage("HTTPS-Backend-Adresse eingeben")
    if baseURL != nil { loadCompetitions() }
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    if selected != nil { startRefreshTimer() }
  }
  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    stopRefreshTimer()
  }

  @objc private func editServer() {
    let alert = UIAlertController(
      title: "Live-Backend", message: "HTTPS-Basisadresse des kompatiblen Backends",
      preferredStyle: .alert)
    alert.addTextField {
      $0.placeholder = "https://example.org"
      $0.text = self.baseURL?.absoluteString
    }
    alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel))
    alert.addAction(
      UIAlertAction(title: "Verbinden", style: .default) { [weak self, weak alert] _ in
        guard let self else { return }
        guard let text = alert?.textFields?.first?.text, let url = Self.validBase(text) else {
          self.showMessage("Adresse ungültig: HTTPS ist erforderlich")
          return
        }
        self.baseURL = url
        UserDefaults.standard.set(url.absoluteString, forKey: self.defaultsKey)
        self.selected = nil
        self.stopRefreshTimer()
        self.loadCompetitions()
      })
    present(alert, animated: true)
  }

  private static func validBase(_ raw: String) -> URL? {
    guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
      url.scheme?.lowercased() == "https", url.host != nil, url.user == nil, url.password == nil
    else { return nil }
    return url
  }
  private func endpoint(_ path: String) -> URL? {
    baseURL?.appendingPathComponent("api/world-aquatics").appendingPathComponent(path)
  }

  @objc private func refreshList() { loadCompetitions() }
  private func loadCompetitions() {
    guard let url = endpoint("competitions") else {
      showMessage("HTTPS-Backend-Adresse eingeben")
      return
    }
    var request = URLRequest(url: url)
    request.timeoutInterval = 20
    URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
      DispatchQueue.main.async {
        guard let self else { return }
        self.refreshControl?.endRefreshing()
        guard error == nil, let data, let response = response as? HTTPURLResponse,
          (200..<300).contains(response.statusCode)
        else {
          self.showMessage(error?.localizedDescription ?? "Wettkämpfe konnten nicht geladen werden")
          return
        }
        do {
          self.competitions = try JSONDecoder().decode([Competition].self, from: data)
          self.tableView.backgroundView = self.competitions.isEmpty ? UILabel() : nil
          self.showMessage(self.competitions.isEmpty ? "Keine Live-Wettkämpfe verfügbar" : nil)
          self.tableView.reloadData()
        } catch { self.showMessage("Ungültige Antwort vom Live-Backend") }
      }
    }.resume()
  }
  private func showMessage(_ text: String?) { (tableView.backgroundView as? UILabel)?.text = text }

  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
    competitions.count
  }
  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath)
    -> UITableViewCell
  {
    let item = competitions[indexPath.row]
    let cell = tableView.dequeueReusableCell(withIdentifier: "competition", for: indexPath)
    var content = cell.defaultContentConfiguration()
    content.text = item.name
    content.secondaryText =
      "\(item.city), \(item.country) · \(item.dateFrom)–\(item.dateTo) · \(item.status)"
    cell.contentConfiguration = content
    cell.accessoryType = .disclosureIndicator
    return cell
  }
  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    selected = competitions[indexPath.row]
    etag = nil
    fetchSnapshot(force: true)
    startRefreshTimer()
  }
  private func startRefreshTimer() {
    stopRefreshTimer()
    guard isViewLoaded, view.window != nil, selected != nil else { return }
    timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
      self?.fetchSnapshot(force: false)
    }
  }
  private func stopRefreshTimer() {
    timer?.invalidate()
    timer = nil
  }
  private func fetchSnapshot(force: Bool) {
    guard !loading, let item = selected, var url = endpoint(String(item.id)) else { return }
    if force { url.append(queryItems: [URLQueryItem(name: "refresh", value: "1")]) }
    var request = URLRequest(url: url)
    request.timeoutInterval = 30
    if !force, let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
    loading = true
    URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
      DispatchQueue.main.async {
        guard let self else { return }
        self.loading = false
        guard error == nil, let response = response as? HTTPURLResponse else {
          self.presentError(error?.localizedDescription ?? "Live-Update fehlgeschlagen")
          return
        }
        if response.statusCode == 304 { return }
        guard (200..<300).contains(response.statusCode), let data else {
          self.presentError(
            "Live-Snapshot konnte nicht geladen werden (HTTP \(response.statusCode))")
          return
        }
        self.etag = response.value(forHTTPHeaderField: "ETag")
        self.onOpen(data, "VORLÄUFIG · \(item.name)")
      }
    }.resume()
  }
  private func presentError(_ message: String) {
    guard presentedViewController == nil else { return }
    let alert = UIAlertController(title: "Live-Update", message: message, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "OK", style: .default))
    present(alert, animated: true)
  }
}
