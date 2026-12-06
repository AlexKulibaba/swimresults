import UIKit

/// Start-sheet preview: one tappable card per heat, with the current lane list inside.
final class HeatsOverviewController: UITableViewController {
  typealias Fields = [String: Any]
  private let load: () -> Fields?
  private let isFollowed: (Fields) -> Bool
  var onHeat: ((String) -> Void)?
  var onPreviewHeat: ((String) -> UIViewController?)?
  private var followedOnly = false

  private let header = UIStackView()
  private var lastProjection: NSDictionary?
  private var heats: [Fields] = []
  private var tick: Timer?

  init(load: @escaping () -> Fields?, isFollowed: @escaping (Fields) -> Bool) {
    self.load = load
    self.isFollowed = isFollowed
    super.init(style: .plain)
    title = "Läufe"
  }
  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    tableView.backgroundColor = DS.Color.canvas
    tableView.separatorStyle = .none
    tableView.estimatedRowHeight = 250
    header.axis = .vertical
    header.spacing = 6
    header.isLayoutMarginsRelativeArrangement = true
    header.directionalLayoutMargins = .init(top: 14, leading: 16, bottom: 10, trailing: 16)
    tableView.tableHeaderView = header
    registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitHorizontalSizeClass.self]) {
      (controller: HeatsOverviewController, _) in controller.tableView.reloadData()
    }
    refresh()
  }
  deinit { tick?.invalidate() }
  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    refresh()
    tick?.invalidate()
    tick = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
  }
  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    tick?.invalidate()
    tick = nil
  }
  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    sizeHeader()
  }

  func refresh(force: Bool = false) {
    guard isViewLoaded else { return }
    let data = load()
    let snapshot = data.map { $0 as NSDictionary }
    let nextHeats = data?["heats"] as? [Fields] ?? []
    let followedIndexes = nextHeats.indices.filter { (nextHeats[$0]["lanes"] as? [Fields] ?? []).contains { lane in
      let swimmer = lane["swimmer"] as? Fields ?? [:]; return lane["status"] as? String != "WDR" && isFollowed(swimmer)
    }}
    let resetFollowedOnly = followedIndexes.isEmpty && followedOnly
    if resetFollowedOnly { followedOnly = false }
    guard force || resetFollowedOnly || snapshot != lastProjection || header.arrangedSubviews.isEmpty else { return }
    lastProjection = snapshot
    header.arrangedSubviews.forEach { $0.removeFromSuperview() }
    heats = nextHeats
    if let event = data?["event"] as? Fields {
      let round = event["round"] as? String ?? ""
      let roundName = DisplayFormat.roundName(round)
      let date = Self.iso.date(from: event["date"] as? String ?? "").map(Self.german.string(from:))
      let name = DisplayFormat.cleanEventName(event["name"] as? String ?? "")
      let heading = DS.label(name, style: .title2, weight: .bold)
      heading.accessibilityIdentifier = "heats-title"
      heading.accessibilityTraits.insert(.header)
      header.addArrangedSubview(heading)
      let pill = DS.badge(roundName, tone: round == "FIN" ? .amber : .neutral)
      let metadata = DS.stack([pill, DS.label(["WK \(event["number"] ?? "–")", "Abschnitt \(event["session"] ?? "–")", date].compactMap{$0}.joined(separator: " · "), style: .caption1, weight: .semibold, color: .secondaryLabel), UIView()], horizontal: true, spacing: 8)
      metadata.alignment = .center
      header.addArrangedSubview(metadata)
    }
    if heats.count > 1 {
      let railIndexes = followedOnly ? followedIndexes : Array(heats.indices)
      var cubes: [UIView] = []
      for index in railIndexes {
        let heat = heats[index], state = heat["state"] as? String ?? "scheduled"
        let button = DS.heatCube(number: "\(heat["number"] ?? index + 1)", state: state, followed: followedIndexes.contains(index), traits: traitCollection) { [weak self] in
          guard let self else { return }; UISelectionFeedbackGenerator().selectionChanged()
          let rows = self.visibleHeatIndexes
          guard let row = rows.firstIndex(of: index) else { return }
          tableView.scrollToRow(at: IndexPath(row: row, section: 0), at: .top, animated: true)
        }
        cubes.append(button)
      }
      header.addArrangedSubview(DS.rail(cubes, minHeight: 28, spacing: 6))
    }
    if !followedIndexes.isEmpty {
      let chip = DS.chip("Nur Gefolgte", tier: .secondary, selected: followedOnly, traits: traitCollection) { [weak self] in
        guard let self else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        followedOnly.toggle()
        refresh(force: true)
      }
      var chips = [chip]
      if followedOnly {
        chips.insert(DS.filterResetChip(traits: traitCollection, identifier: "heats-reset") { [weak self] in
          self?.followedOnly = false
          self?.refresh(force: true)
        }, at: 0)
      }
      header.addArrangedSubview(DS.rail(chips, identifier: "heats-filters", minHeight: 28))
    }
    if heats.isEmpty {
      header.addArrangedSubview(DS.label(data == nil ? "Wettkampf nicht gefunden."
        : "Für diesen Wettkampf sind noch keine Läufe eingeteilt.", style: .body, color: .secondaryLabel))
    }
    tableView.reloadData()
    sizeHeader()
  }

  private func sizeHeader() {
    let width = tableView.bounds.width
    guard width > 0 else { return }
    let size = header.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required,
                                              verticalFittingPriority: .fittingSizeLevel)
    let fitted = CGSize(width: width, height: ceil(size.height))
    if header.frame.size != fitted {
      header.frame.size = fitted
      tableView.tableHeaderView = header
    }
  }
  private var visibleHeatIndexes: [Int] { heats.indices.filter { index in !followedOnly || (heats[index]["lanes"] as? [Fields] ?? []).contains { lane in let swimmer = lane["swimmer"] as? Fields ?? [:]; return lane["status"] as? String != "WDR" && isFollowed(swimmer) } } }
  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { visibleHeatIndexes.count }
  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let cell = tableView.dequeueReusableCell(withIdentifier: OverviewHeatCell.identifier) as? OverviewHeatCell
      ?? OverviewHeatCell(style: .default, reuseIdentifier: OverviewHeatCell.identifier)
    cell.render(heats[visibleHeatIndexes[indexPath.row]], traits: traitCollection, isFollowed: isFollowed)
    return cell
  }
  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    if let id = heats[visibleHeatIndexes[indexPath.row]]["id"] as? String { onHeat?(id) }
  }
  override func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
    let heat = heats[visibleHeatIndexes[indexPath.row]]; guard let id = heat["id"] as? String else { return nil }
    return UIContextMenuConfiguration(identifier: id as NSString, previewProvider: { [weak self] in self?.onPreviewHeat?(id) }) { _ in
      UIMenu(children: [UIAction(title: "Lauf öffnen") { [weak self] _ in self?.onHeat?(id) }])
    }
  }
  override func tableView(_ tableView: UITableView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionCommitAnimating) {
    guard let id = configuration.identifier as? String else { return }; animator.addCompletion { [weak self] in self?.onHeat?(id) }
  }
  private static let iso = dateFormat("yyyy-MM-dd", locale: "en_US_POSIX")
  private static let german = dateFormat("EEE, dd.MM.", locale: "de_DE")
  private static func dateFormat(_ format: String, locale: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: locale)
    formatter.dateFormat = format
    return formatter
  }
}

private final class OverviewHeatCell: UITableViewCell {
  typealias Fields = HeatsOverviewController.Fields
  static let identifier = "heat-overview"
  private let card = DS.card()

  override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
    super.init(style: style, reuseIdentifier: reuseIdentifier)
    backgroundColor = .clear
    card.axis = .vertical
    contentView.addSubview(card)
    card.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
      card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
      card.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
      card.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
    ])
    isAccessibilityElement = true
    accessibilityTraits = .button
  }
  required init?(coder: NSCoder) { fatalError() }
  override func setHighlighted(_ highlighted: Bool, animated: Bool) {
    super.setHighlighted(highlighted, animated: animated)
    card.backgroundColor = highlighted ? DS.Color.surfacePressed : DS.Color.surface
  }

  func render(_ heat: Fields, traits: UITraitCollection, isFollowed: (Fields) -> Bool) {
    card.arrangedSubviews.forEach { $0.removeFromSuperview() }
    let number = "\(heat["number"] ?? "–")"
    let heading = "Lauf \(number) / \(heat["heatCount"] ?? "–")"
    let time = (heat["daytime"] as? String).map { "ca. \($0) Uhr" }
    let state = heat["state"] as? String ?? ""
    let finished = state == "finished"
    let stateName = DisplayFormat.heatStateName(state)
    let running = state == "running"
    let large = traits.preferredContentSizeCategory.isAccessibilityCategory
    let columns = traits.horizontalSizeClass == .regular && !large
    let title = DS.label(heading, style: .headline, weight: .bold)
    let meta = [time].compactMap { $0 }.joined(separator: " · ")
    let header = inset([], vertical: 9)
    header.backgroundColor = running ? DS.Color.live.softFill : DS.Color.surfaceSubtle
    card.borderTint = running ? DS.Color.live.border : DS.Color.borderSubtle
    let status = DS.label("● \(stateName)", style: .caption1, weight: .semibold,
                           color: running ? DS.Color.live.ink : finished ? DS.Color.inkMuted : DS.Color.inkSecondary)
    let relay = heat["teams"] is [Fields]
    let lanes = (heat["teams"] ?? heat["lanes"]) as? [Fields] ?? []
    let followedCount = lanes.filter { lane in let swimmer = lane["swimmer"] as? Fields ?? [:]; return lane["status"] as? String != "WDR" && isFollowed(swimmer) }.count
    let provisional = heat["resultStatus"] as? String == "provisional" ? [DS.badge("Vorläufig", tone: .amber)] : []
    let titleRow = DS.stack([title, DS.stack([status] + provisional + (followedCount > 0 ? [DS.badge("◈ \(followedCount)", tone: .blue, mono: true)] : []) + [UIView()], horizontal: true, spacing: 8)], spacing: 3)
    header.addArrangedSubview(titleRow)
    header.addArrangedSubview(DS.label(meta, style: .caption1, weight: .semibold, color: finished ? .tertiaryLabel : .secondaryLabel))
    card.addArrangedSubview(header)
    let timeColumn = finished ? "Ergebnis" : "Meldezeit"
    accessibilityIdentifier = "heat-overview-\(number)"
    accessibilityLabel = [heading, meta, lanes.isEmpty ? "Keine Bahnen belegt" : "\(lanes.count) \(lanes.count == 1 ? "Bahn" : "Bahnen")"]
      .joined(separator: ", ")
    accessibilityValue = lanes.map { lane in
      let swimmer = lane["swimmer"] as? Fields ?? [:]
      let name = relay ? DisplayFormat.relayName(lane) : "\(swimmer["lastName"] ?? ""), \(swimmer["firstName"] ?? "")"
      let code = lane["status"] as? String
      let ticks = lane[finished ? "swimTime" : "entryTime"] as? Int
      let time = DisplayFormat.statusDisplay(code) ?? DisplayFormat.time(ticks)
      return "Bahn \(lane["lane"] ?? "–"): \(name) \(time)"
    }.joined(separator: ". ")
    if lanes.isEmpty {
      card.addArrangedSubview(inset([DS.label("Keine Bahnen belegt", style: .footnote, color: .secondaryLabel)], vertical: 10))
      return
    }
    if !large {
      let labels = relay ? ["Bahn", "Staffel", timeColumn] : columns ? ["Bahn", "Name", "Jg.", "Verein", timeColumn] : ["Bahn", "Name · Verein", timeColumn]
      let views = labels.enumerated().map { index, text in
        DS.label(text, style: .caption2, weight: .bold, color: .secondaryLabel, mono: index == 0)
      }
      card.addArrangedSubview(line(views, columns: columns && !relay, vertical: 6))
    }
    for lane in lanes {
      let swimmer = lane["swimmer"] as? Fields ?? [:]
      let code = lane["status"] as? String
      let followed = !relay && code != "WDR" && isFollowed(swimmer)
      let name = relay ? DisplayFormat.relayName(lane) : "\(swimmer["lastName"] ?? ""), \(swimmer["firstName"] ?? "")"
      let year = swimmer["jahrgang"].flatMap { ($0 as? Int).map(String.init) }
      let club = lane["club"] as? String ?? ""
      let ticks = lane[finished ? "swimTime" : "entryTime"] as? Int
      let time = DisplayFormat.statusDisplay(code) ?? DisplayFormat.time(ticks)
      let number = "\(lane["lane"] ?? "–")"
      let laneLabel = DS.label(large ? "Bahn \(number)" : number, style: .footnote, weight: .bold, color: .secondaryLabel, mono: true)
      let nameLabel = DS.label(name + (followed ? "  ◈" : ""), style: .footnote, weight: followed ? .bold : .semibold)
      let timeLabel = DS.label(large ? "\(timeColumn): \(time)" : time, style: .footnote, weight: finished ? .bold : .regular,
                                color: code == nil ? (finished ? DS.Color.inkSecondary : DS.Color.inkPrimary) : DS.Color.danger.ink, mono: true)
      let row: UIStackView
      if relay {
        row = large ? inset([laneLabel, nameLabel, timeLabel], vertical: 8) : line([laneLabel, nameLabel, timeLabel], columns: false, vertical: 7)
      } else if columns {
        row = line([laneLabel, nameLabel, DS.label(year ?? "–", style: .caption1, color: .secondaryLabel, mono: true),
                    DS.label(club, style: .caption1, color: .secondaryLabel), timeLabel], columns: true, vertical: 7)
      } else {
        let meta = [year, club.isEmpty ? nil : club].compactMap { $0 }.joined(separator: " · ")
        let main = DS.stack([nameLabel, DS.label(meta, style: .caption1, color: .secondaryLabel)], spacing: 2)
        row = large ? inset([laneLabel, main, timeLabel], vertical: 8) : line([laneLabel, main, timeLabel], columns: false, vertical: 7)
      }
      let separator = UIView()
      separator.backgroundColor = DS.Color.borderSubtle
      separator.heightAnchor.constraint(equalToConstant: 1 / max(traits.displayScale, 1)).isActive = true
      card.addArrangedSubview(separator)
      if followed { row.backgroundColor = DS.Color.accent.softFill }
      card.addArrangedSubview(row)
    }
  }

  private func inset(_ views: [UIView], horizontal: Bool = false, vertical: CGFloat) -> UIStackView {
    let stack = DS.stack(views, horizontal: horizontal, spacing: horizontal ? 8 : 3)
    stack.isLayoutMarginsRelativeArrangement = true
    stack.directionalLayoutMargins = .init(top: vertical, leading: 12, bottom: vertical, trailing: 12)
    return stack
  }
  private func line(_ views: [UIView], columns: Bool, vertical: CGFloat) -> UIStackView {
    let stack = inset(views, horizontal: true, vertical: vertical)
    stack.alignment = .top
    views[0].widthAnchor.constraint(equalToConstant: 31).isActive = true
    views.last?.widthAnchor.constraint(equalToConstant: 84).isActive = true
    (views.last as? UILabel)?.textAlignment = effectiveUserInterfaceLayoutDirection == .rightToLeft ? .left : .right
    if columns {
      views[2].widthAnchor.constraint(equalToConstant: 44).isActive = true
      views[3].widthAnchor.constraint(equalTo: views[1].widthAnchor, multiplier: 0.7).isActive = true
    }
    return stack
  }
}
