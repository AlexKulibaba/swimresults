import UIKit

/// Every point is an actual common measurement; the slider snaps to measured distances.
/// Gaps read from the first swimmer's side: positive means the first swimmer is ahead.
final class SplitComparisonController: UITableViewController {
  private let points: [[String: Int]]
  private let names: [String]
  private let difference: Int?
  private let plot = GapPlot()
  private let slider = UISlider()
  init(_ comparison: [String: Any]) {
    points = comparison["splits"] as? [[String: Int]] ?? []
    names = ["first", "second"].compactMap {
      (comparison[$0] as? [String: Any])?["swimmer"] as? [String: Any]
    }.map { "\($0["firstName"] ?? "") \($0["lastName"] ?? "")" }
    difference = comparison["difference"] as? Int
    super.init(style: .insetGrouped)
    title = "Vergleich"
  }
  required init?(coder: NSCoder) { fatalError() }
  override func viewDidLoad() {
    super.viewDidLoad()
    tableView.backgroundColor = DS.Color.canvas
    plot.points = points
    plot.backgroundColor = .clear
    plot.registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (plot: GapPlot, _) in
      plot.setNeedsDisplay()
    }
    plot.isAccessibilityElement = true
    plot.accessibilityLabel = "Abstand je Zwischenzeit"
    plot.heightAnchor.constraint(equalToConstant: 110).isActive = true
    slider.minimumValue = 0
    slider.maximumValue = Float(max(1, points.count - 1))
    slider.isEnabled = points.count > 1
    slider.accessibilityLabel = "Gemessene Zwischenzeit"
    slider.addTarget(self, action: #selector(selectPoint), for: .valueChanged)
    var rows: [UIView] = [
      DS.label("Zwischenzeiten-Vergleich", style: .caption1, weight: .bold, color: DS.Color.inkSecondary),
      DS.label(names.joined(separator: " vs. "), style: .title3, weight: .bold),
    ]
    if let difference {
      let text = difference == 0 ? "Zeitgleich"
        : "\(names.first ?? "") \(difference > 0 ? "vorn" : "zurück") · \(DisplayFormat.seconds(abs(difference)))"
      rows.append(DS.badge(text, tone: difference > 0 ? .green : difference < 0 ? .red : .neutral, mono: true))
    }
    rows += [plot, slider]
    let card = DS.stack(rows, spacing: 8, alignment: .leading)
    for view in [plot, slider] { view.widthAnchor.constraint(equalTo: card.layoutMarginsGuide.widthAnchor).isActive = true }
    card.isLayoutMarginsRelativeArrangement = true
    card.directionalLayoutMargins = .init(top: 14, leading: 14, bottom: 14, trailing: 14)
    DS.styleCard(card, traits: traitCollection)
    let header = DS.stack([card], padding: .init(top: 14, leading: 16, bottom: 8, trailing: 16))
    tableView.tableHeaderView = header
    selectPoint()
  }
  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    guard let header = tableView.tableHeaderView, tableView.bounds.width > 0 else { return }
    let size = header.systemLayoutSizeFitting(CGSize(width: tableView.bounds.width, height: 0),
                                              withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
    let fitted = CGSize(width: tableView.bounds.width, height: ceil(size.height))
    if header.frame.size != fitted {
      header.frame.size = fitted
      tableView.tableHeaderView = header
    }
  }
  @objc private func selectPoint() {
    let n = min(points.count - 1, Int(slider.value.rounded()))
    guard n >= 0 else { return }
    slider.value = Float(n)
    slider.accessibilityValue = "\(points[n]["distance"] ?? 0) Meter"
    plot.selected = n
    tableView.selectRow(at: IndexPath(row: n + 1, section: 0), animated: false, scrollPosition: .none)
  }
  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
    points.isEmpty ? 0 : points.count + 1
  }
  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath)
    -> UITableViewCell
  {
    let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
    cell.backgroundColor = DS.Color.surface
    let selected = UIView()
    selected.backgroundColor = DS.Color.accent.softFill
    cell.selectedBackgroundView = selected
    guard indexPath.row > 0 else {
      let columns = ["Distanz"] + names.map { $0.split(separator: " ").last.map(String.init) ?? $0 } + ["Abstand"]
      embed(row(columns.map { DS.label($0, style: .caption1, weight: .semibold, color: DS.Color.inkMuted, lines: 1) }), in: cell)
      cell.selectionStyle = .none
      cell.accessibilityElementsHidden = true
      return cell
    }
    let p = points[indexPath.row - 1]
    let distance = "\(p["distance"] ?? 0) m"
    let first = DisplayFormat.time(p["first"]), second = DisplayFormat.time(p["second"])
    let gap = p["gap"] ?? 0
    let pill = DS.badge((gap > 0 ? "+" : gap < 0 ? "−" : "±") + DisplayFormat.seconds(abs(gap)),
                        tone: gap > 0 ? .green : gap < 0 ? .red : .neutral, mono: true)
    let pillWrap = DS.stack([UIView(), pill], axis: .horizontal, alignment: .center)
    embed(row([
      DS.label(distance, style: .body, mono: true, lines: 1),
      DS.label(first, style: .body, weight: gap >= 0 ? .semibold : .regular, mono: true, lines: 1),
      DS.label(second, style: .body, weight: gap <= 0 ? .semibold : .regular, mono: true, lines: 1),
      pillWrap,
    ]), in: cell)
    cell.isAccessibilityElement = true
    cell.accessibilityLabel = "\(distance), \(names.first ?? "") \(first), \(names.last ?? "") \(second), Abstand \(pill.text ?? "")"
    return cell
  }
  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    guard indexPath.row > 0 else { return }
    slider.value = Float(indexPath.row - 1)
    selectPoint()
  }
  private func row(_ views: [UIView]) -> UIView {
    views.dropFirst().forEach { ($0 as? UILabel)?.textAlignment = .right }
    for view in views.compactMap({ $0 as? UILabel }) {
      view.adjustsFontSizeToFitWidth = true
      view.minimumScaleFactor = 0.7
    }
    let stack = DS.stack(views, axis: .horizontal, spacing: 8, alignment: .center)
    stack.distribution = .fillEqually
    return stack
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
private final class GapPlot: UIView {
  var points = [[String: Int]]() { didSet { setNeedsDisplay() } }
  var selected = 0 { didSet { setNeedsDisplay() } }
  override func draw(_ rect: CGRect) {
    guard !points.isEmpty else { return }
    let box = bounds.insetBy(dx: 8, dy: 8)
    let mid = box.midY
    let zero = UIBezierPath()
    zero.move(to: CGPoint(x: box.minX, y: mid))
    zero.addLine(to: CGPoint(x: box.maxX, y: mid))
    DS.Color.borderStrong.setStroke()
    zero.stroke()
    let xmax = CGFloat(max(1, points.last?["distance"] ?? 1))
    let ymax = CGFloat(max(1, points.map { abs($0["gap"] ?? 0) }.max() ?? 1))
    for (i, p) in points.enumerated() {
      let gap = p["gap"] ?? 0
      let x = box.minX + box.width * CGFloat(p["distance"] ?? 0) / xmax
      let y = mid - box.height / 2 * CGFloat(gap) / ymax
      let color = gap > 0 ? DS.Color.positive.ink : gap < 0 ? DS.Color.danger.ink : DS.Color.inkMuted
      color.resolvedColor(with: traitCollection).setFill()
      let radius: CGFloat = i == selected ? 6 : 4
      UIBezierPath(ovalIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)).fill()
      if i == selected {
        DS.Color.inkPrimary.resolvedColor(with: traitCollection).setStroke()
        let ring = UIBezierPath(ovalIn: CGRect(x: x - radius - 2, y: y - radius - 2, width: radius * 2 + 4, height: radius * 2 + 4))
        ring.lineWidth = 1.5
        ring.stroke()
      }
    }
  }
}
