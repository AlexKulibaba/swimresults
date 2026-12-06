import UIKit

final class TotalResultsViewController: UITableViewController {
  typealias Fields = [String: Any]
  enum Highlight: Int { case none, followed, own }

  private let load: () -> Fields?
  private let highlight: (Fields) -> Highlight
  private let isReplaying: () -> Bool
  var onSwim: ((String) -> Void)?
  var onProfile: ((Fields) -> Void)?
  var onHeat: ((String) -> Void)?

  private let header = DS.stack([], spacing: 8)
  private var rail: UIScrollView?
  private var lastSnapshot: NSDictionary?
  private var selectedGroups: Set<String> = []
  private var followedOnly = false
  private var sections: [(group: String, rows: [Fields])] = []
  private var medals = false
  private var tick: Timer?

  private static let shortEventDate = Date.ISO8601FormatStyle().year().month().day()
  private static let eventDateLabel = Date.FormatStyle(date: .omitted, time: .omitted, locale: Locale(identifier: "de_DE"),
                                                       timeZone: .gmt).day().month(.abbreviated)

  init(load: @escaping () -> Fields?, highlight: @escaping (Fields) -> Highlight,
       isReplaying: @escaping () -> Bool) {
    self.load = load
    self.highlight = highlight
    self.isReplaying = isReplaying
    super.init(style: .plain)
    title = "Gesamtergebnis"
  }
  required init?(coder: NSCoder) { fatalError() }
  deinit { tick?.invalidate() }

  override func viewDidLoad() {
    super.viewDidLoad()
    tableView.backgroundColor = DS.Color.canvas
    tableView.separatorStyle = .none
    tableView.estimatedRowHeight = 76
    tableView.rowHeight = UITableView.automaticDimension
    header.isLayoutMarginsRelativeArrangement = true
    header.directionalLayoutMargins = .init(top: 14, leading: 16, bottom: 12, trailing: 16)
    tableView.tableHeaderView = header
    registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
      (controller: TotalResultsViewController, _) in controller.refresh(force: true)
    }
    refresh()
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    refresh()
    tick?.invalidate()
    tick = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
      guard let self, !isReplaying() else { return }
      refresh()
    }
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
    let projection = load() ?? [:]
    let event = projection["event"] as? Fields
    let all = projection[(event?["isRelay"] as? Bool == true) ? "teams" : "rows"] as? [Fields] ?? []
    let marks = all.map(highlight)
    let snapshot: NSDictionary = ["projection": projection, "highlights": marks.map(\.rawValue)]
    guard force || snapshot != lastSnapshot else { return }
    lastSnapshot = snapshot
    let groups = (projection["groups"] as? [Fields] ?? []).compactMap { group -> (name: String, kind: EventResultRanking.GroupKind)? in
      guard let name = group["name"] as? String, let rawKind = group["kind"] as? String,
            let kind = EventResultRanking.GroupKind(rawValue: rawKind) else { return nil }
      return kind == .open ? nil : (name, kind)
    }
    selectedGroups.formIntersection(groups.map(\.name))
    let hasFollowed = marks.contains { $0 != .none }
    if !hasFollowed { followedOnly = false }
    let isOver = event?["isOver"] as? Bool == true
    let rankings: [(name: String, rows: [Fields])] = selectedGroups.isEmpty
      ? [(EventResultRanking.open, all)]
      : groups.filter { selectedGroups.contains($0.name) }.map {
        ($0.name, EventResultRanking.ranked(all, group: $0.name, kind: $0.kind, isOver: isOver))
      }
    // Rank each group independently before applying the followed filter.
    let visible = rankings.map { ranking in
      (name: ranking.name, rows: followedOnly ? ranking.rows.filter { highlight($0) != .none } : ranking.rows)
    }
    let ranked = visible.flatMap(\.rows)
    sections = visible.flatMap { group in
      let finishers = group.rows.filter { $0["rank"] is Int }
      let nonFinishers = group.rows.filter { !($0["rank"] is Int) }
      return [finishers, nonFinishers].filter { !$0.isEmpty }.map { (group.name, $0) }
    }
    medals = isOver && event?["awardsMedals"] as? Bool == true

    let offset = rail?.contentOffset ?? .zero
    rail = nil
    header.arrangedSubviews.forEach { $0.removeFromSuperview() }
    if let event {
      let name = event["name"] as? String ?? ""
      let heading = DS.label(DisplayFormat.cleanEventName(name), style: .title2, weight: .bold)
      heading.accessibilityTraits.insert(.header)
      header.addArrangedSubview(heading)
      let roundCode = event["round"] as? String ?? ""
      let round = DisplayFormat.extractFinalLabel(eventName: name, round: roundCode) ?? DisplayFormat.roundName(roundCode)
      let date = (event["date"] as? String).flatMap { try? Self.shortEventDate.parse($0) }?.formatted(Self.eventDateLabel)
      let dateTime = [date, event["daytime"] as? String].compactMap { $0 }.joined(separator: ", ")
      let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
      func metadataLabel(_ text: String, weight: UIFont.Weight = .regular, mono: Bool = false) -> UILabel {
        DS.label(text, style: .footnote, weight: weight, color: DS.Color.inkSecondary, mono: mono, lines: large ? 0 : 1)
      }
      let metadataSpacing: CGFloat = 10
      func metadata(_ labels: [UILabel]) -> UIStackView {
        labels.forEach { $0.setContentHuggingPriority(.required, for: .horizontal) }
        let line = DS.stack(large ? labels : labels + [UIView()], axis: large ? .vertical : .horizontal,
                            spacing: large ? 2 : metadataSpacing, alignment: large ? .leading : .firstBaseline)
        if !large, let last = labels.last { line.setCustomSpacing(0, after: last) }
        return line
      }
      let eventMetadata = [metadataLabel("WK \(event["number"] ?? "–")", weight: .bold, mono: true),
                           metadataLabel(round, weight: .medium), metadataLabel("Abschnitt \(event["session"] ?? "–")")]
      let dateLabel = dateTime.isEmpty ? nil : metadataLabel(dateTime)
      let labels = eventMetadata + [dateLabel].compactMap { $0 }
      let metadataWidth = labels.reduce(CGFloat.zero) { $0 + $1.intrinsicContentSize.width }
        + CGFloat(labels.count - 1) * metadataSpacing
      let availableWidth = tableView.bounds.width - header.directionalLayoutMargins.leading - header.directionalLayoutMargins.trailing
      if !large, let dateLabel, availableWidth > 0, metadataWidth > availableWidth {
        header.addArrangedSubview(metadata(eventMetadata))
        header.addArrangedSubview(metadata([dateLabel]))
      } else {
        header.addArrangedSubview(metadata(labels))
      }
      var chips = groups.map { groupFields in
        let group = groupFields.name
        let text = EventResultRanking.birthYear(group).map { "Jg \(String($0).suffix(2))" } ?? shortPlacementGroup(group)
        let chip = DS.chip(text, selected: selectedGroups.contains(group), traits: traitCollection) { [weak self] in
          guard let self else { return }
          if !selectedGroups.insert(group).inserted { selectedGroups.remove(group) }
          refresh(force: true)
        }
        chip.accessibilityLabel = EventResultRanking.birthYear(group).map { "Jahrgang \($0)" } ?? group
        return chip
      }
      if hasFollowed {
        chips.append(DS.chip("Nur Gefolgte", tier: .secondary, selected: followedOnly, traits: traitCollection) { [weak self] in
          guard let self else { return }
          followedOnly.toggle()
          refresh(force: true)
        })
      }
      if !selectedGroups.isEmpty || followedOnly {
        chips.insert(DS.filterResetChip(traits: traitCollection, identifier: "total-results-reset") { [weak self] in
          guard let self else { return }
          selectedGroups.removeAll()
          followedOnly = false
          refresh(force: true)
        }, at: 0)
      }
      if !chips.isEmpty {
        let filters = DS.rail(chips, identifier: "total-results-filters", minHeight: 34)
        rail = filters
        header.addArrangedSubview(filters)
        filters.contentOffset = offset
      }
      let finisherCount = ranked.filter { $0["rank"] is Int }.count
      var summary = [metadataLabel(selectedGroups.count > 1 ? "\(finisherCount) Wertungen" : "\(finisherCount) gewertet")]
      if ranked.contains(where: { $0["isProvisional"] as? Bool == true }) { summary.append(metadataLabel("Vorläufig")) }
      header.addArrangedSubview(metadata(summary))
    }
    if ranked.isEmpty {
      let empty = all.isEmpty ? "Noch keine Ergebnisse verfügbar." : "Keine Ergebnisse für diese Auswahl."
      header.addArrangedSubview(DS.label(empty, style: .subheadline, color: DS.Color.inkSecondary))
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

  override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].rows.count }
  override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
    guard selectedGroups.count > 1,
          section == 0 || sections[section - 1].group != sections[section].group else { return nil }
    let group = sections[section].group
    return EventResultRanking.birthYear(group).map { "Jahrgang \($0)" } ?? group
  }
  override func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
    let traits = tableView.traitCollection
    guard !traits.preferredContentSizeCategory.isAccessibilityCategory else { return UITableView.automaticDimension }
    let last = indexPath.row == sections[indexPath.section].rows.count - 1
    return TotalResultCell.compactHeight(for: traits, last: last)
  }
  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let row = sections[indexPath.section].rows[indexPath.row]
    let cell = tableView.dequeueReusableCell(withIdentifier: TotalResultCell.identifier) as? TotalResultCell
      ?? TotalResultCell(style: .default, reuseIdentifier: TotalResultCell.identifier)
    cell.render(row, group: sections[indexPath.section].group, awardsMedals: medals, highlight: highlight(row),
                first: indexPath.row == 0, last: indexPath.row == sections[indexPath.section].rows.count - 1)
    return cell
  }
  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: !UIAccessibility.isReduceMotionEnabled)
    let row = sections[indexPath.section].rows[indexPath.row]
    if let swimmer = row["swimmer"] as? Fields {
      if row["hasDetail"] as? Bool == true, let id = swimmer["id"] as? String { onSwim?(id) }
      else { onProfile?(swimmer) }
    } else if let heatID = row["heatId"] as? String { onHeat?(heatID) }
  }
}

private final class TotalResultCell: UITableViewCell {
  static let identifier = "total-result"
  private static let infoSpacing: CGFloat = 3
  private static let verticalInset: CGFloat = 10
  private static let sectionGap: CGFloat = 4

  static func compactHeight(for traits: UITraitCollection, last: Bool) -> CGFloat {
    // The compact row has three single lines; size it from their fonts instead of multiline fitting estimates.
    let lines = [UIFont.TextStyle.subheadline, .caption1, .caption2].reduce(CGFloat.zero) {
      $0 + ceil(UIFont.preferredFont(forTextStyle: $1, compatibleWith: traits).lineHeight)
    }
    return ceil(lines + 2 * (infoSpacing + verticalInset) + (last ? sectionGap : DS.hairline(for: traits)))
  }

  func render(_ result: TotalResultsViewController.Fields, group: String, awardsMedals: Bool,
              highlight: TotalResultsViewController.Highlight, first: Bool, last: Bool) {
    contentView.subviews.forEach { $0.removeFromSuperview() }
    backgroundColor = .clear
    selectionStyle = .none
    let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
    let swimmer = result["swimmer"] as? TotalResultsViewController.Fields
    let club = result["club"] as? String ?? ""
    let team = (result["name"] as? String) ?? (result["number"] as? Int).map { "Staffel \($0)" } ?? club
    let name = swimmer.map(SwimResultLayout.swimmerName) ?? team
    let year = (swimmer?["jahrgang"] as? Int).map { "\($0)" }
    let heat = "Lauf \(result["heatNumber"] ?? "–")"
    let lane = (result["lane"] as? Int).map { "Bahn \($0)" }
    let status = DisplayFormat.statusDisplay(result["status"] as? String)
    let rank = result["rank"] as? Int
    let yearGroup = EventResultRanking.birthYear(group).map { "Jg \(String($0).suffix(2))" }
    let unit = yearGroup ?? shortPlacementGroup(group)
    let isOfficialRank = result["isOfficialRank"] as? Bool == true
    let tier = PlacementTier(place: rank ?? 0, awardsMedals: awardsMedals && isOfficialRank)
    let cap = tier.isMetallic ? MetallicPlateView(tier: tier) : UIView()
    if !tier.isMetallic { cap.backgroundColor = status == nil ? DS.Color.surfaceSubtle : DS.Color.danger.softFill }
    let value = status ?? rank.map(String.init) ?? "–"
    let valueLabel = DS.label(value, style: status == nil ? .title3 : .caption1, weight: .heavy,
                              color: status != nil ? DS.Color.danger.ink : (tier.isMetallic ? tier.numeralColor : DS.Color.inkPrimary), mono: true)
    var capContents = [valueLabel]
    if rank != nil {
      capContents.append(DS.label(unit.uppercased(), style: .caption2, weight: .semibold,
                                  color: tier.isMetallic ? tier.scopeColor : DS.Color.inkSecondary))
    }
    for label in capContents {
      label.textAlignment = .center
      label.numberOfLines = 1
      label.adjustsFontSizeToFitWidth = true
      label.minimumScaleFactor = 0.55
    }
    let capLabels = DS.stack(capContents, spacing: 2)
    cap.addSubview(capLabels)
    capLabels.translatesAutoresizingMaskIntoConstraints = false
    let capDivider = UIView()
    capDivider.backgroundColor = DS.Color.borderSubtle
    cap.addSubview(capDivider)
    capDivider.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      cap.widthAnchor.constraint(equalToConstant: large ? 62 : 50),
      capDivider.trailingAnchor.constraint(equalTo: cap.trailingAnchor),
      capDivider.topAnchor.constraint(equalTo: cap.topAnchor),
      capDivider.bottomAnchor.constraint(equalTo: cap.bottomAnchor),
      capDivider.widthAnchor.constraint(equalToConstant: DS.hairline(for: traitCollection)),
      capLabels.leadingAnchor.constraint(equalTo: cap.leadingAnchor, constant: 3),
      capLabels.trailingAnchor.constraint(equalTo: cap.trailingAnchor, constant: -3),
      capLabels.centerYAnchor.constraint(equalTo: cap.centerYAnchor),
      capLabels.topAnchor.constraint(greaterThanOrEqualTo: cap.topAnchor, constant: 6),
      capLabels.bottomAnchor.constraint(lessThanOrEqualTo: cap.bottomAnchor, constant: -6),
    ])

    let signal = highlight == .own ? DS.Color.positive : DS.Color.accent
    let mark = highlight == .own ? "person.fill" : "bookmark.fill"
    let title = DS.label(name, style: .subheadline, weight: .semibold, lines: large ? 0 : 1)
    title.lineBreakMode = .byTruncatingTail
    var titleViews: [UIView] = [title]
    if highlight != .none {
      let icon = UIImageView(image: UIImage(systemName: mark, withConfiguration: UIImage.SymbolConfiguration(textStyle: .caption2)))
      icon.tintColor = signal.ink
      icon.setContentHuggingPriority(.required, for: .horizontal)
      icon.setContentCompressionResistancePriority(.required, for: .horizontal)
      titleViews.insert(icon, at: 0)
    }
    let secondaryClub = club.isEmpty || name == club ? nil : club
    let yearLabel = year.map { DS.label($0, style: .caption1, color: DS.Color.inkMuted, mono: true, lines: 1) }
    yearLabel?.setContentCompressionResistancePriority(.required, for: .horizontal)
    let clubLabel = secondaryClub.map { DS.label($0, style: .caption1, color: DS.Color.inkSecondary, lines: large ? 0 : 1) }
    clubLabel?.lineBreakMode = .byTruncatingTail
    let affiliation = [yearLabel, clubLabel].compactMap { $0 }
    let heatLane = DS.label([heat, lane].compactMap { $0 }.joined(separator: ", "), style: .caption2,
                            color: DS.Color.inkMuted, mono: true, lines: large ? 0 : 1)
    var infoLines: [UIView] = [DS.stack(titleViews, axis: .horizontal, spacing: 5, alignment: .center)]
    if !affiliation.isEmpty {
      infoLines.append(DS.stack(large ? affiliation : affiliation + [UIView()], axis: large ? .vertical : .horizontal,
                                spacing: large ? 2 : 6, alignment: large ? .leading : .firstBaseline))
    }
    infoLines.append(heatLane)
    let info = DS.stack(infoLines, spacing: Self.infoSpacing)
    let time = (result["swimTime"] as? Int).map(DisplayFormat.time)
    let delta = DisplayFormat.delta(result["differenceFromEntryTime"] as? Int, status: status)
    var timing = [DS.label(time ?? DisplayFormat.time(nil), style: .headline, weight: .bold,
                           color: time == nil ? DS.Color.inkMuted : DS.Color.inkPrimary, mono: true, lines: 1, size: 16)]
    if let delta {
      timing.append(DS.label(String(delta.text.dropLast(2)), style: .caption1, weight: .semibold,
                             color: delta.isFaster ? DS.Color.positive.ink : (delta.isSlower ? DS.Color.danger.ink : DS.Color.inkSecondary), mono: true))
    }
    let timeColumn = DS.stack(timing, spacing: 2, alignment: large ? .leading : .trailing)
    timing.forEach {
      $0.numberOfLines = 1
      $0.setContentHuggingPriority(.required, for: .horizontal)
      $0.setContentCompressionResistancePriority(.required, for: .horizontal)
    }
    let content = DS.stack([info, timeColumn], axis: large ? .vertical : .horizontal, spacing: 8,
                           alignment: large ? .fill : .center)
    content.isLayoutMarginsRelativeArrangement = true
    content.directionalLayoutMargins = .init(top: Self.verticalInset, leading: 10, bottom: Self.verticalInset, trailing: 12)
    let card = DS.card(borderColor: .clear, backgroundColor: highlight == .none ? DS.Color.surface : signal.softFill,
                       cornerRadius: first || last ? DS.Radius.card : 0)
    var corners: CACornerMask = []
    if first { corners.formUnion([.layerMinXMinYCorner, .layerMaxXMinYCorner]) }
    if last { corners.formUnion([.layerMinXMaxYCorner, .layerMaxXMaxYCorner]) }
    card.layer.maskedCorners = corners
    let row = DS.stack([cap, content], axis: .horizontal)
    card.addArrangedSubview(row)
    if highlight != .none {
      let accent = UIView()
      accent.backgroundColor = signal.ink
      accent.isUserInteractionEnabled = false
      accent.translatesAutoresizingMaskIntoConstraints = false
      row.addSubview(accent)
      NSLayoutConstraint.activate([
        accent.leadingAnchor.constraint(equalTo: row.leadingAnchor),
        accent.topAnchor.constraint(equalTo: row.topAnchor),
        accent.bottomAnchor.constraint(equalTo: row.bottomAnchor),
        accent.widthAnchor.constraint(equalToConstant: 3),
      ])
    }
    if !last {
      let rule = UIView()
      rule.backgroundColor = DS.Color.borderSubtle
      rule.heightAnchor.constraint(equalToConstant: DS.hairline(for: traitCollection)).isActive = true
      card.addArrangedSubview(rule)
    }
    contentView.addSubview(card)
    card.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      card.topAnchor.constraint(equalTo: contentView.topAnchor),
      card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
      card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
      card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: last ? -Self.sectionGap : 0),
    ])
    let follow = highlight == .own ? "Eigener Start" : (highlight == .followed ? "Gefolgt" : nil)
    let placement = rank.map { "Platz \($0), \(group)" }
    let statuses = ["DQ": "Disqualifiziert", "DNS": "Nicht angetreten", "WDR": "Abgemeldet", "DNF": "Nicht beendet"]
    isAccessibilityElement = true
    accessibilityTraits = .button
    accessibilityLabel = [name, follow, year, secondaryClub, heat, lane, placement,
                          status.map { statuses[$0] ?? $0 }, time,
                          delta.map { "Zur Meldezeit \($0.text)" }].compactMap { $0 }.joined(separator: ", ")
  }
}
