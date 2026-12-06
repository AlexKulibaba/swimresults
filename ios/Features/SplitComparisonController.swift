import UIKit

/// Every point is an actual common measurement; the slider snaps to measured distances.
final class SplitComparisonController: UITableViewController {
  private let points: [[String: Int]]
  private let names: String
  private let plot = GapPlot()
  private let slider = UISlider()
  init(_ comparison: [String: Any]) {
    points = comparison["splits"] as? [[String: Int]] ?? []
    names = ["first", "second"].compactMap {
      (comparison[$0] as? [String: Any])?["swimmer"] as? [String: Any]
    }.map { "\($0["firstName"] ?? "") \($0["lastName"] ?? "")" }.joined(separator: " vs ")
    super.init(style: .insetGrouped)
    title = "Comparison"
  }
  required init?(coder: NSCoder) { fatalError() }
  override func viewDidLoad() {
    super.viewDidLoad()
    plot.points = points
    plot.translatesAutoresizingMaskIntoConstraints = false
    slider.minimumValue = 0
    slider.maximumValue = Float(max(1, points.count - 1))
    slider.isEnabled = points.count > 1
    slider.accessibilityLabel = "Measured split"
    slider.addTarget(self, action: #selector(selectPoint), for: .valueChanged)
    let caption = UILabel()
    caption.text = names
    caption.numberOfLines = 0
    caption.textAlignment = .center
    let stack = UIStackView(arrangedSubviews: [caption, plot, slider])
    stack.axis = .vertical
    stack.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 200)
    stack.isLayoutMarginsRelativeArrangement = true
    stack.layoutMargins = UIEdgeInsets(top: 8, left: 20, bottom: 8, right: 20)
    tableView.tableHeaderView = stack
    selectPoint()
  }
  @objc private func selectPoint() {
    let n = min(points.count - 1, Int(slider.value.rounded()))
    guard n >= 0 else { return }
    slider.value = Float(n)
    slider.accessibilityValue = "\(points[n]["distance"] ?? 0) meters"
    plot.selected = n
    tableView.selectRow(at: IndexPath(row: n, section: 0), animated: false, scrollPosition: .none)
  }
  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
    points.count
  }
  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath)
    -> UITableViewCell
  {
    let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
    let p = points[indexPath.row]
    cell.textLabel?.text = String(
      format: "%d m · gap %+.2f s", p["distance"] ?? 0, Double(p["gap"] ?? 0) / 100)
    cell.detailTextLabel?.text = String(
      format: "%.2f s vs %.2f s", Double(p["first"] ?? 0) / 100, Double(p["second"] ?? 0) / 100)
    return cell
  }
  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    slider.value = Float(indexPath.row)
    selectPoint()
  }
}
private final class GapPlot: UIView {
  var points = [[String: Int]]()
  var selected = 0 { didSet { setNeedsDisplay() } }
  override func draw(_ rect: CGRect) {
    guard !points.isEmpty else { return }
    let box = bounds.insetBy(dx: 8, dy: 8)
    let mid = box.midY
    let zero = UIBezierPath()
    zero.move(to: CGPoint(x: box.minX, y: mid))
    zero.addLine(to: CGPoint(x: box.maxX, y: mid))
    UIColor.separator.setStroke()
    zero.stroke()
    let xmax = CGFloat(max(1, points.last?["distance"] ?? 1))
    let ymax = CGFloat(max(1, points.map { abs($0["gap"] ?? 0) }.max() ?? 1))
    for (i, p) in points.enumerated() {
      let x = box.minX + box.width * CGFloat(p["distance"] ?? 0) / xmax
      let y = mid - box.height / 2 * CGFloat(p["gap"] ?? 0) / ymax
      (i == selected ? UIColor.systemOrange : UIColor.systemBlue).setFill()
      UIBezierPath(ovalIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)).fill()
    }
  }
}
