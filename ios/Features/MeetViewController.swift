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

private enum MeetAppearance: String, CaseIterable {
  case system, light, dark

  var title: String {
    switch self {
    case .system: return "System"
    case .light: return "Hell"
    case .dark: return "Dunkel"
    }
  }

  var symbol: String {
    switch self {
    case .system: return "circle.lefthalf.filled"
    case .light: return "sun.max"
    case .dark: return "moon"
    }
  }

  var interfaceStyle: UIUserInterfaceStyle {
    switch self {
    case .system: return .unspecified
    case .light: return .light
    case .dark: return .dark
    }
  }
}

final class MeetTabBarController: UITabBarController, UINavigationControllerDelegate,
  UIGestureRecognizerDelegate
{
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
    overrideUserInterfaceStyle = appearance.interfaceStyle
    pages = MeetTab.allCases.map { MeetViewController(engine: engine, tab: $0, tabs: self) }
    let navigationControllers = pages.map { page in
      let navigation = UINavigationController(rootViewController: page)
      navigation.delegate = self
      return navigation
    }
    if #available(iOS 18.0, *) {
      tabs = MeetTab.allCases.map { section -> UITab in
        let navigation = navigationControllers[section.rawValue]
        if section == .search {
          let searchTab = UISearchTab { _ in navigation }
          searchTab.title = section.title
          if #available(iOS 26.0, *) { searchTab.automaticallyActivatesSearch = true }
          return searchTab
        }
        return UITab(title: section.title, image: UIImage(systemName: section.symbol),
                     identifier: section.symbol) { _ in navigation }
      }
    } else {
      for (section, navigation) in zip(MeetTab.allCases, navigationControllers) {
        navigation.tabBarItem = UITabBarItem(title: section.title, image: UIImage(systemName: section.symbol),
                                            tag: section.rawValue)
      }
      viewControllers = navigationControllers
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    let swipe = UIPanGestureRecognizer(target: self, action: #selector(swipeBetweenTabs(_:)))
    swipe.maximumNumberOfTouches = 1
    swipe.delegate = self
    view.addGestureRecognizer(swipe)
  }

  private var activeTabIndex: Int? {
    if #available(iOS 18.0, *) {
      return tabs.firstIndex { $0 === selectedTab }
    }
    return selectedIndex
  }

  private func selectTab(at index: Int) {
    if #available(iOS 18.0, *) {
      selectedTab = tabs[index]
    } else {
      selectedIndex = index
    }
  }

  private var swipeRootView: UIView? {
    guard let index = activeTabIndex, index < MeetTab.search.rawValue,
          presentedViewController == nil,
          let navigation = pages[index].navigationController,
          navigation.viewControllers.count == 1 else { return nil }
    return pages[index].viewIfLoaded
  }

  func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
    guard let pan = gestureRecognizer as? UIPanGestureRecognizer,
          let root = swipeRootView, let index = activeTabIndex else { return false }
    let velocity = pan.velocity(in: view)
    let destination = index + (velocity.x < 0 ? 1 : -1)
    guard abs(velocity.x) > abs(velocity.y) * 1.5,
          (0..<MeetTab.search.rawValue).contains(destination) else { return false }
    let location = pan.location(in: view)
    let translation = pan.translation(in: view)
    let start = CGPoint(x: location.x - translation.x, y: location.y - translation.y)
    guard start.x >= 24, let hitView = view.hitTest(start, with: nil),
          hitView.isDescendant(of: root) else { return false }
    var ancestor: UIView? = hitView
    while let candidate = ancestor {
      if let scroll = candidate as? UIScrollView, scroll.isScrollEnabled {
        let contentWidth = scroll.contentSize.width + scroll.adjustedContentInset.left
          + scroll.adjustedContentInset.right
        if scroll.alwaysBounceHorizontal || contentWidth > scroll.bounds.width + 1 {
          return false
        }
      }
      if candidate === root { break }
      ancestor = candidate.superview
    }
    return true
  }

  func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                         shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
    guard let table = swipeRootView as? UITableView else { return false }
    return other === table.panGestureRecognizer
  }

  @objc private func swipeBetweenTabs(_ pan: UIPanGestureRecognizer) {
    guard pan.state == .ended, swipeRootView != nil, let index = activeTabIndex else { return }
    let translation = pan.translation(in: view)
    guard abs(translation.x) >= 48, abs(translation.x) > abs(translation.y) * 1.5 else { return }
    let destination = index + (translation.x < 0 ? 1 : -1)
    guard (0..<MeetTab.search.rawValue).contains(destination) else { return }
    selectTab(at: destination)
    guard !UIAccessibility.isReduceMotionEnabled,
          let incoming = pages[destination].navigationController?.topViewController?.viewIfLoaded else { return }
    incoming.transform = CGAffineTransform(translationX: translation.x < 0 ? 24 : -24, y: 0)
    UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
      incoming.transform = .identity
    }
  }

  func setLiveState(_ state: LiveUpdates.State) {
    switch state {
    case .connecting: prompt = "Live · verbinde …"
    case .live: prompt = "Live · Ergebnisse vorläufig bis offiziell"
    case .stale(let since):
      let time = since.map { DateFormatter.localizedString(from: $0, dateStyle: .none, timeStyle: .short) }
      prompt = "Offline · " + (time.map { "Stand \($0)" } ?? "letzter bekannter Stand")
    }
    for page in pages {
      for controller in page.navigationController?.viewControllers ?? [] {
        controller.navigationItem.prompt = prompt
      }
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
    selectTab(at: tab.rawValue)
  }

  fileprivate func showSearch() { selectTab(at: MeetTab.search.rawValue) }

  fileprivate var appearance: MeetAppearance {
    MeetAppearance(rawValue: UserDefaults.standard.string(forKey: "meetTheme") ?? "") ?? .system
  }

  fileprivate func setAppearance(_ appearance: MeetAppearance) {
    UserDefaults.standard.set(appearance.rawValue, forKey: "meetTheme")
    overrideUserInterfaceStyle = appearance.interfaceStyle
    for page in pages { page.updateOptionsMenu() }
  }

  fileprivate func showReplay() {
    guard presentedViewController == nil else { return }
    let date: Date
    if let replayDate {
      date = replayDate
    } else {
      let first = engine.meet.sessions.sorted {
        ($0.date, $0.daytime ?? "") < ($1.date, $1.daytime ?? "")
      }.first
      let start = (first?.date ?? engine.meet.summary.firstDay) + "T" + (first?.daytime ?? "08:00")
      date = formatter.date(from: String(start.prefix(16))) ?? Date()
      setReplayDate(date)
    }
    let sheet = ReplaySheetController(date: date) { [weak self] in self?.setReplayDate($0) }
    present(sheet, animated: true)
  }

  fileprivate func setReplayDate(_ date: Date?) {
    replayDate = date
    for page in pages { page.refreshReplay() }
    if date == nil, let sheet = presentedViewController as? ReplaySheetController {
      sheet.dismiss(animated: true)
    }
  }
}

private final class MeetViewController: UITableViewController, UISearchResultsUpdating {
  private let engine: MeetEngine
  let section: MeetTab
  private weak var tabs: MeetTabBarController?
  private let searchPage = MeetSearchPage()
  private let search = UISearchController(searchResultsController: nil)
  private let headerStack = UIStackView()
  private let startsView = MeetStartsView()
  private let schedulePage = MeetSchedulePage()
  private var hasStartsPage: Bool { section == .myStarts || section == .following }
  private var optionsButton: UIBarButtonItem?
  private let replayPill = UIButton(type: .system)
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
    updateOptionsMenu()
    updateReplayPill()
    refreshSnapshot()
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
      schedulePage.onPreviewEvent = { [weak self] id in self?.eventController(id) }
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
    }
    let library = UIBarButtonItem(
      image: UIImage(systemName: "chevron.backward"), primaryAction: UIAction { [weak self] _ in
        guard let tabs = self?.tabs else { return }
        (tabs.presentingViewController ?? tabs).dismiss(animated: true)
      })
    library.accessibilityLabel = "Mediathek"
    navigationItem.leftBarButtonItem = library
    let options = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), menu: nil)
    options.accessibilityLabel = "Optionen"
    optionsButton = options
    replayPill.accessibilityLabel = "Replay anpassen"
    replayPill.accessibilityIdentifier = "meet-replay-pill"
    replayPill.addAction(UIAction { [weak self] _ in self?.openReplay() }, for: .touchUpInside)
    replayPill.menu = UIMenu(children: [returnToLiveAction()])
    replayPill.accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Zurück zu Live") { [weak self] _ in
      self?.tabs?.setReplayDate(nil)
      return true
    }]
    if hasStartsPage || section == .schedule { tableView.tableHeaderView = headerStack }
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
  fileprivate func updateOptionsMenu() {
    guard let tabs, let optionsButton else { return }
    let appearance = UIMenu(title: "Darstellung", options: .displayInline, children:
      MeetAppearance.allCases.map { appearance in
        UIAction(title: appearance.title, image: UIImage(systemName: appearance.symbol),
                 state: tabs.appearance == appearance ? .on : .off) { [weak tabs] _ in
          tabs?.setAppearance(appearance)
        }
      })
    let isReplaying = tabs.replayDate != nil
    var replayActions = [UIAction(title: isReplaying ? "Replay anpassen…" : "Uhrzeit simulieren…",
                                  image: UIImage(systemName: "clock.arrow.circlepath")) { [weak self] _ in
      self?.openReplay()
    }]
    if isReplaying {
      replayActions.append(returnToLiveAction())
    }
    optionsButton.menu = UIMenu(children: [appearance, UIMenu(options: .displayInline, children: replayActions)])
  }

  private func returnToLiveAction() -> UIAction {
    UIAction(title: "Zurück zu Live", image: UIImage(systemName: "dot.radiowaves.left.and.right")) { [weak self] _ in
      self?.tabs?.setReplayDate(nil)
    }
  }

  private func openReplay() {
    // An active search controller owns presentation until it has dismissed its keyboard and results overlay.
    if search.isActive {
      search.dismiss(animated: true) { [weak self] in
        self?.tabs?.showReplay()
      }
    } else {
      tabs?.showReplay()
    }
  }

  private func updateReplayPill() {
    guard let optionsButton else { return }
    guard let tabs, tabs.replayDate != nil else {
      navigationItem.rightBarButtonItems = [optionsButton]
      return
    }
    let time = String(tabs.clock.suffix(5))
    var config = UIButton.Configuration.plain()
    config.cornerStyle = .capsule
    config.background.backgroundColor = DS.Color.accent.softFill
    config.baseForegroundColor = DS.Color.accent.ink
    config.image = UIImage(systemName: "clock", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12))
    config.imageColorTransformer = UIConfigurationColorTransformer { _ in DS.Color.accent.ink }
    config.imagePadding = 4
    config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)
    config.attributedTitle = AttributedString(time, attributes: AttributeContainer([
      .font: UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
    ]))
    replayPill.configuration = config
    replayPill.accessibilityValue = time
    if navigationItem.rightBarButtonItems?.count != 2 {
      let pill = UIBarButtonItem(customView: replayPill)
      if #available(iOS 26.0, *) { pill.hidesSharedBackground = true }
      navigationItem.rightBarButtonItems = [optionsButton, pill]
    }
  }
  func updateSearchResults(for searchController: UISearchController) { reloadRows() }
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
    var groups: [MeetSearchPage.Group] = []
    func add(_ title: String, _ items: [MeetSearchPage.Item]) {
      if !items.isEmpty { groups.append(.init(title: title, items: items)) }
    }
    if query.isEmpty {
      var suggestions: [MeetSearchPage.Item] = [
        .init(title: "Wettkampf durchsuchen", detail: "Suche nach einem Namen, einer Strecke oder einer WK-Nummer."),
      ]
      if !engine.meet.swimmers.isEmpty {
        let swimmer = defaults.string(forKey: "me").flatMap { engine.query("findSwimmer", [$0]) as? Fields }
        if swimmer == nil {
          suggestions.append(.init(title: "Mein Profil festlegen",
            detail: "Suche deinen Namen und wähle im Profil „Das bin ich“.",
            open: { [weak self] in self?.beginProfileSearch() }))
        }
      }
      add("Suche", suggestions)
    }
    if !query.isEmpty {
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
    do {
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
    if !query.isEmpty {
      let events = engine.query("searchEvents", [query]) as? [Fields] ?? []
      add("Wettkämpfe", events.compactMap { event in
        guard let id = event["id"] as? String else { return nil }
        let name = DisplayFormat.cleanEventName(event["name"] as? String ?? "")
        let round = event["round"] as? String ?? ""
        let detail = DisplayFormat.extractFinalLabel(eventName: name, round: round) ?? DisplayFormat.roundName(round)
        return .init(title: "WK \(event["number"] ?? "–") · \(name)", detail: detail,
          open: { [weak self] in self?.showHeats(id) }, preview: { [weak self] in self?.eventController(id) })
      })
    }
    if groups.isEmpty {
      add("Suche", [.init(title: "Keine Ergebnisse", detail: "Probiere einen anderen Suchbegriff.")])
    }
    return groups
  }

  private func beginProfileSearch() {
    search.isActive = true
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

  private func eventController(_ id: String) -> UIViewController {
    if let event = engine.meet.events.first(where: { $0.id == id }),
       event.heats.count == 1, let heat = event.heats.first {
      return heatController(id, heat.id)
    }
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
    let vc = eventController(id)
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

private final class ReplaySheetController: UIViewController {
  private var date: Date
  private let onDateChange: (Date?) -> Void
  private let clock = UILabel()
  private let picker = UIDatePicker()
  private let timeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "HH:mm"
    return formatter
  }()

  init(date: Date, onDateChange: @escaping (Date?) -> Void) {
    self.date = date
    self.onDateChange = onDateChange
    super.init(nibName: nil, bundle: nil)
    modalPresentationStyle = .pageSheet
    if let sheet = sheetPresentationController {
      sheet.detents = [.medium(), .large()]
      sheet.prefersGrabberVisible = true
      sheet.prefersScrollingExpandsWhenScrolledToEdge = false
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    let heading = UILabel()
    heading.text = "Zeitsteuerung"
    heading.font = .preferredFont(forTextStyle: .headline)
    heading.adjustsFontForContentSizeCategory = true
    heading.numberOfLines = 0
    heading.accessibilityTraits.insert(.header)
    var doneConfig = UIButton.Configuration.plain()
    doneConfig.title = "Fertig"
    let done = UIButton(configuration: doneConfig, primaryAction: UIAction { [weak self] _ in
      self?.dismiss(animated: true)
    })
    done.setContentCompressionResistancePriority(.required, for: .horizontal)
    let header = UIStackView(arrangedSubviews: [heading, done])
    header.alignment = .center
    header.distribution = .equalSpacing
    header.spacing = 8

    clock.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(
      for: .monospacedDigitSystemFont(ofSize: 40, weight: .semibold))
    clock.adjustsFontForContentSizeCategory = true
    clock.accessibilityIdentifier = "replay-sheet-time"
    clock.textAlignment = .center
    clock.text = timeFormatter.string(from: date)
    picker.datePickerMode = .dateAndTime
    picker.preferredDatePickerStyle = .compact
    picker.date = date
    picker.addAction(UIAction { [weak self] _ in
      guard let self else { return }
      updateDate(picker.date)
    }, for: .valueChanged)
    let pickerRow = UIStackView(arrangedSubviews: [picker])
    pickerRow.axis = .vertical
    pickerRow.alignment = .center

    let steps = UIStackView(arrangedSubviews: [-15, 15, 60].map { minutes in
      var config = UIButton.Configuration.tinted()
      config.title = "\(minutes > 0 ? "+" : "−")\(abs(minutes)) min"
      return UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in
        guard let self else { return }
        updateDate(date.addingTimeInterval(Double(minutes) * 60))
      })
    })
    steps.distribution = .fillEqually
    steps.spacing = 8

    var liveConfig = UIButton.Configuration.filled()
    liveConfig.title = "Zurück zu Live"
    liveConfig.image = UIImage(systemName: "dot.radiowaves.left.and.right")
    liveConfig.imagePadding = 8
    let live = UIButton(configuration: liveConfig, primaryAction: UIAction { [weak self] _ in
      self?.onDateChange(nil)
    })
    let content = UIStackView(arrangedSubviews: [header, clock, pickerRow, steps, live])
    content.axis = .vertical
    content.spacing = 12
    let scroll = UIScrollView()
    view.addSubview(scroll)
    scroll.addSubview(content)
    scroll.translatesAutoresizingMaskIntoConstraints = false
    content.translatesAutoresizingMaskIntoConstraints = false
    let preferredWidth = content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
    preferredWidth.priority = .defaultHigh
    NSLayoutConstraint.activate([
      preferredWidth,
      scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
      scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
      content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 18),
      content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
      scroll.contentLayoutGuide.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
      content.centerXAnchor.constraint(equalTo: scroll.contentLayoutGuide.centerXAnchor),
      content.widthAnchor.constraint(lessThanOrEqualToConstant: 480),
      live.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
    ])
  }

  private func updateDate(_ date: Date) {
    self.date = date
    clock.text = timeFormatter.string(from: date)
    picker.setDate(date, animated: false)
    onDateChange(date)
  }
}
