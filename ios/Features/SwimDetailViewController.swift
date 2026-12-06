import UIKit

final class SwimDetailViewController: UIViewController {
  private let result: [String: Any]
  private let openHeat: (() -> Void)?
  private let openProfile: () -> Void
  private let compare: (() -> Void)?

  init(_ result: [String: Any], openHeat: (() -> Void)?, openProfile: @escaping () -> Void,
       compare: (() -> Void)?) {
    self.result = result
    self.openHeat = openHeat
    self.openProfile = openProfile
    self.compare = compare
    super.init(nibName: nil, bundle: nil)
    title = "Startdetails"
    navigationItem.largeTitleDisplayMode = .never
  }

  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    let body = SwimResultLayout.install(in: view)
    body.addArrangedSubview(makeHero())
    let actions = SwimResultLayout.card()
    if let openHeat {
      actions.addArrangedSubview(action("Lauf öffnen", icon: "list.number", handler: openHeat))
    }
    actions.addArrangedSubview(action("Schwimmerprofil", icon: "person.crop.circle", handler: openProfile))
    if let compare {
      actions.addArrangedSubview(action("Mit anderem Lauf vergleichen", icon: "arrow.left.arrow.right", handler: compare))
    }
    body.addArrangedSubview(actions)
    if let splits = result["splits"] as? [[String: Int]], !splits.isEmpty {
      body.addArrangedSubview(makeSplits(splits))
    }
  }

  private func makeHero() -> UIView {
    let card = SwimResultLayout.card()
    let event = DisplayFormat.cleanEventName(result["eventName"] as? String ?? "Wettkampf")
    let round = (result["round"] as? String).map(DisplayFormat.roundName)
    let kicker = [result["eventNumber"].map { "WK \($0)" }, round].compactMap { $0 }
    if !kicker.isEmpty {
      card.addArrangedSubview(DS.label(kicker.joined(separator: " · "), style: .caption1,
                                      weight: .semibold, color: DS.Color.inkSecondary))
    }
    let heading = SwimResultLayout.heading(event, style: .title2)
    heading.accessibilityIdentifier = "swim-detail-event"
    card.addArrangedSubview(heading)
    if let swimmer = result["swimmer"] as? [String: Any] {
      card.addArrangedSubview(DS.label(SwimResultLayout.swimmerName(swimmer), style: .subheadline,
                                      color: DS.Color.inkSecondary))
    }

    let status = result["status"] as? String
    let time = result["swimTime"] as? Int
    let resultText = DisplayFormat.statusDisplay(status) ?? time.map { DisplayFormat.time($0) } ?? "—"
    let timeLabel = DS.label(resultText, style: .largeTitle, weight: .bold,
                             color: status == nil ? DS.Color.inkPrimary : DS.Color.danger.ink, mono: true)
    timeLabel.accessibilityLabel = "Ergebnis: \(resultText)"
    timeLabel.accessibilityIdentifier = "swim-detail-result"
    card.addArrangedSubview(timeLabel)
    if time != nil, let delta = result["differenceFromEntryTime"] as? Int,
       let display = DisplayFormat.delta(delta, status: status) {
      let badge = DS.resultDeltaBadge(display.text, favorable: delta == 0 ? nil : delta < 0)
      badge.accessibilityIdentifier = "swim-detail-entry-delta"
      badge.accessibilityLabel = "\(display.text) zur Meldezeit"
      card.addArrangedSubview(DS.stack([badge], alignment: .leading))
    }

    if status == nil, let places = result["places"] as? [[String: Any]] {
      let medals = result["awardsMedals"] as? Bool == true
      for place in places {
        guard let rank = place["place"] as? Int, rank > 0 else { continue }
        let group = place["group"] as? String ?? ""
        let name = group.isEmpty ? "Platz \(rank)" : "Platz \(rank) · \(group)"
        if medals {
          let badge = PlacementSplitBadgeView(place: rank, group: group, awardsMedals: true)
          badge.isAccessibilityElement = true
          badge.accessibilityTraits = .staticText
          badge.accessibilityLabel = name
          card.addArrangedSubview(DS.stack([badge], alignment: .leading))
        } else {
          card.addArrangedSubview(DS.label(name, style: .footnote, weight: .semibold, color: DS.Color.inkSecondary))
        }
      }
    }
    let facts = [
      ("Meldezeit", (result["entryTime"] as? Int).map { DisplayFormat.time($0) }),
      ("Vorlaufzeit", (result["prelimTime"] as? Int).map { DisplayFormat.time($0) }),
      ("Reaktionszeit", (result["reactionTime"] as? Int).map(DisplayFormat.seconds)),
    ].compactMap { name, value in value.map { (name, $0) } }
    if !facts.isEmpty {
      let items = facts.map { name, value in
        DS.stack([DS.label(name, style: .footnote, color: DS.Color.inkSecondary),
                  DS.label(value, style: .subheadline, weight: .semibold, mono: true)], spacing: 2)
      }
      card.addArrangedSubview(SwimMetricRow(columns: items, label: facts.map { "\($0.0): \($0.1)" }.joined(separator: ", ")))
    }
    return card
  }

  private func makeSplits(_ splits: [[String: Int]]) -> UIView {
    let card = SwimResultLayout.card()
    let headings = ["Distanz", "Zwischenzeit", "Abschnitt"]
    card.addArrangedSubview(SwimResultLayout.heading("Zwischenzeiten"))
    card.addArrangedSubview(SwimMetricRow.header(headings))
    let measured = splits.compactMap { fields -> (from: Int, to: Int, total: Int, segment: Int)? in
      guard let from = fields["from"], let to = fields["to"], let total = fields["cumulative"],
            let segment = fields["segment"] else { return nil }
      return (from, to, total, segment)
    }
    let byLength = Dictionary(grouping: measured, by: { $0.to - $0.from })
    var hasHighlights = false
    for split in measured {
      // Do not rank unlike segment lengths when a measurement was skipped.
      let comparable = byLength[split.to - split.from, default: []].map(\.segment).filter { $0 > 0 }
      var note: String?
      var tone: DS.BadgeTone?
      if let fastest = comparable.min(), let slowest = comparable.max(), fastest < slowest {
        if split.segment == fastest { note = "Schnellster Abschnitt"; tone = .green }
        if split.segment == slowest { note = "Langsamster Abschnitt"; tone = .red }
      }
      let distance = "\(split.to) m"
      let total = DisplayFormat.time(split.total)
      let segment = DisplayFormat.time(split.segment)
      let segmentView: UIView
      if let tone {
        hasHighlights = true
        segmentView = DS.badge("\(tone == .green ? "↑" : "↓") \(segment)", tone: tone, mono: true)
      } else {
        segmentView = SwimResultLayout.metric(segment)
      }
      let row = SwimMetricRow(values: [SwimResultLayout.metric(distance), SwimResultLayout.metric(total), segmentView],
                              headings: headings,
                              label: [distance, "Zwischenzeit \(total)", "Abschnitt \(segment)", note].compactMap { $0 }.joined(separator: ", "))
      row.accessibilityIdentifier = "swim-split-\(split.to)"
      card.addArrangedSubview(row)
    }
    if hasHighlights {
      let legend = DS.label("↑ Schnellster · ↓ Langsamster (je Abschnittslänge)", style: .caption1,
                            color: DS.Color.inkSecondary)
      legend.isAccessibilityElement = false // Spoken in each highlighted row.
      card.addArrangedSubview(legend)
    }
    return card
  }

  private func action(_ title: String, icon: String, handler: @escaping () -> Void) -> UIButton {
    var config = UIButton.Configuration.tinted()
    config.title = title
    config.image = UIImage(systemName: icon)
    config.imagePadding = 8
    config.titleLineBreakMode = .byWordWrapping
    config.contentInsets = .init(top: 10, leading: 12, bottom: 10, trailing: 12)
    config.baseForegroundColor = DS.Color.accent.ink
    config.baseBackgroundColor = DS.Color.accent.softFill
    let button = UIButton(configuration: config, primaryAction: UIAction { _ in handler() })
    button.contentHorizontalAlignment = .leading
    button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    return button
  }
}

/// Shared layout for the detail and comparison screens.
enum SwimResultLayout {
  static func install(in view: UIView) -> UIStackView {
    view.backgroundColor = DS.Color.canvas
    let scroll = UIScrollView()
    view.addSubview(scroll)
    scroll.translatesAutoresizingMaskIntoConstraints = false
    let body = DS.stack([], spacing: 12)
    body.isLayoutMarginsRelativeArrangement = true
    body.directionalLayoutMargins = .init(top: 12, leading: 16, bottom: 20, trailing: 16)
    scroll.addSubview(body)
    body.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
      scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
      body.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
      body.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
      body.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
      body.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
      body.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
    ])
    return body
  }

  static func card() -> DSCardStackView {
    let card = DS.card()
    card.spacing = 8
    card.isLayoutMarginsRelativeArrangement = true
    card.directionalLayoutMargins = .init(top: 14, leading: 14, bottom: 14, trailing: 14)
    return card
  }

  static func heading(_ text: String, style: UIFont.TextStyle = .headline) -> UILabel {
    let label = DS.label(text, style: style, weight: .bold)
    label.accessibilityTraits.insert(.header)
    return label
  }

  static func metric(_ text: String) -> UILabel {
    DS.label(text, style: .subheadline, weight: .semibold, mono: true)
  }

  static func swimmerName(_ swimmer: [String: Any]) -> String {
    [swimmer["firstName"], swimmer["lastName"]].compactMap { $0 as? String }.joined(separator: " ")
  }
}

/// Aligned columns at standard text sizes; individually labelled values when stacked.
final class SwimMetricRow: UIStackView {
  private var inlineHeadings: [UILabel] = []
  private let headerOnly: Bool
  var onActivate: (() -> Void)?

  init(columns: [UIView], label: String?, headings: [UILabel] = [], headerOnly: Bool = false) {
    self.inlineHeadings = headings
    self.headerOnly = headerOnly
    super.init(frame: .zero)
    columns.forEach(addArrangedSubview)
    spacing = 5
    isAccessibilityElement = label != nil
    accessibilityLabel = label
    accessibilityTraits = .staticText
    refreshLayout()
    registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: SwimMetricRow, _) in
      view.refreshLayout()
    }
  }

  convenience init(values: [UIView], headings: [String], label: String) {
    let labels = headings.map(Self.columnHeading)
    let columns = zip(labels, values).map { DS.stack([$0.0, $0.1], spacing: 2, alignment: .leading) }
    self.init(columns: columns, label: label, headings: labels)
  }

  static func header(_ titles: [String]) -> SwimMetricRow {
    let labels = titles.map(columnHeading)
    labels.forEach { $0.isAccessibilityElement = false }
    return SwimMetricRow(columns: labels, label: nil, headerOnly: true)
  }

  private static func columnHeading(_ title: String) -> UILabel {
    DS.label(title, style: .caption1, weight: .semibold, color: DS.Color.inkSecondary)
  }

  required init(coder: NSCoder) { fatalError() }

  private func refreshLayout() {
    let size = traitCollection.preferredContentSizeCategory
    let stacked = size.isAccessibilityCategory || size == .extraExtraLarge || size == .extraExtraExtraLarge
    axis = stacked ? .vertical : .horizontal
    distribution = stacked ? .fill : .fillEqually
    alignment = stacked ? .fill : .top
    inlineHeadings.forEach { $0.isHidden = !stacked }
    if headerOnly { isHidden = stacked }
  }

  override func accessibilityActivate() -> Bool {
    guard let onActivate else { return super.accessibilityActivate() }
    onActivate()
    return true
  }

  @objc func activate() { onActivate?() }
}
