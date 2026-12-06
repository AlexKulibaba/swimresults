import UIKit

/// One completed swim: result hero, timing facts, split table and jumps to heat, profile and comparison.
final class SwimDetailViewController: UITableViewController {
  typealias Fields = [String: Any]
  private enum Section { case facts, splits, actions }
  private struct Fact { let title: String; let value: String; let delta: (text: String, isFaster: Bool, isSlower: Bool)? }
  private struct Action { let title: String; let icon: String; let identifier: String; let run: () -> Void }

  private let load: () -> Fields?
  var onHeat: (() -> Void)?
  var onProfile: ((Fields) -> Void)?
  var onCompare: (() -> Void)?
  var canOpenHeat = false
  var canCompare = false

  private let header = UIStackView()
  private var projection: NSDictionary?
  private var sections: [Section] = []
  private var facts: [Fact] = []
  private var splits: [Fields] = []
  private var fastest: Int?
  private var slowest: Int?
  private var actions: [Action] = []

  init(load: @escaping () -> Fields?) {
    self.load = load
    super.init(style: .insetGrouped)
    title = "Lauf"
  }
  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    tableView.backgroundColor = DS.Color.canvas
    header.axis = .vertical
    header.spacing = 12
    header.isLayoutMarginsRelativeArrangement = true
    header.directionalLayoutMargins = .init(top: 14, leading: 16, bottom: 8, trailing: 16)
    tableView.tableHeaderView = header
    registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: SwimDetailViewController, _) in
      controller.refresh(force: true)
    }
    refresh()
  }
  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    refresh()
  }
  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    sizeHeader()
  }
  private func sizeHeader() {
    guard tableView.bounds.width > 0 else { return }
    let width = tableView.bounds.width
    let size = header.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required,
                                              verticalFittingPriority: .fittingSizeLevel)
    let fitted = CGSize(width: width, height: ceil(size.height))
    if header.frame.size != fitted {
      header.frame.size = fitted
      tableView.tableHeaderView = header
    }
  }

  func refresh(force: Bool = false) {
    guard isViewLoaded else { return }
    let data = load()
    let state = data.map { $0 as NSDictionary }
    guard force || state != projection || header.arrangedSubviews.isEmpty else { return }
    projection = state
    header.arrangedSubviews.forEach { $0.removeFromSuperview() }
    guard let data else {
      header.addArrangedSubview(DS.label("Lauf nicht gefunden.", style: .body, color: .secondaryLabel))
      sections = []
      tableView.reloadData()
      sizeHeader()
      return
    }
    header.addArrangedSubview(hero(data))
    buildFacts(data)
    splits = data["splits"] as? [Fields] ?? []
    (fastest, slowest) = Self.extremeLaps(splits)
    let swimmer = data["swimmer"] as? Fields ?? [:]
    actions = []
    if canOpenHeat {
      actions.append(Action(title: "Lauf öffnen", icon: "list.number", identifier: "swim-open-heat") { [weak self] in self?.onHeat?() })
    }
    actions.append(Action(title: "Schwimmerprofil", icon: "person.crop.circle", identifier: "swim-open-profile") { [weak self] in
      self?.onProfile?(swimmer)
    })
    if canCompare {
      actions.append(Action(title: "Mit anderem Lauf vergleichen", icon: "arrow.left.arrow.right", identifier: "swim-compare") { [weak self] in
        self?.onCompare?()
      })
    }
    sections = [facts.isEmpty ? nil : .facts, splits.isEmpty ? nil : .splits, .actions].compactMap { $0 }
    tableView.reloadData()
    sizeHeader()
  }

  private func hero(_ data: Fields) -> UIView {
    let swimmer = data["swimmer"] as? Fields ?? [:]
    let code = DisplayFormat.statusDisplay(data["status"] as? String)
    let round = DisplayFormat.roundName(data["round"] as? String ?? "")
    let kicker = DS.label([round, "WK \(data["eventNumber"] ?? "–")"].filter { !$0.isEmpty }.joined(separator: " · "),
                          style: .caption1, weight: .bold, color: DS.Color.inkSecondary)
    let name = DisplayFormat.cleanEventName(data["eventName"] as? String ?? "")
    let heading = DS.label(name, style: .title2, weight: .bold)
    heading.accessibilityTraits.insert(.header)
    heading.accessibilityIdentifier = "swim-title"
    let person = "\(swimmer["firstName"] ?? "") \(swimmer["lastName"] ?? "")"
    let identity = [person, (swimmer["jahrgang"] as? Int).map { "Jg. \($0)" }].compactMap { $0 }.joined(separator: " · ")
    let time = DS.label(code ?? DisplayFormat.time(data["swimTime"] as? Int), style: .largeTitle, weight: .bold,
                        color: code == nil ? DS.Color.inkPrimary : DS.Color.danger.ink, mono: true, size: 40)
    time.adjustsFontSizeToFitWidth = true
    time.minimumScaleFactor = 0.6
    time.accessibilityIdentifier = "swim-time"
    var timeRow: [UIView] = [time]
    // A status (DQ, DNS, WDR, DNF) has no time to compare, so delta() returns nil for it.
    if let delta = DisplayFormat.delta(data["differenceFromEntryTime"] as? Int, status: data["status"] as? String) {
      let pill = DS.badge(delta.text, tone: delta.isFaster ? .green : delta.isSlower ? .red : .neutral, mono: true)
      pill.accessibilityLabel = "\(delta.text) zur Meldezeit"
      timeRow.append(pill)
    }
    timeRow.append(UIView())
    let timeStack = DS.stack(timeRow, axis: .horizontal, spacing: 10, alignment: .center)
    var rows: [UIView] = [kicker, heading, DS.label(identity, style: .subheadline, color: .secondaryLabel), timeStack]
    let entry = data["entryTime"] as? Int
    rows.append(DS.label("Meldezeit \(DisplayFormat.time(entry))", style: .footnote, color: .secondaryLabel, mono: true))
    let medals = data["awardsMedals"] as? Bool == true
    let places = (data["places"] as? [Fields] ?? []).compactMap { place -> UIView? in
      guard let rank = place["place"] as? Int else { return nil }
      let badge = PlacementSplitBadgeView(place: rank, group: place["group"] as? String ?? "", awardsMedals: medals)
      badge.isAccessibilityElement = true
      badge.accessibilityLabel = "Platz \(rank), \(place["group"] as? String ?? "")"
      return badge
    }
    if !places.isEmpty {
      let strip = DS.stack(places + [UIView()], axis: .horizontal, spacing: 6, alignment: .center)
      rows.append(strip)
    }
    let card = DS.stack(rows, spacing: 7)
    card.setCustomSpacing(12, after: rows[2])
    card.isLayoutMarginsRelativeArrangement = true
    card.directionalLayoutMargins = .init(top: 14, leading: 14, bottom: 14, trailing: 14)
    DS.styleCard(card, traits: traitCollection)
    return card
  }

  private func buildFacts(_ data: Fields) {
    let status = data["status"] as? String
    facts = []
    if let rt = data["reactionTime"] as? Int {
      facts.append(Fact(title: "Reaktionszeit", value: DisplayFormat.seconds(rt), delta: nil))
    }
    if let prelim = data["prelimTime"] as? Int {
      facts.append(Fact(title: "Vorlauf", value: DisplayFormat.time(prelim),
                        delta: DisplayFormat.delta(data["differenceFromPrelim"] as? Int, status: status)))
    }
    if let rank = (data["entryRank"] as? Fields)?["overall"] as? Fields {
      facts.append(Fact(title: "Meldeliste", value: "\(rank["rank"] ?? "–") / \(rank["of"] ?? "–")", delta: nil))
    }
  }

  /// The first lap includes the dive, so it is left out; only equally long laps are compared.
  private static func extremeLaps(_ splits: [Fields]) -> (Int?, Int?) {
    let laps = splits.enumerated().dropFirst().compactMap { i, split -> (Int, Int, Int)? in
      guard let from = split["from"] as? Int, let to = split["to"] as? Int, let segment = split["segment"] as? Int else { return nil }
      return (i, to - from, segment)
    }
    guard let length = laps.first?.1 else { return (nil, nil) }
    let comparable = laps.filter { $0.1 == length }
    guard comparable.count >= 2 else { return (nil, nil) }
    let fast = comparable.min { $0.2 < $1.2 }, slow = comparable.max { $0.2 < $1.2 }
    guard let fast, let slow, fast.2 != slow.2 else { return (nil, nil) }
    return (fast.0, slow.0)
  }

  override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
  override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
    switch sections[section] {
    case .facts: "Details"
    case .splits: "Zwischenzeiten"
    case .actions: nil
    }
  }
  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
    switch sections[section] {
    case .facts: facts.count
    case .splits: splits.count + 1
    case .actions: actions.count
    }
  }
  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
    cell.backgroundColor = DS.Color.surface
    cell.selectionStyle = .none
    switch sections[indexPath.section] {
    case .facts:
      let fact = facts[indexPath.row]
      var trailing: [UIView] = [DS.label(fact.value, style: .body, weight: .semibold, mono: true)]
      if let delta = fact.delta {
        trailing.insert(DS.badge(delta.text, tone: delta.isFaster ? .green : delta.isSlower ? .red : .neutral, mono: true), at: 0)
      }
      let value = DS.stack(trailing, axis: .horizontal, spacing: 8, alignment: .center)
      value.setContentHuggingPriority(.required, for: .horizontal)
      embed(DS.stack([DS.label(fact.title, style: .body, color: .secondaryLabel), UIView(), value],
                     axis: .horizontal, spacing: 8, alignment: .center), in: cell)
      cell.isAccessibilityElement = true
      cell.accessibilityLabel = ([fact.title, fact.value] + (fact.delta.map { [$0.text] } ?? [])).joined(separator: ", ")
    case .splits where indexPath.row == 0:
      embed(splitRow(["Distanz", "Zwischenzeit", "Abschnitt"], header: true), in: cell)
      cell.accessibilityElementsHidden = true
    case .splits:
      let index = indexPath.row - 1
      let split = splits[index]
      let distance = "\(split["to"] ?? "–") m"
      let cumulative = DisplayFormat.time(split["cumulative"] as? Int)
      let segment = DisplayFormat.time(split["segment"] as? Int)
      let tone: DS.Color.Signal? = index == fastest ? DS.Color.positive : index == slowest ? DS.Color.danger : nil
      embed(splitRow([distance, cumulative, segment], header: false, segmentTone: tone), in: cell)
      if let tone { cell.contentView.backgroundColor = tone.softFill }
      cell.isAccessibilityElement = true
      cell.accessibilityLabel = [distance, "Zwischenzeit \(cumulative)", "Abschnitt \(segment)",
                                 index == fastest ? "schnellster Abschnitt" : index == slowest ? "langsamster Abschnitt" : nil]
        .compactMap { $0 }.joined(separator: ", ")
    case .actions:
      let action = actions[indexPath.row]
      var content = cell.defaultContentConfiguration()
      content.text = action.title
      content.image = UIImage(systemName: action.icon)
      content.textProperties.color = DS.Color.accent.ink
      content.imageProperties.tintColor = DS.Color.accent.ink
      cell.contentConfiguration = content
      cell.accessoryType = .disclosureIndicator
      cell.selectionStyle = .default
      cell.accessibilityTraits = .button
      cell.accessibilityIdentifier = action.identifier
    }
    return cell
  }
  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    guard sections[indexPath.section] == .actions else { return }
    actions[indexPath.row].run()
  }

  private func splitRow(_ columns: [String], header: Bool, segmentTone: DS.Color.Signal? = nil) -> UIView {
    let labels = columns.enumerated().map { i, text in
      DS.label(text, style: header ? .caption1 : .body, weight: header ? .semibold : (i == 2 && segmentTone != nil ? .bold : .regular),
               color: header ? DS.Color.inkMuted : (i == 2 ? segmentTone?.ink ?? DS.Color.inkPrimary : DS.Color.inkPrimary),
               mono: !header, lines: 1)
    }
    labels.dropFirst().forEach { $0.textAlignment = .right }
    let row = DS.stack(labels, axis: .horizontal, spacing: 8)
    row.distribution = .fillEqually
    return row
  }

  private func embed(_ view: UIView, in cell: UITableViewCell) {
    cell.contentView.addSubview(view)
    view.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      view.topAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.topAnchor),
      view.bottomAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.bottomAnchor),
      view.leadingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.trailingAnchor),
    ])
  }
}
