import UIKit

/// The schedule uses reusable table cells so a full meet doesn't have to lay out every event at once.
final class MeetSchedulePage: NSObject, UITableViewDataSource, UITableViewDelegate {
  typealias Fields = [String: Any]

  let header = UIStackView()
  var onFilter: (() -> Void)?
  var onEvent: ((String) -> Void)?
  var onPreviewEvent: ((String) -> UIViewController?)?
  var onHeat: ((String, String) -> Void)?

  private enum Filter: Hashable { case session, status, round, gender, stroke, followed }
  private var filters: [Filter: String] = [:]
  private var rails: [String: UIScrollView] = [:]
  private var lastProjection: NSDictionary?
  private var visible: [Group] = []
  private var followedCounts: [String: Int] = [:]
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
    var followedSwimmers: [String: Set<String>] = [:]
    var ownEvents = Set<String>()
    for swim in meet.swims {
      let isFollowed = direct.contains(swim.swimmerId)
      if swim.swimmerId == myID && swim.status != "WDR" {
        ownEvents.insert(swim.eventId)
      }
      if isFollowed || swim.swimmerId == myID || clubNames.contains(swim.club) {
        followedEvents.insert(swim.eventId)
      }
      if isFollowed && swim.swimmerId != myID && swim.status != "WDR" {
        followedSwimmers[swim.eventId, default: []].insert(swim.swimmerId)
      }
    }
    let counts = followedSwimmers.mapValues(\.count)
    let strokeByID = Dictionary(meet.events.map { ($0.id, $0.stroke) }, uniquingKeysWith: { first, _ in first })
    let state: NSDictionary = ["groups": groups, "followed": followedEvents.sorted(), "own": ownEvents.sorted(),
                               "counts": counts, "strokes": strokeByID, "total": meet.events.count,
                               "typeSize": table.traitCollection.preferredContentSizeCategory.rawValue]
    guard state != lastProjection else { return }
    lastProjection = state
    followedCounts = counts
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

    let offsets = rails.mapValues(\.contentOffset)
    rails.removeAll()
    header.arrangedSubviews.forEach { $0.removeFromSuperview() }
    let traits = table.traitCollection

    // Header: Title + counter + inline reset (when filtered) + live jump button (● WK X).
    let title = scheduleLabel("Wettkampffolge", style: .title1, weight: .heavy)
    title.accessibilityTraits.insert(.header)
    let countText = filters.isEmpty ? "\(meet.events.count)" : "\(visible.reduce(0) { $0 + $1.events.count }) / \(meet.events.count)"
    let counter = scheduleLabel(countText, style: .footnote, color: .secondaryLabel, weight: .semibold, mono: true)
    counter.accessibilityIdentifier = "schedule-count"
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
        self?.tableView?.scrollToRow(at: jump.indexPath, at: .middle, animated: true)
      }
      headingItems.append(jumpBtn)
    }
    let heading = scheduleStack(headingItems, axis: .horizontal, spacing: 8)
    heading.alignment = .center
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
      if let menuButton = secondaryFilterMenuButton(rounds: rounds, genders: genders, strokes: strokes, traits: traits) {
        quick.append(menuButton)
      }
      rail("Status, Runde und Geschlecht", quick, offsets, height: 28, traits: traits)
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
                                         strokes: [(String, String)], traits: UITraitCollection) -> UIButton? {
    var sections: [UIMenuElement] = []

    let statusActions = [
      menuAction("Offen / Läuft", filter: .status, value: "open"),
      menuAction("Beendet", filter: .status, value: "finished"),
    ]
    sections.append(UIMenu(title: "Status", options: .displayInline, children: statusActions))

    var roundActions: [UIAction] = []
    if rounds.contains("FIN") { roundActions.append(menuAction("Finals", filter: .round, value: "FIN")) }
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

    if strokes.count > 1 {
      sections.append(UIMenu(title: "Lage", options: .displayInline,
                             children: strokes.map { menuAction($0.1, filter: .stroke, value: $0.0) }))
    }

    guard !sections.isEmpty else { return nil }

    let activeSecondary = (filters[.status] == "finished" ? 1 : 0)
      + (filters[.round] == "PRE" ? 1 : 0)
      + (filters[.gender] != nil ? 1 : 0)
      + (filters[.stroke] != nil ? 1 : 0)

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
    let meta = scheduleLabel([date, group.time.map { "\($0) Uhr" }].compactMap { $0 }.joined(separator: " · "),
                             style: .footnote, color: .secondaryLabel, mono: true)
    let line = scheduleStack([title, UIView(), meta], axis: .horizontal, spacing: 6)
    line.alignment = .center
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
                isMine: myEvents.contains(id), followed: followedCounts[id] ?? 0,
                onEvent: { [weak self] in self?.onEvent?(id) },
                onHeat: { [weak self] heat in self?.onHeat?(id, heat) })
    return cell
  }
  func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    if let id = visible[indexPath.section].events[indexPath.row]["id"] as? String { onEvent?(id) }
  }
  func tableView(_ tableView: UITableView,
                 contextMenuConfigurationForRowAt indexPath: IndexPath,
                 point: CGPoint) -> UIContextMenuConfiguration? {
    guard let id = visible[indexPath.section].events[indexPath.row]["id"] as? String else { return nil }
    return UIContextMenuConfiguration(
      identifier: indexPath as NSCopying,
      previewProvider: { [weak self] in self?.onPreviewEvent?(id) },
      actionProvider: { [weak self] _ in
        UIMenu(children: [
          UIAction(title: "Läufe öffnen", image: UIImage(systemName: "arrow.up.forward.app")) { _ in
            self?.onEvent?(id)
          },
        ])
      })
  }
  func tableView(_ tableView: UITableView,
                 willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration,
                 animator: UIContextMenuInteractionCommitAnimating) {
    guard let indexPath = configuration.identifier as? IndexPath,
          indexPath.section < visible.count,
          indexPath.row < visible[indexPath.section].events.count,
          let id = visible[indexPath.section].events[indexPath.row]["id"] as? String else { return }
    animator.addCompletion { [weak self] in self?.onEvent?(id) }
  }
}

private final class ScheduleEventCell: UITableViewCell {
  static let identifier = "schedule-event"
  private let body = UIStackView()

  override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
    super.init(style: style, reuseIdentifier: reuseIdentifier)
    body.axis = .vertical
    body.spacing = 8
    body.translatesAutoresizingMaskIntoConstraints = false
    contentView.addSubview(body)
    NSLayoutConstraint.activate([
      body.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
      body.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
      body.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
      body.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
    ])
  }
  required init?(coder: NSCoder) { fatalError() }

  func render(_ event: MeetSchedulePage.Fields, round: String, roundCode: String,
              isMine: Bool, followed: Int,
              onEvent: @escaping () -> Void, onHeat: @escaping (String) -> Void) {
    body.arrangedSubviews.forEach { $0.removeFromSuperview() }
    let number = "WK \(event["number"] ?? "–")"
    accessibilityIdentifier = "schedule-event-\(event["id"] ?? "")"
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

    let time = event["daytime"] as? String ?? "--:--"
    let heats = event["heats"] as? [MeetSchedulePage.Fields] ?? []
    let state = event["state"] as? String
    let running = state == "running"
    let finished = state == "finished"
    let hasResults = event["hasResults"] as? Bool == true
    let isFinal = roundCode == "FIN" || specificFinal != nil
    let status: String? = running ? "● Läuft" : (finished ? (hasResults ? "Ergebnisse ›" : "Beendet") : nil)
    let statusColor = running ? DS.Color.live.ink : (hasResults ? DS.Color.accent.ink : DS.Color.inkMuted)
    let heatCount = heats.isEmpty ? nil : (heats.count == 1 ? "1 Lauf" : "\(heats.count) Läufe")
    let followedText = followed > 0 ? "\(followed) gefolgt" : nil
    let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory

    let wkLabel = scheduleLabel(number, style: .caption1,
                                color: running ? DS.Color.live.ink : (finished ? DS.Color.inkMuted : DS.Color.inkSecondary),
                                weight: .bold, mono: true)
    let title = scheduleLabel(name, style: .subheadline,
                              color: finished ? .secondaryLabel : .label,
                              weight: .semibold)
    if !large {
      title.numberOfLines = 1
      title.adjustsFontSizeToFitWidth = true
      title.minimumScaleFactor = 0.85
    }

    var metaItems: [UIView] = [
      DS.badge(roundText, tone: finished ? .muted : (isFinal ? .amber : .neutral), mono: true),
    ]
    if let heatCount {
      metaItems.append(scheduleLabel(heatCount, style: .caption2,
                                     color: finished ? .tertiaryLabel : .secondaryLabel, weight: .medium, mono: true))
    }
    if isMine {
      metaItems.append(DS.badge("● Ich", tone: .green, mono: true))
    }
    if followed > 0 {
      metaItems.append(DS.badge("◈ \(followed)", tone: .blue, mono: true))
    }
    metaItems.append(UIView())
    let meta = scheduleStack(metaItems, axis: .horizontal, spacing: 5)
    meta.alignment = .center

    let primary = scheduleStack([title, meta], spacing: 4)
    var timing: [UIView] = [
      scheduleLabel(time, style: .subheadline, color: finished ? .secondaryLabel : .label, weight: .bold, mono: true),
    ]
    if let status {
      timing.append(scheduleLabel(status, style: .caption2, color: statusColor, weight: .semibold))
    }
    let right = scheduleStack(timing, spacing: 2)
    right.alignment = large ? .leading : .trailing
    right.setContentHuggingPriority(.required, for: .horizontal)
    right.setContentCompressionResistancePriority(.required, for: .horizontal)

    let row = scheduleStack([wkLabel, primary, right], axis: large ? .vertical : .horizontal, spacing: 9)
    row.alignment = large ? .fill : .top
    wkLabel.setContentHuggingPriority(.required, for: .horizontal)
    wkLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
    body.addArrangedSubview(row)
    backgroundColor = running ? DS.Color.live.softFill : DS.Color.surface

    // Keep the event accessible separately when its row also contains independent heat controls.
    let label = [number, name, roundText, heatCount, isMine ? "Eigener Start" : nil, followedText, time, status]
      .compactMap { $0 }.joined(separator: ", ")
    isAccessibilityElement = !running || heats.isEmpty
    accessibilityLabel = isAccessibilityElement ? label : nil
    accessibilityTraits = .button
    if running && !heats.isEmpty {
      let eventButton = UIButton(type: .custom)
      body.removeArrangedSubview(row)
      row.removeFromSuperview()
      row.isUserInteractionEnabled = false
      eventButton.accessibilityLabel = label
      eventButton.accessibilityIdentifier = accessibilityIdentifier
      eventButton.addSubview(row)
      row.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        row.topAnchor.constraint(equalTo: eventButton.topAnchor), row.bottomAnchor.constraint(equalTo: eventButton.bottomAnchor),
        row.leadingAnchor.constraint(equalTo: eventButton.leadingAnchor), row.trailingAnchor.constraint(equalTo: eventButton.trailingAnchor),
        eventButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
      ])
      eventButton.addAction(UIAction { _ in onEvent() }, for: .touchUpInside)
      body.addArrangedSubview(eventButton)

      let cubes = heats.compactMap { heat -> UIButton? in
        guard let id = heat["id"] as? String else { return nil }
        let heatState = heat["state"] as? String
        let number = "\(heat["number"] ?? "–")"
        let cube = DS.heatCube(number: number, state: heatState ?? "scheduled", traits: traitCollection) { onHeat(id) }
        cube.accessibilityLabel = ["Lauf \(number)", heat["daytime"] as? String,
                                   heatState == "running" ? "läuft" : (heatState == "finished" ? "beendet" : "geplant")]
          .compactMap { $0 }.joined(separator: ", ")
        return cube
      }
      body.addArrangedSubview(scheduleRail(cubes, height: 28, spacing: 5, traits: traitCollection))
    }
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
