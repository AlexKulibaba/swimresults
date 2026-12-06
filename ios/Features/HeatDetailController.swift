import Charts
import SwiftUI
import UIKit

final class HeatDetailController: UITableViewController {
  typealias Fields = [String: Any]
  private var heatID: String
  private let load: (String) -> Fields?
  private let isFollowed: (Fields) -> Bool
  var onAll: (() -> Void)?
  var onSwim: ((String) -> Void)?
  var onProfile: ((Fields) -> Void)?
  var onPreviewProfile: ((Fields) -> UIViewController?)?

  private let header = UIStackView()
  private let controls = UISegmentedControl(items: ["Bahn", "Meldezeit"])
  private var projection: NSDictionary?
  private var lanes: [Fields] = []
  private var sorted: [Fields] = []
  private var expandedTeams = Set<String>()
  private var finished = false
  private var medals = false
  private var graphVisible = false
  private var graph: UIHostingController<HeatSplitChart>?
  private var tick: Timer?

  init(heatID: String, load: @escaping (String) -> Fields?, isFollowed: @escaping (Fields) -> Bool) {
    self.heatID = heatID
    self.load = load
    self.isFollowed = isFollowed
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
    controls.selectedSegmentIndex = 0
    controls.accessibilityLabel = "Sortierung"
    controls.addAction(UIAction { [weak self] _ in UISelectionFeedbackGenerator().selectionChanged(); self?.sortLanes() }, for: .valueChanged)
    registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: HeatDetailController, _) in controller.tableView.reloadData(); controller.refresh(force: true) }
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
    let data = load(heatID)
    let state = data.map { $0 as NSDictionary }
    guard force || state != projection || header.arrangedSubviews.isEmpty else { return }
    projection = state
    graph?.willMove(toParent: nil)
    graph?.view.removeFromSuperview()
    graph?.removeFromParent()
    graph = nil
    header.arrangedSubviews.forEach { $0.removeFromSuperview() }
    lanes = []
    guard let data, let event = data["event"] as? Fields, let heat = data["heat"] as? Fields else {
      header.addArrangedSubview(DS.label("Lauf nicht gefunden.", style: .body, color: .secondaryLabel))
      sortLanes()
      sizeHeader()
      return
    }
    let heatState = heat["state"] as? String ?? "scheduled"
    finished = heatState == "finished"
    medals = event["awardsMedals"] as? Bool == true
    lanes = (heat["teams"] ?? heat["lanes"]) as? [Fields] ?? []
    let round = event["round"] as? String ?? ""
    let roundName = DisplayFormat.roundName(round)
    let kicker = [roundName, "WK \(event["number"] ?? "–")", DisplayFormat.heatStateName(heatState)].filter { !$0.isEmpty }.joined(separator: " · ")
    let name = DisplayFormat.cleanEventName(event["name"] as? String ?? "")
    let progress = "Lauf \(heat["number"] ?? "–") / \(heat["heatCount"] ?? "–")"
    let heading = DS.label("\(name) · \(progress)", style: .title2, weight: .bold)
    heading.accessibilityIdentifier = "heat-title"
    heading.accessibilityTraits.insert(.header)
    let date = Self.iso.date(from: event["date"] as? String ?? "").map(Self.german.string(from:))
    let info = [date, "Abschnitt \(event["session"] ?? "–")", (heat["daytime"] as? String).map { "ca. \($0) Uhr" }]
      .compactMap { $0 }.joined(separator: " · ")
    let kickerLabel = DS.label(kicker, style: .caption1, weight: .bold, color: heatState == "running" ? DS.Color.live.ink : DS.Color.inkSecondary)
    // Live results may still be corrected until World Aquatics marks the heat official.
    let kickerRow = heat["resultStatus"] as? String == "provisional"
      ? DS.stack([kickerLabel, DS.badge("Vorläufig", tone: .amber), UIView()], horizontal: true, spacing: 8)
      : kickerLabel
    let hero = DS.stack([
      kickerRow, heading, DS.label(info, style: .footnote, color: .secondaryLabel),
    ], spacing: 7)
    hero.isLayoutMarginsRelativeArrangement = true
    hero.directionalLayoutMargins = .init(top: 14, leading: 14, bottom: 14, trailing: 14)
    DS.styleCard(hero, traits: traitCollection)
    header.addArrangedSubview(hero)
    if (heat["heatCount"] as? Int ?? 0) > 1 {
      let previous = neighbor(data["prevHeat"], leading: true)
      let next = neighbor(data["nextHeat"], leading: false)
      let all = heatButton("Alle Läufe", accent: true) { [weak self] in self?.onAll?() }
      let nav = DS.stack([previous, all, next], horizontal: !traitCollection.preferredContentSizeCategory.isAccessibilityCategory)
      nav.distribution = .fillEqually
      header.addArrangedSubview(nav)
    }
    if lanes.isEmpty {
      header.addArrangedSubview(DS.label("In diesem Lauf sind keine Bahnen belegt.", style: .body, color: .secondaryLabel))
    } else {
      let series = finished ? chartSeries() : []
      if !series.isEmpty {
        let toggle = heatButton(graphVisible ? "Grafik ausblenden" : "Split-Grafik", accent: graphVisible) { [weak self] in
          guard let self else { return }
          graphVisible.toggle()
          refresh(force: true)
        }
        toggle.setImage(UIImage(systemName: "chart.xyaxis.line"), for: .normal)
        header.addArrangedSubview(toggle)
        if graphVisible {
          let controller = UIHostingController(rootView: HeatSplitChart(series: series))
          addChild(controller)
          controller.view.backgroundColor = .clear
          header.addArrangedSubview(controller.view)
          controller.sizingOptions = [.intrinsicContentSize]
          controller.didMove(toParent: self)
          graph = controller
        }
      }
      controls.setTitle(finished ? "Ergebnis" : "Meldezeit", forSegmentAt: 1)
      header.addArrangedSubview(DS.label(lanes.count == 1 ? "1 Bahn" : "\(lanes.count) Bahnen", style: .subheadline, weight: .semibold))
      header.addArrangedSubview(controls)
    }
    sortLanes()
    sizeHeader()
  }

  private func neighbor(_ value: Any?, leading: Bool) -> UIButton {
    let heat = value as? Fields
    let id = heat?["id"] as? String
    let title = heat.map { "Lauf \($0["number"] ?? "–")" } ?? (leading ? "Erster Lauf" : "Letzter Lauf")
    let button = heatButton(leading ? "← \(title)" : "\(title) →") { [weak self] in
      guard let self, let id else { return }
      UISelectionFeedbackGenerator().selectionChanged()
      heatID = id
      expandedTeams.removeAll()
      refresh(force: true)
      tableView.setContentOffset(CGPoint(x: 0, y: -tableView.adjustedContentInset.top), animated: false)
    }
    button.accessibilityIdentifier = leading ? "heat-previous" : "heat-next"
    button.isEnabled = id != nil
    return button
  }

  private func sortLanes() {
    sorted = controls.selectedSegmentIndex != 1 ? lanes : lanes.sorted { a, b in
      func order(_ lane: Fields) -> (Int, Int, Int) {
        let status = lane["status"] is String
        let time = finished && status ? nil : lane[finished ? "swimTime" : "entryTime"] as? Int
        return (time ?? Int.max, status ? 1 : 0, lane["lane"] as? Int ?? Int.max)
      }
      return order(a) < order(b)
    }
    tableView.reloadData()
  }

  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sorted.count }
  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let lane = sorted[indexPath.row]
    let cell = tableView.dequeueReusableCell(withIdentifier: "lane") ?? UITableViewCell(style: .default, reuseIdentifier: "lane")
    cell.contentView.subviews.forEach { $0.removeFromSuperview() }
    let swimmer = lane["swimmer"] as? Fields ?? [:]
    let number = "Bahn \(lane["lane"] ?? "–")"
    let teamID = lane["id"] as? String
    let relay = teamID != nil
    let expanded = teamID.map { expandedTeams.contains($0) } ?? false
    let name = relay ? DisplayFormat.relayName(lane) : "\(swimmer["lastName"] ?? ""), \(swimmer["firstName"] ?? "")"
    let followed = !relay && lane["status"] as? String != "WDR" && isFollowed(swimmer)
    let identity = [swimmer["jahrgang"].flatMap { ($0 as? Int).map(String.init) }, (!relay || lane["name"] is String) ? lane["club"] as? String : nil,
                    followed ? "Gefolgt" : nil].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    let entry = DisplayFormat.time(lane["entryTime"] as? Int)
    let code = lane["status"] as? String
    let result = DisplayFormat.statusDisplay(code) ?? DisplayFormat.time(lane["swimTime"] as? Int)
    var info: [UIView] = [DS.label(name, style: .subheadline, weight: .bold)]
    if !identity.isEmpty { info.append(DS.label(identity, style: .caption1, color: .secondaryLabel)) }
    var facts: [String] = []
    if let rank = (lane["entryRank"] as? Fields)?["overall"] as? Fields {
      facts.append("Meldeliste \(rank["rank"] ?? "–")/\(rank["of"] ?? "–")")
    }
    var a11yPlaces: [String] = []
    if finished {
      let placeItems = lane["places"] as? [Fields] ?? []
      let badges: [UIView] = placeItems.compactMap { place in
        guard let rank = place["place"] as? Int else { return nil }
        let group = place["group"] as? String ?? ""
        a11yPlaces.append("\(rank). \(group)")
        return PlacementSplitBadgeView(place: rank, group: group, awardsMedals: medals, compact: true)
      }
      if !badges.isEmpty {
        let strip = DS.stack(badges + [UIView()], horizontal: true, spacing: 5)
        strip.alignment = .center
        info.append(strip)
      }
      if let rt = lane["reactionTime"] as? Int { facts.append("RT \(DisplayFormat.seconds(rt))") }
    }
    if !facts.isEmpty { info.append(DS.label(facts.joined(separator: " · "), style: .caption2, color: .secondaryLabel)) }
    let legDetails = expanded ? (lane["legs"] as? [Fields] ?? []).map(DisplayFormat.relayLeg) : []
    for leg in legDetails { info.append(DS.label(leg, style: .caption1, color: .secondaryLabel)) }
    let main = DS.stack(info, spacing: 3)
    var times: [UIView] = []
    if finished || code != nil { times.append(DS.label(result, style: .subheadline, weight: .bold, color: code == nil ? DS.Color.inkPrimary : DS.Color.danger.ink, mono: true)) }
    if !relay || (!finished && code == nil) {
      times.append(DS.label(entry, style: .caption1, color: .secondaryLabel, mono: true))
    }
    if finished, let delta = DisplayFormat.delta(lane["differenceFromEntryTime"] as? Int, status: code) {
      times.append(DS.label(delta.text, style: .caption2,
                            color: delta.isFaster ? DS.Color.positive.ink : delta.isSlower ? DS.Color.danger.ink : DS.Color.inkSecondary, mono: true))
    }
    let timing = DS.stack(times, spacing: 3)
    let compact = !traitCollection.preferredContentSizeCategory.isAccessibilityCategory
    timing.alignment = compact ? .trailing : .leading
    let badge = DS.label("\(lane["lane"] ?? "–")", style: .footnote, weight: .bold, color: followed ? DS.Color.accent.ink : DS.Color.inkSecondary, mono: true)
    badge.textAlignment = .center; badge.backgroundColor = followed ? DS.Color.accent.softFill : DS.Color.surfaceSubtle
    badge.layer.cornerRadius = 8; badge.clipsToBounds = true
    NSLayoutConstraint.activate([badge.widthAnchor.constraint(equalToConstant: 28), badge.heightAnchor.constraint(equalToConstant: 28)])
    for view in [timing, badge] {
      view.setContentHuggingPriority(.required, for: .horizontal)
      view.setContentCompressionResistancePriority(.required, for: .horizontal)
    }
    let row = DS.stack([badge, main, timing], horizontal: compact, spacing: 10)
    row.alignment = compact ? .top : .fill
    cell.backgroundColor = DS.Color.surface
    cell.contentView.backgroundColor = followed ? DS.Color.accent.softFill : .clear
    cell.contentView.addSubview(row)
    row.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      row.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 12),
      row.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -12),
      row.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 12),
      row.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -12),
    ])
    let canOpen = relay || canOpen(lane)
    cell.accessoryView = relay ? UIImageView(image: UIImage(systemName: expanded ? "chevron.down" : "chevron.right")) : nil
    cell.accessoryType = !relay && canOpen ? .disclosureIndicator : .none
    cell.accessibilityHint = relay ? (expanded ? "Staffelbesetzung ausblenden" : "Staffelbesetzung anzeigen") : nil
    cell.selectionStyle = canOpen ? .default : .none
    cell.isAccessibilityElement = true
    cell.accessibilityTraits = canOpen ? .button : .staticText
    cell.accessibilityIdentifier = "heat-lane-\(lane["lane"] ?? "unknown")"
    cell.accessibilityLabel = ([number, name, identity, "Meldezeit \(entry)"] + (finished || code != nil ? ["Ergebnis \(result)"] : []) + a11yPlaces + facts + legDetails).joined(separator: ", ")
    return cell
  }
  private func canOpen(_ lane: Fields) -> Bool { finished && (lane["swimTime"] is Int || lane["status"] is String) }
  override func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
    let lane = sorted[indexPath.row]
    guard let swimmer = lane["swimmer"] as? Fields else { return nil }
    let swimmerID = swimmer["id"] as? String
    return UIContextMenuConfiguration(identifier: swimmerID as NSString?, previewProvider: { [weak self] in
      guard let self else { return nil }; return self.onPreviewProfile?(swimmer)
    }) { [weak self] _ in
      guard let self else { return nil }
      var actions = [UIAction(title: "Profil öffnen") { [weak self] _ in self?.onProfile?(swimmer) }]
      if self.canOpen(lane) { actions.append(UIAction(title: "Laufdetails öffnen") { [weak self] _ in if let id = (swimmer["id"] as? String) { self?.onSwim?(id) } }) }
      return UIMenu(children: actions)
    }
  }
  override func tableView(_ tableView: UITableView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionCommitAnimating) {
    guard let swimmerID = configuration.identifier as? String,
          let lane = lanes.first(where: { ($0["swimmer"] as? Fields)?["id"] as? String == swimmerID }),
          let swimmer = lane["swimmer"] as? Fields else { return }
    animator.addCompletion { [weak self] in self?.onProfile?(swimmer) }
  }
  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    let lane = sorted[indexPath.row]
    if let id = lane["id"] as? String {
      if !expandedTeams.insert(id).inserted { expandedTeams.remove(id) }
      tableView.reloadRows(at: [indexPath], with: .automatic)
      return
    }
    if canOpen(lane), let id = (lane["swimmer"] as? Fields)?["id"] as? String { onSwim?(id) }
  }

  private func chartSeries() -> [HeatSplitSeries] {
    lanes.compactMap { lane -> HeatSplitSeries? in
      guard let time = lane["swimTime"] as? Int, let splits = lane["splits"] as? [[String: Int]], splits.count >= 2 else { return nil }
      let swimmer = lane["swimmer"] as? Fields
      let name = "B\(lane["lane"] ?? "–") \(swimmer?["lastName"] ?? "")"
      return HeatSplitSeries(id: swimmer?["id"] as? String ?? name, label: name, finish: time,
        points: splits.compactMap { split in
          guard let distance = split["to"], let segment = split["segment"], let cumulative = split["cumulative"] else { return nil }
          return HeatSplitPoint(id: distance, segment: Double(segment) / 100, cumulative: Double(cumulative) / 100)
        })
    }.sorted { $0.finish < $1.finish }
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

private struct HeatSplitPoint: Identifiable {
  let id: Int
  let segment: Double
  let cumulative: Double
}
private struct HeatSplitSeries: Identifiable {
  let id: String
  let label: String
  let finish: Int
  let points: [HeatSplitPoint]
}
private struct HeatSplitChart: View {
  let series: [HeatSplitSeries]
  @State private var selected: Set<String>
  @State private var cumulative = false
  init(series: [HeatSplitSeries]) {
    self.series = series
    _selected = State(initialValue: Set(series.prefix(3).map(\.id)))
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Picker("Split-Zeit", selection: $cumulative) {
        Text("Abschnitt").tag(false)
        Text("Gesamt").tag(true)
      }.pickerStyle(.segmented)
      Chart(series.filter { selected.contains($0.id) }) { swimmer in
        ForEach(swimmer.points) { point in
          LineMark(x: .value("Distanz", point.id), y: .value("Sekunden", cumulative ? point.cumulative : point.segment))
            .foregroundStyle(by: .value("Bahn", swimmer.label)).symbol(by: .value("Bahn", swimmer.label))
        }
      }
      .chartXAxisLabel("Distanz (m)")
      .chartYAxisLabel("Sekunden")
      .chartLegend(.hidden)
      .frame(height: 190)
      .accessibilityLabel("Split-Grafik")
      ScrollView(.horizontal) {
        HStack {
          ForEach(series) { swimmer in
            Button {
              if selected.contains(swimmer.id) {
                if selected.count > 1 { selected.remove(swimmer.id) }
              } else { selected.insert(swimmer.id) }
            } label: {
              Label(swimmer.label, systemImage: selected.contains(swimmer.id) ? "checkmark.circle.fill" : "circle")
            }
            .buttonStyle(.bordered)
            .accessibilityAddTraits(selected.contains(swimmer.id) ? .isSelected : [])
          }
        }
      }.scrollIndicators(.hidden)
    }.padding(12).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
  }
}

private func heatButton(_ title: String, accent: Bool = false, handler: @escaping () -> Void) -> UIButton {
  var config: UIButton.Configuration = accent ? .tinted() : .gray()
  config.title = title
  config.buttonSize = .small
  let button = UIButton(configuration: config, primaryAction: UIAction { _ in handler() })
  button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
  return button
}
