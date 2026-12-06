import UIKit

private typealias Fields = [String: Any]
private struct Row {
  var title: String
  var detail: String
  var action: (() -> Void)?
}
private class RowsController: UITableViewController {
  var rows: [Row] = [] { didSet { tableView.reloadData() } }
  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
    rows.count
  }
  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath)
    -> UITableViewCell
  {
    let row = rows[indexPath.row]
    let cell =
      tableView.dequeueReusableCell(withIdentifier: "row")
      ?? UITableViewCell(style: .subtitle, reuseIdentifier: "row")
    var config = cell.defaultContentConfiguration()
    config.text = row.title
    config.secondaryText = row.detail
    cell.contentConfiguration = config
    cell.accessoryType = row.action == nil ? .none : .disclosureIndicator
    cell.selectionStyle = row.action == nil ? .none : .default
    return cell
  }
  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    rows[indexPath.row].action?()
  }
}

private enum MeetTab: Int, CaseIterable {
  case myStarts, following, schedule, search

  var title: String {
    switch self {
    case .myStarts: return "Meine Starts"
    case .following: return "Gefolgt"
    case .schedule: return "Zeitplan"
    case .search: return "Suche"
    }
  }

  var symbol: String {
    switch self {
    case .myStarts: return "person.crop.circle.badge.checkmark"
    case .following: return "bookmark"
    case .schedule: return "list.bullet"
    case .search: return "magnifyingglass"
    }
  }
}

final class MeetTabBarController: UITabBarController, UINavigationControllerDelegate {
  private let engine: MeetEngine
  fileprivate let sourceURL: URL?
  /// Live connection line shown above every screen of a live meet; nil for meet files.
  private var prompt: String?
  private var pages: [MeetViewController] = []
  fileprivate private(set) var replayDate: Date?
  private let formatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
    return formatter
  }()

  fileprivate var clock: String { formatter.string(from: replayDate ?? Date()) }

  init(engine: MeetEngine, sourceURL: URL?) {
    self.engine = engine
    self.sourceURL = sourceURL
    super.init(nibName: nil, bundle: nil)
    modalPresentationStyle = .fullScreen
    applyTheme()
    pages = MeetTab.allCases.map { MeetViewController(engine: engine, tab: $0, tabs: self) }
    viewControllers = pages.map { page in
      let navigation = UINavigationController(rootViewController: page)
      navigation.delegate = self
      navigation.tabBarItem = UITabBarItem(
        title: page.section.title, image: UIImage(systemName: page.section.symbol),
        tag: page.section.rawValue)
      return navigation
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  func setLiveState(_ state: LiveUpdates.State) {
    switch state {
    case .connecting: prompt = "Live · verbinde …"
    case .live: prompt = "Live · Ergebnisse vorläufig bis offiziell"
    case .stale(let since):
      let time = since.map { DateFormatter.localizedString(from: $0, dateStyle: .none, timeStyle: .short) }
      prompt = "Offline · " + (time.map { "Stand \($0)" } ?? "letzter bekannter Stand")
    }
    for case let navigation as UINavigationController in viewControllers ?? [] {
      for controller in navigation.viewControllers { controller.navigationItem.prompt = prompt }
    }
  }

  func navigationController(
    _ navigationController: UINavigationController, willShow viewController: UIViewController,
    animated: Bool
  ) {
    viewController.navigationItem.prompt = prompt
  }

  func refreshSnapshot() {
    for page in pages { page.refreshSnapshot() }
  }

  func showSharedStarts(swimmerKey: String) {
    // The following feed deliberately excludes the user's own starts.
    let isMe = UserDefaults.standard.string(forKey: "me") == swimmerKey
    let tab = isMe ? MeetTab.myStarts : MeetTab.following
    if !isMe, let swimmer = engine.query("findSwimmer", [swimmerKey]) as? [String: Any],
      let id = swimmer["id"] as? String {
      pages[tab.rawValue].focusFollowedSwimmer(id: id)
    }
    selectedIndex = tab.rawValue
  }

  fileprivate func showSearch() { selectedIndex = MeetTab.search.rawValue }

  fileprivate func toggleTheme() {
    let current = UserDefaults.standard.string(forKey: "meetTheme") ?? "system"
    let next = current == "system" ? "dark" : (current == "dark" ? "light" : "system")
    UserDefaults.standard.set(next, forKey: "meetTheme")
    applyTheme()
  }

  private func applyTheme() {
    switch UserDefaults.standard.string(forKey: "meetTheme") {
    case "dark": overrideUserInterfaceStyle = .dark
    case "light": overrideUserInterfaceStyle = .light
    default: overrideUserInterfaceStyle = .unspecified
    }
  }

  fileprivate func toggleReplay() {
    if replayDate != nil {
      setReplayDate(nil)
    } else {
      let first = engine.meet.sessions.sorted {
        ($0.date, $0.daytime ?? "") < ($1.date, $1.daytime ?? "")
      }.first
      let start = (first?.date ?? engine.meet.summary.firstDay) + "T" + (first?.daytime ?? "08:00")
      setReplayDate(formatter.date(from: String(start.prefix(16))) ?? Date())
    }
  }

  fileprivate func setReplayDate(_ date: Date?) {
    replayDate = date
    for page in pages { page.refreshReplay() }
  }
}

private final class MeetViewController: UITableViewController, UISearchResultsUpdating, UISearchBarDelegate {
  private let engine: MeetEngine
  let section: MeetTab
  private weak var tabs: MeetTabBarController?
  private let searchPage = MeetSearchPage()
  private let search = UISearchController(searchResultsController: nil)
  private let clockPicker = UIDatePicker()
  private var replayControls: UIStackView?
  private let headerStack = UIStackView()
  private let startsView = MeetStartsView()
  private let schedulePage = MeetSchedulePage()
  private var hasStartsPage: Bool { section == .myStarts || section == .following }
  private var replayButton: UIBarButtonItem?
  private var tick: Timer?
  func refreshSnapshot() {
    if isViewLoaded { reloadRows() }
    for vc in navigationController?.viewControllers ?? [] {
      if let profile = vc as? ProfileViewController { profile.refresh() }
      (vc as? TotalResultsViewController)?.refresh()
    }
    (navigationController?.topViewController as? HeatDetailController)?.refresh()
    (navigationController?.topViewController as? HeatsOverviewController)?.refresh()
  }
  func refreshReplay() {
    guard isViewLoaded else { return }
    updateReplayControls()
    reloadRows()
    for vc in navigationController?.viewControllers ?? [] {
      if let profile = vc as? ProfileViewController { profile.refresh() }
      (vc as? TotalResultsViewController)?.refresh()
    }
    (navigationController?.topViewController as? HeatDetailController)?.refresh()
    (navigationController?.topViewController as? HeatsOverviewController)?.refresh()
  }
  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    reloadRows()
    tick?.invalidate()
    tick = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
      if let self, section != .search, tabs?.replayDate == nil { reloadRows() }
    }
  }
  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    tick?.invalidate()
    tick = nil
  }
  private var clock: String { tabs?.clock ?? "" }
  init(engine: MeetEngine, tab: MeetTab, tabs: MeetTabBarController) {
    self.engine = engine
    self.section = tab
    self.tabs = tabs
    super.init(style: tab == .myStarts || tab == .following ? .plain : .insetGrouped)
    title = engine.summary["name"] as? String ?? tab.title
  }
  required init?(coder: NSCoder) { fatalError() }
  override func viewDidLoad() {
    super.viewDidLoad()
    headerStack.axis = .vertical
    if section == .schedule {
      tableView.dataSource = schedulePage
      tableView.delegate = schedulePage
      tableView.sectionHeaderHeight = UITableView.automaticDimension
      tableView.estimatedSectionHeaderHeight = 38
      schedulePage.onFilter = { [weak self] in self?.reloadRows() }
      schedulePage.onEvent = { [weak self] id in self?.showHeats(id) }
      schedulePage.onPreviewEvent = { [weak self] id in self?.heatsController(id) }
      schedulePage.onTotalResults = { [weak self] id in self?.showTotalResults(id) }
      schedulePage.onPreviewTotalResults = { [weak self] id in self?.totalResultsController(id) }
      schedulePage.onHeat = { [weak self] event, heat in self?.showHeat(event, heat) }
      headerStack.addArrangedSubview(schedulePage.header)
    } else if section == .search {
      tableView.dataSource = searchPage
      tableView.delegate = searchPage
      tableView.backgroundColor = DS.Color.canvas
      searchPage.onCommitPreview = { [weak self] destination in
        self?.navigationController?.pushViewController(destination, animated: true)
      }
    }
    if hasStartsPage {
      tableView.separatorStyle = .none
      tableView.backgroundColor = DS.Color.canvas
      startsView.onSearch = { [weak self] in self?.tabs?.showSearch() }
      startsView.onProfile = { [weak self] swimmer in self?.showSwimmer(swimmer) }
      startsView.onClub = { [weak self] club in self?.showClub(club) }
      startsView.onUnfollowSwimmer = { [weak self] swimmer in self?.unfollowSwimmer(swimmer) }
      startsView.onUnfollowClub = { [weak self] club in self?.unfollowClub(club) }
      startsView.onPreviewSwimmer = { [weak self] swimmer in self?.swimmerController(swimmer) }
      startsView.onPreviewClub = { [weak self] club in self?.clubController(club) }
      startsView.onFilterChange = { [weak self] in self?.reloadRows() }
      startsView.onShare = { [weak self] swimmer, swims in
        guard let self, let key = engine.query("swimmerKey", [swimmer]) as? String else { return }
        present(ShareStartsSheetController(payload: sharePayload(swimmer, key: key, swims: swims)), animated: true)
      }
      startsView.onEvent = { [weak self] id in self?.showHeats(id) }
      startsView.onTotalResults = { [weak self] id in self?.showTotalResults(id) }
      startsView.onHeat = { [weak self] eventID, heatID in self?.showHeat(eventID, heatID) }
      startsView.onSwim = { [weak self] swimmerID, eventID in self?.detail(swimmerID, eventID) }
      startsView.onResize = { [weak self] in self?.sizeHeader() }
      headerStack.addArrangedSubview(startsView)
    }
    if hasStartsPage || section == .schedule {
      registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: MeetViewController, _) in
        controller.reloadRows()
      }
    }
    if section == .search {
      definesPresentationContext = true
      navigationItem.searchController = search
      navigationItem.hidesSearchBarWhenScrolling = false
      search.searchResultsUpdater = self
      search.obscuresBackgroundDuringPresentation = false
      search.hidesNavigationBarDuringPresentation = false
      search.searchBar.placeholder = "Schwimmer, Vereine, Wettkämpfe"
      search.searchBar.scopeButtonTitles = MeetSearchPage.Scope.allCases.map(\.title)
      search.searchBar.showsScopeBar = true
      search.searchBar.delegate = self
    }
    navigationItem.leftBarButtonItem = UIBarButtonItem(
      title: "Mediathek", primaryAction: UIAction { [weak self] _ in
        self?.tabs?.dismiss(animated: true)
      })
    let replay = UIBarButtonItem(
      image: UIImage(systemName: "clock.arrow.circlepath"),
      primaryAction: UIAction { [weak self] _ in self?.tabs?.toggleReplay() })
    replayButton = replay
    navigationItem.rightBarButtonItems = [
      UIBarButtonItem(
        image: UIImage(systemName: "circle.lefthalf.filled"),
        primaryAction: UIAction(title: "Theme") { [weak self] _ in self?.tabs?.toggleTheme() }),
      replay,
    ]
    refreshReplay()
  }
  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    sizeHeader()
  }
  private func sizeHeader() {
    guard tableView.tableHeaderView === headerStack, tableView.bounds.width > 0 else { return }
    let size = headerStack.systemLayoutSizeFitting(
      CGSize(width: tableView.bounds.width, height: 0), withHorizontalFittingPriority: .required,
      verticalFittingPriority: .fittingSizeLevel)
    let fitted = CGSize(width: tableView.bounds.width, height: ceil(size.height))
    guard headerStack.frame.size != fitted else { return }
    headerStack.frame.size = fitted
    tableView.tableHeaderView = headerStack
  }
  private func updateReplayControls() {
    let date = tabs?.replayDate
    replayButton?.accessibilityLabel = date == nil ? "Replay" : "Use current time"
    replayButton?.tintColor = date == nil ? nil : .systemOrange
    guard let date else {
      replayControls?.isHidden = true
      tableView.tableHeaderView = hasStartsPage || section == .schedule ? headerStack : nil
      return
    }
    clockPicker.setDate(date, animated: false)
    if replayControls == nil {
      clockPicker.datePickerMode = .dateAndTime
      clockPicker.preferredDatePickerStyle = .compact
      clockPicker.addAction(UIAction { [weak self] _ in
        guard let self else { return }
        tabs?.setReplayDate(clockPicker.date)
      }, for: .valueChanged)
      let steps = UIStackView(arrangedSubviews: [-15, 15, 60].map { minutes in
        let button = UIButton(type: .system, primaryAction: UIAction(
          title: "\(minutes > 0 ? "+" : "")\(minutes) min"
        ) { [weak self] _ in
          guard let tabs = self?.tabs, let date = tabs.replayDate else { return }
          tabs.setReplayDate(date.addingTimeInterval(Double(minutes) * 60))
        })
        return button
      })
      steps.spacing = 12
      let controls = UIStackView(arrangedSubviews: [clockPicker, steps])
      controls.axis = .vertical
      controls.alignment = .center
      controls.spacing = 4
      controls.isLayoutMarginsRelativeArrangement = true
      controls.directionalLayoutMargins = NSDirectionalEdgeInsets(
        top: 8, leading: 16, bottom: 8, trailing: 16)
      replayControls = controls
      headerStack.insertArrangedSubview(controls, at: 0)
    }
    replayControls?.isHidden = false
    if tableView.tableHeaderView !== headerStack { tableView.tableHeaderView = headerStack }
  }
  func updateSearchResults(for searchController: UISearchController) { reloadRows() }
  func searchBar(_ searchBar: UISearchBar, selectedScopeButtonIndexDidChange selectedScope: Int) { reloadRows() }
  private func reloadRows() {
    switch section {
    case .myStarts:
      let key = defaults.string(forKey: "me")
      let swimmer = key.flatMap { engine.query("findSwimmer", [$0]) as? Fields }
      let id = swimmer?["id"] as? String
      let schedule = id.flatMap { engine.query("swimmerSchedule", [$0, clock, tabs?.replayDate == nil]) as? Fields }
      startsView.render(profileKey: key, swimmer: swimmer, swims: schedule?["swims"] as? [Fields] ?? [], clock: clock)
      sizeHeader()
      return
    case .following:
      renderFollowing()
      sizeHeader()
      return
    case .schedule:
      let groups = engine.query("eventSchedule", [tabs?.replayDate == nil, clock]) as? [Fields] ?? []
      schedulePage.render(tableView, groups: groups, meet: engine.meet, myKey: defaults.string(forKey: "me"),
                          swimmerKeys: follows("swimmers"), clubs: follows("clubs"))
      sizeHeader()
      return
    case .search: searchPage.groups = searchGroups()
    }
    tableView.reloadData()
  }

  private func searchGroups() -> [MeetSearchPage.Group] {
    let query = (search.searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let scope = MeetSearchPage.Scope(rawValue: search.searchBar.selectedScopeButtonIndex) ?? .all
    var groups: [MeetSearchPage.Group] = []
    func add(_ title: String, _ items: [MeetSearchPage.Item]) {
      if !items.isEmpty { groups.append(.init(title: title, items: items)) }
    }
    if query.isEmpty {
      var suggestions: [MeetSearchPage.Item] = [
        .init(title: "Wettkampf durchsuchen", detail: "Suche nach einem Namen, einer Strecke oder einer WK-Nummer."),
      ]
      if (scope == .all || scope == .swimmers), !engine.meet.swimmers.isEmpty {
        let swimmer = defaults.string(forKey: "me").flatMap { engine.query("findSwimmer", [$0]) as? Fields }
        if swimmer == nil {
          suggestions.append(.init(title: "Mein Profil festlegen",
            detail: "Suche deinen Namen und wähle im Profil „Das bin ich“.",
            open: { [weak self] in self?.beginProfileSearch() }))
        }
      }
      add("Suche", suggestions)
    }
    if !query.isEmpty && (scope == .all || scope == .swimmers) {
      let followed = Set(follows("swimmers"))
      let mine = defaults.string(forKey: "me")
      let swimmers = engine.query("searchSwimmers", [query]) as? [Fields] ?? []
      add("Schwimmer", swimmers.map { swimmer in
        let first = swimmer["firstName"] as? String ?? ""
        let last = swimmer["lastName"] as? String ?? ""
        let year = (swimmer["jahrgang"] as? Int).map { "Jg. \($0)" }
        let clubs = swimmer["clubs"] as? [String] ?? []
        let detail = ([year].compactMap { $0 } + clubs).joined(separator: " · ")
        let key = engine.query("swimmerKey", [swimmer]) as? String
        var item = MeetSearchPage.Item(title: person(swimmer), detail: detail,
          avatar: { DS.swimmerAvatar(firstName: first, lastName: last) },
          open: { [weak self] in self?.showSwimmer(swimmer) },
          preview: { [weak self] in self?.swimmerController(swimmer) })
        if let key, key != mine {
          item.followed = followed.contains(key)
          item.toggle = { [weak self] in self?.toggleSearchFollow(key, kind: "swimmers") }
        }
        return item
      })
    }
    if scope == .all || scope == .clubs {
      let followed = Set(follows("clubs"))
      let matches = engine.query("searchClubs", [query]) as? [Fields] ?? []
      let clubs = query.isEmpty ? Array(matches.sorted {
        ($0["swimmerCount"] as? Int ?? 0) > ($1["swimmerCount"] as? Int ?? 0)
      }.prefix(5)) : matches
      add(query.isEmpty ? "Teilnehmerstärkste Vereine" : "Vereine", clubs.compactMap { club in
        guard let name = club["name"] as? String else { return nil }
        let count = club["swimmerCount"] as? Int ?? 0
        return .init(title: name, detail: count == 1 ? "1 Schwimmer" : "\(count) Schwimmer",
          avatar: { DS.groupAvatar() }, followed: followed.contains(name),
          toggle: { [weak self] in self?.toggleSearchFollow(name, kind: "clubs") },
          open: { [weak self] in self?.showClub(name) }, preview: { [weak self] in self?.clubController(name) })
      })
    }
    if !query.isEmpty && (scope == .all || scope == .events) {
      let events = engine.query("searchEvents", [query]) as? [Fields] ?? []
      add("Wettkämpfe", events.compactMap { event in
        guard let id = event["id"] as? String else { return nil }
        let name = DisplayFormat.cleanEventName(event["name"] as? String ?? "")
        let round = event["round"] as? String ?? ""
        let detail = DisplayFormat.extractFinalLabel(eventName: name, round: round) ?? DisplayFormat.roundName(round)
        return .init(title: "WK \(event["number"] ?? "–") · \(name)", detail: detail,
          open: { [weak self] in self?.showHeats(id) }, preview: { [weak self] in self?.heatsController(id) })
      })
    }
    if groups.isEmpty {
      add("Suche", [.init(title: "Keine Ergebnisse", detail: "Probiere einen anderen Suchbegriff oder wähle einen anderen Bereich.")])
    }
    return groups
  }

  private func beginProfileSearch() {
    search.isActive = true
    search.searchBar.selectedScopeButtonIndex = MeetSearchPage.Scope.swimmers.rawValue
    search.searchBar.searchTextField.becomeFirstResponder()
    reloadRows()
  }

  private func toggleSearchFollow(_ key: String, kind: String) {
    let current = follows(kind)
    defaults.set(current.contains(key) ? current.filter { $0 != key } : current + [key], forKey: kind)
    reloadRows()
  }
  private func swimmerController(_ swimmer: Fields) -> UIViewController? {
    guard let id = swimmer["id"] as? String,
      let key = engine.query("swimmerKey", [swimmer]) as? String else { return nil }
    return ProfileViewController(
      swimmerID: id,
      load: { [weak self] swimmerID in
        guard let self,
              let schedule = engine.query("swimmerSchedule", [swimmerID, clock, tabs?.replayDate == nil]) as? Fields,
              let person = schedule["swimmer"] as? Fields else { return nil }
        return (person, schedule["swims"] as? [Fields] ?? [], key, clock)
      },
      isFollowed: { [weak self] in self?.follows("swimmers").contains(key) ?? false },
      isMe: { [weak self] in self?.defaults.string(forKey: "me") == key },
      onToggleFollow: { [weak self] in
        guard let self else { return }
        let current = follows("swimmers")
        defaults.set(current.contains(key) ? current.filter { $0 != key } : current + [key], forKey: "swimmers")
        reloadRows()
      },
      onToggleMe: { [weak self] in
        guard let self else { return }
        let active = defaults.string(forKey: "me") == key
        defaults.set(active ? nil : key, forKey: "me")
        reloadRows()
      },
      onOpenClub: { [weak self] club in self?.showClub(club) },
      onOpenSwimmer: { [weak self] person in self?.showSwimmer(person) },
      onPreviewSwimmer: { [weak self] person in self?.swimmerController(person) },
      onPreviewClub: { [weak self] club in self?.clubController(club) },
      onEvent: { [weak self] event in self?.showHeats(event) },
      onTotalResults: { [weak self] event in self?.showTotalResults(event) },
      onHeat: { [weak self] event, heat in self?.showHeat(event, heat) },
      onSwim: { [weak self] swimmerID, event in self?.detail(swimmerID, event) },
      makeSharePayload: { [weak self] person, key, swims in
        self?.sharePayload(person, key: key, swims: swims)
      }
    )
  }
  private func sharePayload(_ swimmer: Fields, key: String, swims: [Fields]) -> SharePayloadV1 {
    ShareLinkCodec.buildPayload(meetName: engine.meet.summary.name, swimmer: swimmer, swimmerKey: key,
                                swims: swims, sourceURL: tabs?.sourceURL, worldAquaticsID: engine.competitionID,
                                generatedDate: Date())
  }
  private func showSwimmer(_ swimmer: Fields) {
    guard let vc = swimmerController(swimmer) else { return }
    navigationController?.pushViewController(vc, animated: !UIAccessibility.isReduceMotionEnabled)
  }
  private func clubController(_ name: String) -> UIViewController? {
    guard engine.query("clubSchedule", [name, clock]) is Fields else { return nil }
    return ProfileViewController(
      clubName: name,
      load: { [weak self] clubName in
        guard let self,
              let schedule = engine.query("clubSchedule", [clubName, clock, tabs?.replayDate == nil]) as? Fields,
              let club = schedule["club"] as? Fields else { return nil }
        return (
          club["name"] as? String ?? clubName,
          club["swimmerCount"] as? Int ?? 0,
          schedule["upcoming"] as? [Fields] ?? [],
          schedule["completed"] as? [Fields] ?? [],
          clock
        )
      },
      isFollowed: { [weak self] in self?.follows("clubs").contains(name) ?? false },
      onToggleFollow: { [weak self] in
        guard let self else { return }
        let current = follows("clubs")
        defaults.set(current.contains(name) ? current.filter { $0 != name } : current + [name], forKey: "clubs")
        reloadRows()
      },
      onOpenClub: { [weak self] club in self?.showClub(club) },
      onOpenSwimmer: { [weak self] person in self?.showSwimmer(person) },
      onPreviewSwimmer: { [weak self] person in self?.swimmerController(person) },
      onPreviewClub: { [weak self] club in self?.clubController(club) },
      onEvent: { [weak self] event in self?.showHeats(event) },
      onTotalResults: { [weak self] event in self?.showTotalResults(event) },
      onHeat: { [weak self] event, heat in self?.showHeat(event, heat) },
      onSwim: { [weak self] swimmerID, event in self?.detail(swimmerID, event) }
    )
  }
  private func showClub(_ name: String) {
    guard let vc = clubController(name) else { return }
    navigationController?.pushViewController(vc, animated: true)
  }
  private func unfollowSwimmer(_ swimmer: Fields) {
    guard let key = engine.query("swimmerKey", [swimmer]) as? String else { return }
    defaults.set(follows("swimmers").filter { $0 != key }, forKey: "swimmers")
    reloadRows()
  }
  private func unfollowClub(_ name: String) {
    defaults.set(follows("clubs").filter { $0 != name }, forKey: "clubs")
    reloadRows()
  }
  fileprivate func focusFollowedSwimmer(id: String) { startsView.focusFollowedSwimmer(id: id) }

  private func renderFollowing() {
    let swimmerKeys = follows("swimmers")
    let clubNames = follows("clubs")
    let home = engine.query("homePage", [
      ["me": defaults.string(forKey: "me") as Any? ?? NSNull(), "swimmers": swimmerKeys, "clubs": clubNames], clock, tabs?.replayDate == nil,
    ]) as? Fields
    let feed = home?["followed"] as? Fields
    let swimmers = swimmerKeys.compactMap { engine.query("findSwimmer", [$0]) as? Fields }
    let clubs = clubNames.filter { name in
      (engine.query("searchClubs", [name]) as? [Fields] ?? []).contains { $0["name"] as? String == name }
    }
    startsView.renderFollowing(clubs: clubs, swimmers: swimmers, hasFollows: !swimmerKeys.isEmpty || !clubNames.isEmpty,
                               recent: feed?["recent"] as? [Fields] ?? [],
                               upcoming: feed?["upcoming"] as? [Fields] ?? [],
                               clock: clock)
  }
  private var defaults: UserDefaults { .standard }
  private func follows(_ kind: String) -> [String] { defaults.stringArray(forKey: kind) ?? [] }
  private func rowsController(_ title: String, _ rows: [Row]) -> RowsController {
    let vc = RowsController(style: .insetGrouped)
    vc.title = title
    vc.rows = rows
    return vc
  }
  private func person(_ s: Fields) -> String { SwimResultLayout.swimmerName(s) }
  private func detail(_ id: String, _ event: String) {
    guard let result = engine.query("swimDetail", [id, event, clock, tabs?.replayDate == nil]) as? Fields,
          let swimmer = result["swimmer"] as? Fields else { return }
    let heat = engine.meet.swims.first { $0.swimmerId == id && $0.eventId == event }?.heatId
    let openHeat: (() -> Void)? = heat.map { heatID in
      { [weak self] in self?.showHeat(event, heatID) }
    }
    let ref = ["swimmerId": id, "eventId": event]
    let canCompare = !(result["status"] is String) && result["swimTime"] is Int
    let compare: (() -> Void)? = canCompare ? { [weak self] in self?.chooseComparison(for: ref) } : nil
    let detail = SwimDetailViewController(result, openHeat: openHeat, openProfile: { [weak self] in
      self?.showSwimmer(swimmer)
    }, compare: compare)
    navigationController?.pushViewController(detail, animated: !UIAccessibility.isReduceMotionEnabled)
  }

  private func chooseComparison(for ref: [String: String]) {
    let others = engine.query("comparableSwims", [ref, clock, "", tabs?.replayDate == nil]) as? [Fields] ?? []
    let rows = others.compactMap { other -> Row? in
      guard let swimmer = other["swimmer"] as? Fields, let id = swimmer["id"] as? String,
            let event = other["eventId"] as? String, let time = other["swimTime"] as? Int else { return nil }
      let round = (other["round"] as? String).map(DisplayFormat.roundName)
      let subtitle = [other["eventNumber"].map { "WK \($0)" }, round, DisplayFormat.time(time)]
        .compactMap { $0 }.joined(separator: " · ")
      return Row(title: person(swimmer), detail: subtitle) { [weak self] in
        guard let self else { return }
        let otherRef = ["swimmerId": id, "eventId": event]
        guard let comparison = engine.query("compareSwims", [ref, otherRef, clock, tabs?.replayDate == nil]) as? Fields,
              comparison["ok"] as? Bool == true else {
          showComparisonUnavailable()
          return
        }
        navigationController?.pushViewController(SplitComparisonController(comparison),
                                                 animated: !UIAccessibility.isReduceMotionEnabled)
      }
    }
    guard !rows.isEmpty else { showComparisonUnavailable(); return }
    navigationController?.pushViewController(rowsController("Vergleich auswählen", rows),
                                             animated: !UIAccessibility.isReduceMotionEnabled)
  }

  private func showComparisonUnavailable() {
    let alert = UIAlertController(title: "Kein Laufvergleich verfügbar",
                                  message: "Für den Vergleich braucht es gültige Zeiten über dieselbe Strecke und Schwimmart.",
                                  preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "OK", style: .default))
    navigationController?.topViewController?.present(alert, animated: !UIAccessibility.isReduceMotionEnabled)
  }
  private func showTotalResults(_ eventID: String) {
    navigationController?.pushViewController(totalResultsController(eventID), animated: !UIAccessibility.isReduceMotionEnabled)
  }

  private func totalResultsController(_ eventID: String) -> TotalResultsViewController {
    let controller = TotalResultsViewController(load: { [weak self] in
      guard let self else { return nil }
      return engine.query("eventTotalResults", [eventID, clock, tabs?.replayDate == nil]) as? Fields
    }, highlight: { [weak self] row in
      guard let self else { return .none }
      let swimmers = (row["swimmer"] as? Fields).map { [$0] } ?? row["swimmers"] as? [Fields] ?? []
      let keys = swimmers.compactMap { self.engine.query("swimmerKey", [$0]) as? String }
      if let own = defaults.string(forKey: "me"), keys.contains(own) { return .own }
      if keys.contains(where: follows("swimmers").contains) || follows("clubs").contains(row["club"] as? String ?? "") {
        return .followed
      }
      return .none
    }, isReplaying: { [weak self] in self?.tabs?.replayDate != nil })
    controller.onSwim = { [weak self] swimmer in self?.detail(swimmer, eventID) }
    controller.onProfile = { [weak self] swimmer in self?.showSwimmer(swimmer) }
    controller.onHeat = { [weak self] heat in self?.showHeat(eventID, heat) }
    return controller
  }

  private func heatsController(_ id: String) -> HeatsOverviewController {
    let vc = HeatsOverviewController(load: { [weak self] in
      guard let self else { return nil }
      return engine.query("eventHeats", [id, tabs?.replayDate == nil, clock]) as? Fields
    }, isFollowed: { [weak self] swimmer in self?.isFollowing(swimmer) ?? false })
    vc.onHeat = { [weak self, weak vc] heatID in self?.showHeat(id, heatID, overview: vc) }
    vc.onPreviewHeat = { [weak self, weak vc] heatID in self?.heatController(id, heatID, overview: vc) }
    return vc
  }
  private func showHeats(_ id: String, replacing current: UIViewController? = nil) {
    guard let navigationController else { return }
    let vc = heatsController(id)
    if let current, navigationController.topViewController === current {
      navigationController.setViewControllers(Array(navigationController.viewControllers.dropLast()) + [vc], animated: !UIAccessibility.isReduceMotionEnabled)
    } else {
      navigationController.pushViewController(vc, animated: !UIAccessibility.isReduceMotionEnabled)
    }
  }
  private func heatController(_ eventID: String, _ heatID: String, overview: UIViewController? = nil) -> HeatDetailController {
    let heat = HeatDetailController(heatID: heatID, load: { [weak self] id in
      guard let self else { return nil }
      return engine.query("heatDetail", [eventID, id, tabs?.replayDate == nil, clock]) as? Fields
    }, isFollowed: { [weak self] swimmer in self?.isFollowing(swimmer) ?? false })
    heat.onAll = { [weak self, weak heat, weak overview] in
      guard let self else { return }
      if let overview { navigationController?.popToViewController(overview, animated: !UIAccessibility.isReduceMotionEnabled) }
      else { showHeats(eventID, replacing: heat) }
    }
    heat.onSwim = { [weak self] id in self?.detail(id, eventID) }
    heat.onProfile = { [weak self] swimmer in self?.showSwimmer(swimmer) }
    heat.onPreviewProfile = { [weak self] swimmer in self?.swimmerController(swimmer) }
    return heat
  }
  private func showHeat(_ eventID: String, _ heatID: String, overview: UIViewController? = nil) {
    navigationController?.pushViewController(heatController(eventID, heatID, overview: overview),
                                             animated: !UIAccessibility.isReduceMotionEnabled)
  }
  private func isFollowing(_ swimmer: Fields) -> Bool {
    guard let key = engine.query("swimmerKey", [swimmer]) as? String else { return false }
    return follows("swimmers").contains(key)
  }
}
