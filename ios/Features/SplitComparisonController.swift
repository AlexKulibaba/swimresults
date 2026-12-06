import UIKit

/// Every point is an actual common measurement; the slider snaps to measured distances.
final class SplitComparisonController: UIViewController {
  private struct Point {
    var distance: Int
    var first: Int
    var second: Int
    var gap: Int { second - first }
  }

  private let points: [Point]
  private let contenders: [[String: Any]]
  private let plot = GapPlot()
  private let slider = MeasuredSplitSlider()
  private var rows: [SwimMetricRow] = []
  private var selected = 0

  init(_ comparison: [String: Any]) {
    contenders = ["first", "second"].map { comparison[$0] as? [String: Any] ?? [:] }
    points = (comparison["splits"] as? [[String: Int]] ?? []).compactMap {
      guard let distance = $0["distance"], let first = $0["first"], let second = $0["second"] else { return nil }
      return Point(distance: distance, first: first, second: second)
    }
    super.init(nibName: nil, bundle: nil)
    title = "Laufvergleich"
    navigationItem.largeTitleDisplayMode = .never
  }

  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    let body = SwimResultLayout.install(in: view)
    let summary = SwimResultLayout.card()
    summary.addArrangedSubview(SwimResultLayout.heading("Laufvergleich", style: .title2))
    let names = contenders.map { SwimResultLayout.swimmerName($0["swimmer"] as? [String: Any] ?? [:]) }
    let contenders = contenders.enumerated().map { index, contender in
      let marker = index == 0 ? "A" : "B"
      let round = (contender["round"] as? String).map(DisplayFormat.roundName)
      let event = [contender["eventNumber"].map { "WK \($0)" }, round].compactMap { $0 }.joined(separator: " · ")
      var views: [UIView] = [DS.label("\(marker) · \(names[index])", style: .subheadline, weight: .semibold)]
      if !event.isEmpty { views.append(DS.label(event, style: .caption1, color: DS.Color.inkSecondary)) }
      return DS.stack(views, spacing: 2)
    }
    summary.addArrangedSubview(SwimMetricRow(columns: contenders, label: nil))
    body.addArrangedSubview(summary)
    guard !points.isEmpty else {
      summary.addArrangedSubview(DS.label("Keine gemeinsamen Messpunkte", style: .subheadline))
      return
    }

    let card = SwimResultLayout.card()
    card.addArrangedSubview(SwimResultLayout.heading("Abstand nach Distanz"))
    card.addArrangedSubview(DS.label("Differenz: Zeit B − Zeit A. Ein Plus bedeutet, dass A vorne liegt.",
                                      style: .footnote, color: DS.Color.inkSecondary))
    plot.points = points.map { ($0.distance, $0.gap) }
    plot.isAccessibilityElement = false // Every point and its gap can be read in the rows below.
    card.addArrangedSubview(plot)
    plot.heightAnchor.constraint(equalToConstant: 104).isActive = true
    if points.count > 1 {
      slider.maximumValue = Float(points.count - 1)
      slider.accessibilityLabel = "Messpunkt"
      slider.accessibilityIdentifier = "comparison-measured-split"
      slider.addTarget(self, action: #selector(selectFromSlider), for: .valueChanged)
      card.addArrangedSubview(slider)
    }
    body.addArrangedSubview(card)

    let table = SwimResultLayout.card()
    table.addArrangedSubview(SwimResultLayout.heading("Zwischenzeiten"))
    let headings = ["Distanz", "Zeit A", "Zeit B", "Differenz"]
    table.addArrangedSubview(SwimMetricRow.header(headings))
    for (index, point) in points.enumerated() {
      let distance = "\(point.distance) m"
      let first = DisplayFormat.time(point.first)
      let second = DisplayFormat.time(point.second)
      let delta = DisplayFormat.delta(point.gap, status: nil)?.text ?? "—"
      let gap = DS.resultDeltaBadge(delta, favorable: point.gap == 0 ? nil : point.gap > 0)
      let leader = point.gap == 0 ? "Gleichauf" : "\(point.gap > 0 ? "A" : "B") liegt vorne"
      let row = SwimMetricRow(values: [SwimResultLayout.metric(distance), SwimResultLayout.metric(first),
                                        SwimResultLayout.metric(second), gap], headings: headings,
                              label: "\(point.distance) Meter, A: \(first), B: \(second), Differenz: \(delta), \(leader)")
      row.accessibilityIdentifier = "comparison-split-\(point.distance)"
      row.layer.cornerRadius = DS.Radius.badge
      if points.count > 1 {
        row.accessibilityTraits = .button
        row.onActivate = { [weak self] in self?.selectPoint(index) }
        row.addGestureRecognizer(UITapGestureRecognizer(target: row, action: #selector(SwimMetricRow.activate)))
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
      }
      rows.append(row)
      table.addArrangedSubview(row)
    }
    body.addArrangedSubview(table)
    selectPoint(0)
  }

  @objc private func selectFromSlider() { selectPoint(Int(slider.value.rounded())) }

  private func selectPoint(_ index: Int) {
    guard points.indices.contains(index) else { return }
    rows[selected].backgroundColor = nil
    rows[selected].accessibilityTraits.remove(.selected)
    selected = index
    slider.value = Float(index)
    slider.accessibilityValue = rows[index].accessibilityLabel
    plot.selected = index
    if points.count > 1 {
      rows[index].backgroundColor = DS.Color.accent.softFill
      rows[index].accessibilityTraits.insert(.selected)
    }
  }
}

private final class MeasuredSplitSlider: UISlider {
  override func accessibilityIncrement() { step(1) }
  override func accessibilityDecrement() { step(-1) }

  private func step(_ delta: Float) {
    value = min(maximumValue, max(minimumValue, value.rounded() + delta))
    sendActions(for: .valueChanged)
  }
}

private final class GapPlot: UIView {
  var points: [(distance: Int, gap: Int)] = [] { didSet { setNeedsDisplay() } }
  var selected = 0 { didSet { setNeedsDisplay() } }

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = DS.Color.surfaceSubtle
    layer.cornerRadius = DS.Radius.card
    contentMode = .redraw
    registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) {
      (view: GapPlot, _) in view.setNeedsDisplay()
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  override func draw(_ rect: CGRect) {
    guard !points.isEmpty else { return }
    let box = bounds.insetBy(dx: 10, dy: 10)
    let mid = box.midY
    let zero = UIBezierPath()
    zero.move(to: CGPoint(x: box.minX, y: mid))
    zero.addLine(to: CGPoint(x: box.maxX, y: mid))
    DS.Color.borderStrong.setStroke()
    zero.stroke()
    let xmax = CGFloat(max(1, points.last?.distance ?? 1))
    let ymax = CGFloat(max(1, points.map { abs($0.gap) }.max() ?? 1))
    for (i, p) in points.enumerated() {
      let x = box.minX + box.width * CGFloat(p.distance) / xmax
      let y = mid - box.height / 2 * CGFloat(p.gap) / ymax
      let radius: CGFloat = i == selected ? 6 : 3
      (i == selected ? DS.Color.accent.ink : DS.Color.inkMuted).setFill()
      UIBezierPath(ovalIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)).fill()
    }
  }
}
