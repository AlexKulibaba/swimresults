import UIKit

/// The schedule uses reusable table cells so a full meet doesn't have to lay out every event at once.
final class MeetSchedulePage: NSObject, UITableViewDataSource, UITableViewDelegate {
  typealias Fields = [String: Any]

  let header = UIStackView()
  var onFilter: (() -> Void)?
  var onEvent: ((String) -> Void)?
  var onPreviewEvent: ((String) -> UIViewController?)?
  var onTotalResults: ((String) -> Void)?
  var onPreviewTotalResults: ((String) -> UIViewController?)?
  var onHeat: ((String, String) -> Void)?

  private enum Filter: Hashable { case session, status, round, gender, stroke, followed }
  private var filters: [Filter: String] = [:]
  private var rails: [String: UIScrollView] = [:]
  private var lastProjection: NSDictionary?
  private var visible: [Group] = []
  private var expandedEventID: String?
  private var followedEvents = Set<String>()
  private var followedHeats = Set<String>()
  private var myEvents = Set<String>()
  private weak var tableView: UITableView?
  private struct Group {
    let number: String
    let date: String
    let time: String?
    let events: [Fields]
  }
  private static let strokes = [("FREE", "Freistil"), ("BACK", "Rücken"), ("BREAST", "Brust"),
                                ("FLY", "Schmetterling"), ("MEDLEY", "Lagen")]
  private static func dateFormatter(_ format: String, locale: String) -> DateFormatter {
    let parser = DateFormatter()
    parser.locale = Locale(identifier: locale)
    parser.dateFormat = format
    return parser
  }
  private static let isoDay = dateFormatter("yyyy-MM-dd", locale: "en_US_POSIX")
  private static let germanDay = dateFormatter("EEE, dd.MM.", locale: "de_DE")

  override init() {
    super.init()
    header.axis = .vertical
    header.spacing = 8
    header.isLayoutMarginsRelativeArrangement = true
    header.directionalLayoutMargins = .init(top: 14, leading: 16, bottom: 8, trailing: 16)
  }

  func render(_ table: UITableView, groups: [Fields], meet: Meet, myKey: String?,
              swimmerKeys: [String], clubs: [String]) {
    tableView = table
    let sessions: [Group] = groups.compactMap { group in
      guard let session = group["session"] as? Fields, let number = session["number"] as? Int else { return nil }
      return Group(number: String(number), date: session["date"] as? String ?? "", time: session["daytime"] as? String,
                   events: group["events"] as? [Fields] ?? [])
    }
    let keys = Set(swimmerKeys)
    let clubNames = Set(clubs)
    let myID = myKey.flatMap { key in meet.swimmers.first { swimmerKey($0) == key }?.id }
    let direct = Set(meet.swimmers.filter { keys.contains(swimmerKey($0)) }.map(\.id))
    var followedEvents = Set<String>()
    var followedHeats = Set<String>()
    var ownEvents = Set<String>()
    for swim in meet.swims {
      let mine = swim.swimmerId == myID
      if mine { ownEvents.insert(swim.eventId) }
      if direct.contains(swim.swimmerId) || mine || clubNames.contains(swim.club) {
        followedEvents.insert(swim.eventId)
        if let heatID = swim.heatId { followedHeats.insert(heatID) }
      }
    }
    for team in meet.relays ?? [] {
      let members = team.legs.compactMap(\.swimmerId)
      let mine = myID.map { members.contains($0) } ?? false
      if mine { ownEvents.insert(team.eventId) }
      if mine || members.contains(where: direct.contains) || clubNames.contains(team.club) {
        followedEvents.insert(team.eventId)
        if let heatID = team.heatId { followedHeats.insert(heatID) }
      }
    }
    let strokeByID = Dictionary(meet.events.map { ($0.id, $0.stroke) }, uniquingKeysWith: { first, _ in first })
    let state: NSDictionary = ["groups": groups, "followed": followedEvents.sorted(), "own": ownEvents.sorted(),
                               "followedHeats": followedHeats.sorted(), "strokes": strokeByID, "total": meet.events.count,
                               "typeSize": table.traitCollection.preferredContentSizeCategory.rawValue]
    guard state != lastProjection else { return }
    lastProjection = state
    self.followedEvents = followedEvents
    self.followedHeats = followedHeats
    myEvents = ownEvents
    let presentStrokes = Set(strokeByID.values)
    let strokes = Self.strokes.filter { presentStrokes.contains($0.0) }
    let rounds = Set(meet.events.map(\.round))
    let genders = Set(meet.events.map(\.gender))
    if followedEvents.isEmpty { filters[.followed] = nil }
    if let number = filters[.session], !sessions.contains(where: { $0.number == number }) { filters[.session] = nil }
    if let round = filters[.round], !rounds.contains(round) { filters[.round] = nil }
    if !genders.isSuperset(of: ["F", "M"]) { filters[.gender] = nil }
    if let stroke = filters[.stroke], !strokes.contains(where: { $0.0 == stroke }) { filters[.stroke] = nil }
    visible = sessions.compactMap { group in
      if let session = filters[.session], group.number != session { return nil }
      let events = group.events.filter { event in
        let id = event["id"] as? String ?? ""
        let finished = event["state"] as? String == "finished"
        if let status = filters[.status], (status == "finished") != finished { return false }
        if let round = filters[.round], event["round"] as? String != round { return false }
        if let gender = filters[.gender], event["gender"] as? String != gender { return false }
        if let stroke = filters[.stroke], strokeByID[id] != stroke { return false }
        return filters[.followed] == nil || followedEvents.contains(id)
      }
      return events.isEmpty ? nil : Group(number: group.number, date: group.date, time: group.time, events: events)
    }

    if let expandedEventID, indexPath(for: expandedEventID) == nil { self.expandedEventID = nil }

    let offsets = rails.mapValues(\.contentOffset)
    rails.removeAll()
    header.arrangedSubviews.forEach { $0.removeFromSuperview() }
    let traits = table.traitCollection

    // Header: Title + counter + inline reset (when filtered) + live jump button (● WK X).
    let large = traits.preferredContentSizeCategory.isAccessibilityCategory
    let title = scheduleLabel("Wettkampffolge", style: .title1, weight: .heavy)
    title.accessibilityTraits.insert(.header)
    title.setContentCompressionResistancePriority(.required, for: .horizontal)
    if !large {
      title.numberOfLines = 1
      title.adjustsFontSizeToFitWidth = true
      title.minimumScaleFactor = 0.8
    }
    let countText = filters.isEmpty ? "\(meet.events.count)" : "\(visible.reduce(0) { $0 + $1.events.count }) / \(meet.events.count)"
    let counter = scheduleLabel(countText, style: .footnote, color: .secondaryLabel, weight: .semibold, mono: true)
    counter.accessibilityIdentifier = "schedule-count"
    counter.numberOfLines = 1
    counter.setContentHuggingPriority(.required, for: .horizontal)
    counter.setContentCompressionResistancePriority(.required, for: .horizontal)
    var headingItems: [UIView] = [title, counter]
    if !filters.isEmpty {
      let reset = scheduleChip("×", selected: false, secondary: true, traits: traits) { [weak self] in
        self?.filters.removeAll()
        self?.changedFilter()
      }
      reset.accessibilityIdentifier = "schedule-reset"
      reset.accessibilityLabel = "Filter zurücksetzen"
      headingItems.append(reset)
    }
    headingItems.append(UIView())
    if let jump = liveJumpTarget() {
      let jumpBtn = liveJumpButton(number: jump.number, isRunning: jump.running, traits: traits) { [weak self] in
        self?.tableView?.scrollToRow(at: jump.indexPath, at: .middle, animated: !UIAccessibility.isReduceMotionEnabled)
      }
      headingItems.append(jumpBtn)
    }
    let heading = scheduleStack(headingItems, axis: large ? .vertical : .horizontal, spacing: 8)
    heading.alignment = large ? .leading : .center
    header.addArrangedSubview(heading)

    // Rail 1: Sections (Abschnitte)
    if sessions.count > 1 {
      let all = scheduleChip("Alle", selected: filters[.session] == nil, secondary: false, traits: traits) { [weak self] in
        self?.set(.session, nil)
      }
      rail("Abschnitt", [all] + sessions.map {
        option(.session, $0.number, "Abschn. \($0.number)", secondary: false, traits: traits)
      }, offsets, height: 32, traits: traits)
    }

    // Rail 2: High-frequency quick filters + compact "Filter ⌄" menu for secondary filters.
    if !meet.events.isEmpty {
      var quick = [UIButton]()
      if !followedEvents.isEmpty {
        quick.append(option(.followed, "yes", "Meine / Gefolgte", count: followedEvents.count, secondary: true, traits: traits))
      }
      quick.append(option(.status, "open", "Offen / Läuft", secondary: true, traits: traits))
      if rounds.contains("FIN") {
        quick.append(option(.round, "FIN", "Finals", secondary: true, traits: traits))
      }
      if let menuButton = secondaryFilterMenuButton(rounds: rounds, genders: genders, traits: traits) {
        quick.append(menuButton)
      }
      rail("Status, Runde und Geschlecht", quick, offsets, height: 28, traits: traits)
      if !strokes.isEmpty {
        rail("Schwimmart", strokes.map { option(.stroke, $0.0, $0.1, secondary: false, traits: traits) },
             offsets, height: 32, traits: traits)
      }
    }

    if visible.isEmpty {
      header.addArrangedSubview(scheduleLabel(filters.isEmpty ? "Keine Wettkämpfe vorhanden."
        : "Keine Wettkämpfe entsprechen den aktuellen Filtern.", style: .subheadline, color: .secondaryLabel))
    }
    table.reloadData()
  }

  private func liveJumpTarget() -> (indexPath: IndexPath, number: String, running: Bool)? {
    var firstScheduled: (IndexPath, String)?
    var hasFinished = false
    for (s, group) in visible.enumerated() {
      for (r, event) in group.events.enumerated() {
        let state = event["state"] as? String
        let number = "\(event["number"] ?? "–")"
        if state == "running" {
          return (IndexPath(row: r, section: s), number, true)
        }
        if state == "finished" { hasFinished = true }
        if state != "finished" && firstScheduled == nil {
          firstScheduled = (IndexPath(row: r, section: s), number)
        }
      }
    }
    if hasFinished, let next = firstScheduled {
      return (next.0, next.1, false)
    }
    return nil
  }

  private func secondaryFilterMenuButton(rounds: Set<String>, genders: Set<String>,
                                         traits: UITraitCollection) -> UIButton? {
    var sections: [UIMenuElement] = []

    let statusActions = [
      menuAction("Beendet", filter: .status, value: "finished"),
    ]
    sections.append(UIMenu(title: "Status", options: .displayInline, children: statusActions))

    var roundActions: [UIAction] = []
    if rounds.contains("PRE") { roundActions.append(menuAction("Vorläufe", filter: .round, value: "PRE")) }
    if !roundActions.isEmpty {
      sections.append(UIMenu(title: "Runde", options: .displayInline, children: roundActions))
    }

    if genders.isSuperset(of: ["F", "M"]) {
      sections.append(UIMenu(title: "Geschlecht", options: .displayInline, children: [
        menuAction("Weiblich", filter: .gender, value: "F"),
        menuAction("Männlich", filter: .gender, value: "M"),
      ]))
    }

    guard !sections.isEmpty else { return nil }

    let activeSecondary = (filters[.status] == "finished" ? 1 : 0)
      + (filters[.round] == "PRE" ? 1 : 0)
      + (filters[.gender] != nil ? 1 : 0)

    let button = scheduleChip("Filter", count: activeSecondary > 0 ? activeSecondary : nil,
                              selected: activeSecondary > 0, secondary: true,
                              trailingImage: "chevron.down", traits: traits) {}
    button.menu = UIMenu(children: sections)
    button.showsMenuAsPrimaryAction = true
    button.accessibilityIdentifier = "schedule-more-filters"
    return button
  }

  private func menuAction(_ title: String, filter: Filter, value: String) -> UIAction {
    UIAction(title: title, state: filters[filter] == value ? .on : .off) { [weak self] _ in
      guard let self else { return }
      set(filter, filters[filter] == value ? nil : value)
    }
  }

  private func option(_ filter: Filter, _ value: String, _ title: String, count: Int? = nil,
                      secondary: Bool, traits: UITraitCollection) -> UIButton {
    let button = scheduleChip(title, count: count, selected: filters[filter] == value,
                              secondary: secondary, traits: traits) { [weak self] in
      guard let self else { return }
      set(filter, filters[filter] == value ? nil : value)
    }
    button.accessibilityIdentifier = "schedule-\(filter)-\(value)"
    return button
  }
  private func set(_ filter: Filter, _ value: String?) {
    guard filters[filter] != value else { return }
    filters[filter] = value
    changedFilter()
  }
  private func changedFilter() {
    lastProjection = nil
    onFilter?()
  }
  private func rail(_ name: String, _ buttons: [UIButton], _ offsets: [String: CGPoint],
                    height: CGFloat, traits: UITraitCollection) {
    let scroll = scheduleRail(buttons, height: height, traits: traits)
    scroll.accessibilityIdentifier = name
    rails[name] = scroll
    header.addArrangedSubview(scroll)
    if let offset = offsets[name] { scroll.contentOffset = offset }
  }

  func numberOfSections(in tableView: UITableView) -> Int { visible.count }
  func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { visible[section].events.count }
  func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
    let group = visible[section]
    let title = scheduleLabel("Abschnitt \(group.number)", style: .subheadline, weight: .bold)
    title.accessibilityTraits.insert(.header)
    let date = Self.isoDay.date(from: group.date).map(Self.germanDay.string(from:)) ?? group.date
    let metadata = [date, group.time.map { "\($0) Uhr" }].compactMap { $0 }.map {
      scheduleLabel($0, style: .footnote, color: DS.Color.inkSecondary, mono: true)
    }
    let large = tableView.traitCollection.preferredContentSizeCategory.isAccessibilityCategory
    let line = scheduleStack([title, UIView()] + metadata, axis: large ? .vertical : .horizontal, spacing: 8)
    line.alignment = large ? .leading : .center
    line.isLayoutMarginsRelativeArrangement = true
    line.directionalLayoutMargins = .init(top: 8, leading: 14, bottom: 8, trailing: 14)
    return line
  }
  func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let event = visible[indexPath.section].events[indexPath.row]
    let cell = tableView.dequeueReusableCell(withIdentifier: ScheduleEventCell.identifier) as? ScheduleEventCell
      ?? ScheduleEventCell(style: .default, reuseIdentifier: ScheduleEventCell.identifier)
    let id = event["id"] as? String ?? ""
    let round = event["round"] as? String ?? ""
    cell.render(event, round: DisplayFormat.roundName(round), roundCode: round,
                isMine: myEvents.contains(id), followed: followedEvents.contains(id),
                expanded: expandedEventID == id, followedHeats: followedHeats,
                onToggle: { [weak self] in self?.toggle(id) },
                onEvent: { [weak self] in self?.onEvent?(id) },
                onTotalResults: { [weak self] in self?.onTotalResults?(id) },
                onHeat: { [weak self] heat in self?.onHeat?(id, heat) })
    return cell
  }
  private func indexPath(for id: String) -> IndexPath? {
    for (section, group) in visible.enumerated() {
      if let row = group.events.firstIndex(where: { $0["id"] as? String == id }) {
        return IndexPath(row: row, section: section)
      }
    }
    return nil
  }
  private func toggle(_ id: String) {
    guard let tableView, let index = indexPath(for: id) else { return }
    let previous = expandedEventID.flatMap(indexPath(for:))
    expandedEventID = expandedEventID == id ? nil : id
    tableView.reloadRows(at: [index] + [previous].compactMap { $0 }.filter { $0 != index },
                         with: UIAccessibility.isReduceMotionEnabled ? .none : .fade)
    if UIAccessibility.isVoiceOverRunning {
      UIAccessibility.post(notification: .layoutChanged,
                           argument: (tableView.cellForRow(at: index) as? ScheduleEventCell)?.headerButton)
    }
  }
  func tableView(_ tableView: UITableView,
                 contextMenuConfigurationForRowAt indexPath: IndexPath,
                 point: CGPoint) -> UIContextMenuConfiguration? {
    let event = visible[indexPath.section].events[indexPath.row]
    guard let id = event["id"] as? String else { return nil }
    let hasResults = event["hasResults"] as? Bool == true
    return UIContextMenuConfiguration(
      identifier: [id, hasResults ? "results" : "heats"] as NSArray,
      previewProvider: { [weak self] in
        hasResults ? self?.onPreviewTotalResults?(id) : self?.onPreviewEvent?(id)
      }, actionProvider: { [weak self] _ in
        var actions: [UIAction] = []
        if hasResults {
          actions.append(UIAction(title: "Gesamtergebnis", image: UIImage(systemName: "list.number")) { _ in
            self?.onTotalResults?(id)
          })
        }
        actions.append(UIAction(title: "Alle Läufe", image: UIImage(systemName: "rectangle.grid.1x2")) { _ in
          self?.onEvent?(id)
        })
        return UIMenu(children: actions)
      })
  }
  func tableView(_ tableView: UITableView,
                 willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration,
                 animator: UIContextMenuInteractionCommitAnimating) {
    guard let target = configuration.identifier as? [String], target.count == 2 else { return }
    animator.addCompletion { [weak self] in
      if target[1] == "results" { self?.onTotalResults?(target[0]) }
      else { self?.onEvent?(target[0]) }
    }
  }

}

private final class ScheduleEventCell: UITableViewCell {
  static let identifier = "schedule-event"
  private let body = UIStackView()
  private(set) var headerButton: UIButton?

  override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
    super.init(style: style, reuseIdentifier: reuseIdentifier)
    selectionStyle = .none
    isAccessibilityElement = false
    body.axis = .vertical
    body.translatesAutoresizingMaskIntoConstraints = false
    contentView.addSubview(body)
    NSLayoutConstraint.activate([
      body.topAnchor.constraint(equalTo: contentView.topAnchor),
      body.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
      body.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
      body.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
    ])
  }
  required init?(coder: NSCoder) { fatalError() }

  func render(_ event: MeetSchedulePage.Fields, round: String, roundCode: String,
              isMine: Bool, followed: Bool, expanded: Bool, followedHeats: Set<String>,
              onToggle: @escaping () -> Void, onEvent: @escaping () -> Void,
              onTotalResults: @escaping () -> Void, onHeat: @escaping (String) -> Void) {
    body.arrangedSubviews.forEach { $0.removeFromSuperview() }
    let number = "WK \(event["number"] ?? "–")"
    let rawName = event["name"] as? String ?? ""
    let specificFinal = DisplayFormat.extractFinalLabel(eventName: rawName, round: roundCode)
    let roundText = specificFinal ?? round
    var name = DisplayFormat.cleanEventName(rawName)
    if let specificFinal, specificFinal != "Finale" {
      name = name.replacingOccurrences(of: " (\(specificFinal))", with: "")
    }
    if let gender = ["F": "w", "M": "m", "X": "mixed"][event["gender"] as? String ?? ""],
       DisplayFormat.normalizeGender(rawName).lowercased() == rawName.lowercased() {
      name += " \(gender)"
    }
    let time = event["daytime"] as? String
    let heats = event["heats"] as? [MeetSchedulePage.Fields] ?? []
    let running = event["state"] as? String == "running"
    let finished = event["state"] as? String == "finished"
    let hasResults = event["hasResults"] as? Bool == true
    let status: String? = running ? "Läuft" : (finished ? "Beendet" : nil)
    let followText = isMine ? "Eigener Start" : (followed ? "Gefolgt" : nil)
    let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
    let title = scheduleLabel(name, style: .subheadline, color: finished ? DS.Color.inkSecondary : DS.Color.inkPrimary,
                              weight: .semibold)
    let roundLabel = scheduleLabel(roundText, style: .caption1,
                                   color: !finished && specificFinal != nil ? DS.Color.live.ink : DS.Color.inkSecondary)
    let meta = [roundLabel] + (followText.map { text in
      [scheduleLabel(text, style: .caption1, color: isMine ? DS.Color.positive.ink : DS.Color.accent.ink)]
    } ?? [])
    let timing = [time.map { scheduleLabel($0, style: .subheadline, weight: .semibold, mono: true) },
                  status.map { scheduleLabel($0, style: .caption1, color: running ? DS.Color.live.ink : DS.Color.inkSecondary) }]
      .compactMap { $0 }
    let wkLabel = scheduleLabel(number, style: .caption1, color: DS.Color.inkSecondary, weight: .bold, mono: true)
    let chevron = UIImageView(image: UIImage(systemName: expanded ? "chevron.up" : "chevron.down"))
    chevron.tintColor = DS.Color.inkSecondary
    for view in [wkLabel, chevron] + meta + timing {
      view.setContentHuggingPriority(.required, for: .horizontal)
      view.setContentCompressionResistancePriority(.required, for: .horizontal)
    }
    if !large {
      title.numberOfLines = 1
      title.adjustsFontSizeToFitWidth = true
      title.minimumScaleFactor = 0.85
      (meta + timing + [wkLabel]).forEach { $0.numberOfLines = 1 }
    }
    let details = scheduleStack(large ? meta : meta + [UIView()], axis: large ? .vertical : .horizontal, spacing: 6)
    details.alignment = large ? .leading : .firstBaseline
    let primary = scheduleStack([title, details], spacing: 3)
    primary.setContentHuggingPriority(.defaultLow, for: .horizontal)
    let right = scheduleStack(timing, spacing: 2)
    right.alignment = large ? .leading : .trailing
    if timing.isEmpty { right.isHidden = true }
    let row = scheduleStack([wkLabel, primary, right, chevron], axis: large ? .vertical : .horizontal, spacing: 9)
    row.alignment = large ? .leading : .center
    row.isLayoutMarginsRelativeArrangement = true
    row.directionalLayoutMargins = .init(top: 10, leading: 14, bottom: 10, trailing: 14)
    row.isUserInteractionEnabled = false

    let button = UIButton(type: .custom)
    headerButton = button
    button.accessibilityIdentifier = "schedule-event-\(event["id"] ?? "")"
    button.accessibilityLabel = [number, name, roundText, followText, time, status].compactMap { $0 }.joined(separator: ", ")
    button.accessibilityValue = expanded ? "Aufgeklappt" : "Zugeklappt"
    button.addAction(UIAction { _ in onToggle() }, for: .touchUpInside)
    button.addSubview(row)
    row.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      row.topAnchor.constraint(equalTo: button.topAnchor), row.bottomAnchor.constraint(equalTo: button.bottomAnchor),
      row.leadingAnchor.constraint(equalTo: button.leadingAnchor), row.trailingAnchor.constraint(equalTo: button.trailingAnchor),
      button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
    ])
    body.addArrangedSubview(button)
    backgroundColor = running ? DS.Color.live.softFill : DS.Color.surface
    guard expanded else { return }

    let rule = UIView()
    rule.backgroundColor = DS.Color.borderSubtle
    rule.heightAnchor.constraint(equalToConstant: DS.hairline(for: traitCollection)).isActive = true
    body.addArrangedSubview(rule)
    let drawer = scheduleStack([], spacing: 6)
    drawer.backgroundColor = DS.Color.surfaceSubtle
    drawer.isLayoutMarginsRelativeArrangement = true
    drawer.directionalLayoutMargins = .init(top: 6, leading: 14, bottom: 6, trailing: 14)
    let cubes = heats.compactMap { heat -> UIButton? in
      guard let id = heat["id"] as? String else { return nil }
      let state = heat["state"] as? String ?? "scheduled"
      let number = "\(heat["number"] ?? "–")"
      let followed = followedHeats.contains(id)
      let cube = DS.heatCube(number: number, state: state, followed: followed, traits: traitCollection) { onHeat(id) }
      if state == "finished" {
        cube.backgroundColor = DS.Color.surface
        if !followed { DS.applyBorder(to: cube, tint: DS.Color.borderSubtle, traits: traitCollection) }
      }
      cube.accessibilityLabel = ["Lauf \(number)", heat["daytime"] as? String, DisplayFormat.heatStateName(state),
                                 followed ? "Gefolgt" : nil].compactMap { $0 }.joined(separator: ", ")
      return cube
    }
    if !cubes.isEmpty { drawer.addArrangedSubview(scheduleRail(cubes, height: 32, traits: traitCollection)) }
    func action(_ title: String, icon: String, primary: Bool, handler: @escaping () -> Void) -> UIButton {
      var config = UIButton.Configuration.plain()
      config.image = UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 13))
      config.imagePadding = 6
      config.contentInsets = .init(top: 7, leading: 11, bottom: 7, trailing: 11)
      config.baseForegroundColor = primary ? DS.Color.accent.ink : DS.Color.inkSecondary
      if !large { config.titleLineBreakMode = .byClipping }
      var text = AttributedString(title)
      text.font = UIFont.preferredFont(forTextStyle: .footnote)
      config.attributedTitle = text
      let button = UIButton(configuration: config, primaryAction: UIAction { _ in handler() })
      button.titleLabel?.numberOfLines = large ? 0 : 1
      button.setContentHuggingPriority(.required, for: .horizontal)
      button.setContentCompressionResistancePriority(.required, for: .horizontal)
      button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
      return button
    }
    let all = action("Alle Läufe", icon: "rectangle.grid.1x2", primary: false, handler: onEvent)
    let actions = (hasResults ? [action("Gesamtergebnis", icon: "list.number", primary: true, handler: onTotalResults)] : []) + [all]
    let actionRow = scheduleStack(large ? actions : actions + [UIView()], axis: large ? .vertical : .horizontal, spacing: 6)
    actionRow.alignment = large ? .fill : .center
    drawer.addArrangedSubview(actionRow)
    body.addArrangedSubview(drawer)
  }
}

private func liveJumpButton(number: String, isRunning: Bool, traits: UITraitCollection,
                            handler: @escaping () -> Void) -> UIButton {
  let signal = isRunning ? DS.Color.live : DS.Color.accent
  var config = UIButton.Configuration.plain()
  config.buttonSize = .mini
  config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 9, bottom: 4, trailing: 9)
  var title = AttributedString(isRunning ? "● WK \(number)" : "↓ WK \(number)")
  title.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(
    for: UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .bold))
  title.foregroundColor = signal.ink
  config.attributedTitle = title

  var bg = UIBackgroundConfiguration.clear()
  bg.backgroundColor = signal.softFill
  bg.strokeColor = signal.border
  bg.strokeWidth = 1 / max(traits.displayScale, 1)
  bg.cornerRadius = 999
  config.background = bg

  let button = UIButton(configuration: config, primaryAction: UIAction { _ in handler() })
  button.accessibilityIdentifier = "schedule-jump-live"
  button.accessibilityLabel = isRunning ? "Zum laufenden Wettkampf \(number) springen" : "Zum nächsten Wettkampf \(number) springen"
  button.setContentHuggingPriority(.required, for: .horizontal)
  button.setContentCompressionResistancePriority(.required, for: .horizontal)
  return button
}

private func scheduleLabel(_ value: String, style: UIFont.TextStyle, color: UIColor = .label,
                           weight: UIFont.Weight = .regular, mono: Bool = false) -> UILabel {
  DS.label(value, style: style, weight: weight, color: color, mono: mono)
}

private func scheduleStack(_ views: [UIView], axis: NSLayoutConstraint.Axis = .vertical, spacing: CGFloat = 0) -> UIStackView {
  DS.stack(views, axis: axis, spacing: spacing)
}

private func scheduleChip(_ title: String, count: Int? = nil, selected: Bool = false, secondary: Bool = false,
                          trailingImage: String? = nil, traits: UITraitCollection,
                          handler: @escaping () -> Void) -> UIButton {
  let label = count.map { "\(title) \($0)" } ?? title
  let trailingIcon = trailingImage.flatMap { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)) }
  return DS.chip(label, tier: secondary ? .secondary : .primary, selected: selected,
                 trailingIcon: trailingIcon, traits: traits, action: handler)
}

private func scheduleRail(_ buttons: [UIButton], height: CGFloat = 32, spacing: CGFloat = 6,
                          traits: UITraitCollection) -> UIScrollView {
  DS.rail(buttons, minHeight: height, spacing: spacing)
}
