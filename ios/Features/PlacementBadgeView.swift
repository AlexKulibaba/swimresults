import CoreMotion
import UIKit

/// Metallic rank tiers matching the web app's brushed foil / anodized placement styling.
enum PlacementTier: Equatable {
  case gold, silver, bronze, top8, other

  init(place: Int, awardsMedals: Bool) {
    guard awardsMedals else { self = .other; return }
    switch place {
    case 1: self = .gold
    case 2: self = .silver
    case 3: self = .bronze
    case 4...8: self = .top8
    default: self = .other
    }
  }

  var isMetallic: Bool { self != .other }

  var gradientColors: [UIColor] {
    switch self {
    case .gold: return [hex(0xFFF4B8), hex(0xFCD34D), hex(0xF59E0B), hex(0xFDE68A)]
    case .silver: return [hex(0xFFFFFF), hex(0xE2E8F0), hex(0xB8C5D6), hex(0xEEF2F7)]
    case .bronze: return [hex(0xFFEDD5), hex(0xF3A469), hex(0xCF6D2E), hex(0xF7BE8C)]
    case .top8: return [hex(0xDBEAFE), hex(0x93C5FD), hex(0x4F94FF), hex(0xBFDBFE)]
    case .other: return []
    }
  }

  var gradientLocations: [NSNumber] {
    switch self {
    case .gold: return [0, 0.32, 0.68, 1]
    case .silver: return [0, 0.36, 0.70, 1]
    case .bronze: return [0, 0.34, 0.70, 1]
    case .top8: return [0, 0.36, 0.72, 1]
    case .other: return []
    }
  }

  /// Deep engraved numeral tone (matches the midpoint of the web app's vertical text gradient).
  var numeralColor: UIColor {
    switch self {
    case .gold: return hex(0x6B2F06)
    case .silver: return hex(0x1E293B)
    case .bronze: return hex(0x521A08)
    case .top8: return hex(0x1E3A8A)
    case .other: return .secondaryLabel
    }
  }

  var scopeColor: UIColor {
    switch self {
    case .gold: return hex(0x78350F)
    case .silver: return hex(0x334155)
    case .bronze: return hex(0x7C2D12)
    case .top8: return hex(0x1E3A8A)
    case .other: return .secondaryLabel
    }
  }

  var borderColor: UIColor {
    switch self {
    case .gold: return hex(0xD99B00)
    case .silver: return hex(0x94A3B8)
    case .bronze: return hex(0xC86D31)
    case .top8: return hex(0x3B82F6)
    case .other: return .separator
    }
  }

  var topHighlightAlpha: CGFloat {
    switch self {
    case .silver: return 0.80
    case .gold: return 0.72
    case .bronze, .top8: return 0.65
    case .other: return 0
    }
  }

  var bottomShadeAlpha: CGFloat {
    switch self {
    case .bronze: return 0.18
    case .gold: return 0.16
    case .silver, .top8: return 0.14
    case .other: return 0
    }
  }

  var shimmerAlpha: CGFloat {
    switch self {
    case .gold: return 0.34
    case .silver: return 0.42
    case .bronze: return 0.28
    case .top8: return 0.26
    case .other: return 0
    }
  }
}

/// Compacts verbose German LENEX scoring group names into dense instrument labels.
func shortPlacementGroup(_ group: String) -> String {
  let trimmed = group.trimmingCharacters(in: .whitespacesAndNewlines)
  if trimmed.range(of: #"^offene(\s+wertung)?$"#, options: [.regularExpression, .caseInsensitive]) != nil {
    return "Offen"
  }
  if let range = matchGroups(trimmed, pattern: #"^jahrgang\s+(\d{4})\s+(?:bis|-|–)\s+(\d{4})$"#), range.count == 2 {
    return "Jg \(range[0].suffix(2))–\(range[1].suffix(2))"
  }
  if let older = matchGroups(trimmed, pattern: #"^jahrgang\s+(\d{4})\s+und\s+älter$"#), older.count == 1 {
    return "Jg ≤\(older[0].suffix(2))"
  }
  if let younger = matchGroups(trimmed, pattern: #"^jahrgang\s+(\d{4})\s+und\s+jünger$"#), younger.count == 1 {
    return "Jg ≥\(younger[0].suffix(2))"
  }
  if let single = matchGroups(trimmed, pattern: #"^jahrgang\s+(\d{4})$"#), single.count == 1 {
    return "Jg \(single[0].suffix(2))"
  }
  return trimmed.replacingOccurrences(of: #"(?i)-?Wertung$"#, with: "", options: .regularExpression)
    .trimmingCharacters(in: .whitespaces)
}

/// Brushed metallic foil with a shared, ambient light direction.
final class MetallicPlateView: UIView {
  static var reactiveEnabled = true {
    didSet { MetallicLightSource.shared.updateObservers() }
  }

  private static let restingLight = CGPoint(x: 0.2, y: -0.2)
  private static let brushedGrain: CGImage? = {
    let size = 64
    var seed: UInt32 = 41
    var pixels = [UInt8]()
    pixels.reserveCapacity(size * size)
    // Constant luminance along each row keeps the brush marks seamless horizontally.
    for _ in 0..<size {
      seed = 1_664_525 &* seed &+ 1_013_904_223
      pixels.append(contentsOf: repeatElement(UInt8(seed >> 24), count: size))
    }
    guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
    return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 8,
                   bytesPerRow: size, space: CGColorSpaceCreateDeviceGray(),
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                   provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }()

  private let tier: PlacementTier
  private let angle145: Bool
  private let baseLayer = CAGradientLayer()
  private let grainLayer = CALayer()
  private let sheenLayer = CAGradientLayer()
  private let topBevel = CALayer()
  private let bottomBevel = CALayer()
  private var reactsToLight = false
  private var tracksScroll = false
  private var tilt = CGPoint.zero
  private var renderedLight: CGPoint?
  private weak var scrollView: UIScrollView?
  private var scrollObservation: NSKeyValueObservation?

  init(tier: PlacementTier, angle145: Bool = true) {
    self.tier = tier
    self.angle145 = angle145
    super.init(frame: .zero)
    clipsToBounds = true
    baseLayer.locations = tier.isMetallic ? tier.gradientLocations : [0, 0.32, 0.68, 1]
    grainLayer.contents = Self.brushedGrain

    let peak = tier.isMetallic ? tier.shimmerAlpha : 0.12
    sheenLayer.colors = [0, peak * 0.32, peak, peak * 0.13, 0].map {
      UIColor.white.withAlphaComponent($0).cgColor
    }
    topBevel.backgroundColor = UIColor.white.withAlphaComponent(tier.isMetallic ? tier.topHighlightAlpha : 0.20).cgColor
    bottomBevel.backgroundColor = UIColor.black.withAlphaComponent(tier.isMetallic ? tier.bottomShadeAlpha : 0.08).cgColor
    for surface in [baseLayer, grainLayer, sheenLayer, topBevel, bottomBevel] {
      layer.addSublayer(surface)
    }
    updateFinishColors()
    updateLight()
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: MetallicPlateView, _) in
      view.updateFinishColors()
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard bounds.width > 0, bounds.height > 0 else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    baseLayer.frame = bounds
    grainLayer.frame = bounds
    sheenLayer.frame = bounds
    // The sheen is 20° off vertical in physical space, regardless of plate aspect ratio.
    let angle = CGFloat.pi / 9
    let span = bounds.width * cos(angle) + bounds.height * sin(angle)
    let dx = span * cos(angle) / (2 * bounds.width)
    let dy = span * sin(angle) / (2 * bounds.height)
    sheenLayer.startPoint = CGPoint(x: 0.5 - dx, y: 0.5 - dy)
    sheenLayer.endPoint = CGPoint(x: 0.5 + dx, y: 0.5 + dy)
    let px = 1 / max(traitCollection.displayScale, 1)
    topBevel.frame = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: px)
    bottomBevel.frame = CGRect(x: bounds.minX, y: bounds.maxY - px, width: bounds.width, height: px)
    CATransaction.commit()
    updateScrollObservation()
    updateLight()
    if window != nil { MetallicLightSource.shared.updateMotionState() }
  }

  override var isHidden: Bool {
    didSet {
      if oldValue != isHidden, window != nil { MetallicLightSource.shared.updateMotionState() }
    }
  }

  override var alpha: CGFloat {
    didSet {
      if (oldValue > 0.01) != (alpha > 0.01), window != nil { MetallicLightSource.shared.updateMotionState() }
    }
  }

  private var isVisibleInWindow: Bool {
    guard let window, !isHidden, alpha > 0.01, !bounds.isEmpty else { return false }
    var view: UIView? = superview
    while let current = view {
      if current.isHidden || current.alpha <= 0.01 { return false }
      view = current.superview
    }
    return convert(bounds, to: window).intersects(window.bounds)
  }

  override func willMove(toWindow newWindow: UIWindow?) {
    if let window, window !== newWindow {
      configureLight(reactive: false, tracksScroll: false, tilt: .zero)
      MetallicLightSource.shared.remove(self)
    }
    super.willMove(toWindow: newWindow)
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil { MetallicLightSource.shared.add(self) }
  }

  private func updateFinishColors() {
    // Keep non-medal placements neutral and readable against their existing secondary labels.
    let neutral: [UIColor] = [.quaternarySystemFill, .tertiarySystemFill, .secondarySystemFill, .tertiarySystemFill]
    let colors = tier.isMetallic ? tier.gradientColors : neutral
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    baseLayer.colors = colors.map { $0.resolvedColor(with: traitCollection).cgColor }
    grainLayer.opacity = traitCollection.userInterfaceStyle == .dark ? 0.04 : 0.06
    CATransaction.commit()
  }

  private func configureLight(reactive: Bool, tracksScroll: Bool, tilt: CGPoint) {
    reactsToLight = reactive
    self.tracksScroll = tracksScroll
    updateScrollObservation()
    receiveTilt(tilt)
  }

  private func updateScrollObservation() {
    var ancestor = tracksScroll ? superview : nil
    while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
    let nearestScrollView = ancestor as? UIScrollView
    if nearestScrollView === scrollView, (nearestScrollView != nil) == (scrollObservation != nil) { return }
    scrollObservation = nil
    scrollView = nearestScrollView
    scrollObservation = nearestScrollView?.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        MetallicLightSource.shared.updateMotionState()
        self.updateLight()
      }
    }
  }

  private func receiveTilt(_ tilt: CGPoint) {
    self.tilt = tilt
    updateLight()
  }

  private func updateLight() {
    var light = Self.restingLight
    if reactsToLight, let window, window.bounds.height > 0 {
      let windowBounds = window.bounds
      let centerY = convert(bounds, to: window).midY
      let screenY = Self.clamp((centerY - windowBounds.minY) / windowBounds.height * 2 - 1)
      light = CGPoint(x: tilt.x, y: Self.clamp(tilt.y + 0.35 * screenY))
    }
    if let renderedLight {
      let tolerance: CGFloat = reactsToLight ? 0.005 : 0
      if abs(light.x - renderedLight.x) <= tolerance && abs(light.y - renderedLight.y) <= tolerance { return }
    }
    renderedLight = light

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let inset: CGFloat = angle145 ? 0.1 : 0
    baseLayer.startPoint = CGPoint(x: inset + 0.07 * light.x, y: 0.08 * light.y)
    baseLayer.endPoint = CGPoint(x: 1 - inset + 0.07 * light.x, y: 1 + 0.08 * light.y)
    let center = 0.5 + 0.14 * light.x + 0.08 * light.y
    sheenLayer.locations = [-0.24, -0.12, 0, 0.065, 0.20].map { NSNumber(value: Double(center + $0)) }
    topBevel.opacity = Float(0.85 - 0.15 * light.y)
    bottomBevel.opacity = Float(0.85 + 0.15 * light.y)
    CATransaction.commit()
  }

  private static func clamp(_ value: CGFloat) -> CGFloat { min(max(value, -1), 1) }

  @MainActor
  private final class MetallicLightSource {
    static let shared = MetallicLightSource()

    private let motion = CMMotionManager()
    private let observers = NSHashTable<MetallicPlateView>.weakObjects()
    private var appIsActive = UIApplication.shared.applicationState == .active
    private var reference: (roll: Double, pitch: Double)?
    private var filteredTilt = CGPoint.zero
    private var motionGeneration = 0

    private init() {
      motion.deviceMotionUpdateInterval = 1.0 / 30.0
      let notifications = NotificationCenter.default
      notifications.addObserver(self, selector: #selector(didBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
      notifications.addObserver(self, selector: #selector(willResignActive), name: UIApplication.willResignActiveNotification, object: nil)
      notifications.addObserver(self, selector: #selector(updateObservers), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    func add(_ plate: MetallicPlateView) {
      observers.add(plate)
      let reactive = isReactive
      plate.configureLight(reactive: reactive, tracksScroll: reactive, tilt: filteredTilt)
      updateMotionState()
    }

    func remove(_ plate: MetallicPlateView) {
      observers.remove(plate)
      updateMotionState()
    }

    func updateMotionState() {
      let hasVisible = isReactive && motion.isDeviceMotionAvailable && observers.allObjects.contains { $0.isVisibleInWindow }
      if hasVisible { startMotionIfNeeded() } else { stopMotion() }
    }

    @objc private func didBecomeActive() {
      appIsActive = true
      updateObservers()
    }

    @objc private func willResignActive() {
      appIsActive = false
      updateObservers()
    }

    private var isReactive: Bool {
      MetallicPlateView.reactiveEnabled && appIsActive && UIApplication.shared.applicationState == .active
        && !UIAccessibility.isReduceMotionEnabled
    }

    @objc func updateObservers() {
      let plates = observers.allObjects
      let reactive = !plates.isEmpty && isReactive
      for plate in plates {
        plate.configureLight(reactive: reactive, tracksScroll: reactive, tilt: filteredTilt)
      }
      updateMotionState()
    }

    private func startMotionIfNeeded() {
      guard !motion.isDeviceMotionActive else { return }
      motionGeneration += 1
      let generation = motionGeneration
      motion.startDeviceMotionUpdates(to: .main) { [weak self] sample, _ in
        MainActor.assumeIsolated {
          guard let self, self.motionGeneration == generation, let sample else { return }
          self.receiveAttitude(sample.attitude)
        }
      }
    }

    private func stopMotion() {
      if motion.isDeviceMotionActive {
        motionGeneration += 1
        motion.stopDeviceMotionUpdates()
      }
      reference = nil
      filteredTilt = .zero
    }

    private func receiveAttitude(_ attitude: CMAttitude) {
      let visiblePlates = observers.allObjects.filter { $0.isVisibleInWindow }
      guard !visiblePlates.isEmpty else { stopMotion(); return }
      if reference == nil { reference = (attitude.roll, attitude.pitch) }
      guard let reference else { return }
      let roll = (attitude.roll - reference.roll).remainder(dividingBy: 2 * .pi)
      let pitch = attitude.pitch - reference.pitch
      let targetX = MetallicPlateView.clamp(CGFloat(roll / 0.45))
      let targetY = MetallicPlateView.clamp(CGFloat(pitch / 0.45))
      filteredTilt.x += 0.14 * (targetX - filteredTilt.x)
      filteredTilt.y += 0.14 * (targetY - filteredTilt.y)
      for plate in visiblePlates { plate.receiveTilt(filteredTilt) }
    }
  }
}

/// Split keycap placement badge (`[ 1 | OFFEN ]`), matching the web app's `PlacementDisplay`.
final class PlacementSplitBadgeView: UIView {
  private let tier: PlacementTier
  private let divider = UIView()

  init(place: Int, group: String, awardsMedals: Bool, compact: Bool = false) {
    self.tier = PlacementTier(place: place, awardsMedals: awardsMedals)
    super.init(frame: .zero)
    layer.cornerRadius = 6
    layer.cornerCurve = .continuous
    layer.borderWidth = 1
    clipsToBounds = true

    let rankPlate = MetallicPlateView(tier: tier, angle145: false)
    let rankLabel = UILabel()
    rankLabel.text = "\(place)"
    rankLabel.textAlignment = .center
    rankLabel.textColor = tier.numeralColor
    let rankFont = UIFont.monospacedDigitSystemFont(ofSize: compact ? 11.5 : 12.5,
                                                    weight: tier.isMetallic ? .black : .bold)
    rankLabel.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(for: rankFont)
    rankLabel.adjustsFontForContentSizeCategory = true
    if tier.isMetallic {
      rankLabel.shadowColor = UIColor.white.withAlphaComponent(0.55)
      rankLabel.shadowOffset = CGSize(width: 0, height: 1)
    }
    rankPlate.addSubview(rankLabel)
    rankLabel.translatesAutoresizingMaskIntoConstraints = false
    let hPad: CGFloat = compact ? 5 : 6
    let vPad: CGFloat = compact ? 2.5 : 3.5
    NSLayoutConstraint.activate([
      rankPlate.widthAnchor.constraint(greaterThanOrEqualToConstant: compact ? 20 : 23),
      rankLabel.leadingAnchor.constraint(equalTo: rankPlate.leadingAnchor, constant: hPad),
      rankLabel.trailingAnchor.constraint(equalTo: rankPlate.trailingAnchor, constant: -hPad),
      rankLabel.topAnchor.constraint(equalTo: rankPlate.topAnchor, constant: vPad),
      rankLabel.bottomAnchor.constraint(equalTo: rankPlate.bottomAnchor, constant: -vPad),
    ])

    let scopeBox = UIView()
    scopeBox.backgroundColor = .secondarySystemGroupedBackground
    let scopeLabel = UILabel()
    scopeLabel.text = shortPlacementGroup(group).uppercased()
    scopeLabel.textColor = .secondaryLabel
    let scopeFont = UIFont.systemFont(ofSize: compact ? 9.5 : 10.5, weight: .bold)
    scopeLabel.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(for: scopeFont)
    scopeLabel.adjustsFontForContentSizeCategory = true
    scopeBox.addSubview(scopeLabel)
    scopeLabel.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      scopeLabel.leadingAnchor.constraint(equalTo: scopeBox.leadingAnchor, constant: compact ? 5.5 : 7),
      scopeLabel.trailingAnchor.constraint(equalTo: scopeBox.trailingAnchor, constant: compact ? -5.5 : -7),
      scopeLabel.topAnchor.constraint(equalTo: scopeBox.topAnchor, constant: vPad),
      scopeLabel.bottomAnchor.constraint(equalTo: scopeBox.bottomAnchor, constant: -vPad),
    ])

    divider.widthAnchor.constraint(equalToConstant: 1).isActive = true

    let row = UIStackView(arrangedSubviews: [rankPlate, divider, scopeBox])
    row.axis = .horizontal
    row.alignment = .fill
    addSubview(row)
    row.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(equalTo: trailingAnchor),
      row.topAnchor.constraint(equalTo: topAnchor),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])

    setContentHuggingPriority(.required, for: .horizontal)
    setContentCompressionResistancePriority(.required, for: .horizontal)
    applyBorderColors()
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: PlacementSplitBadgeView, _) in
      view.applyBorderColors()
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  private func applyBorderColors() {
    let border = tier.borderColor.resolvedColor(with: traitCollection)
    layer.borderColor = border.cgColor
    divider.backgroundColor = tier.isMetallic ? border.withAlphaComponent(0.45) : border
  }
}

private func hex(_ rgb: UInt32) -> UIColor {
  UIColor(
    red: CGFloat((rgb >> 16) & 0xFF) / 255,
    green: CGFloat((rgb >> 8) & 0xFF) / 255,
    blue: CGFloat(rgb & 0xFF) / 255,
    alpha: 1)
}

private func matchGroups(_ text: String, pattern: String) -> [String]? {
  guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
        let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else {
    return nil
  }
  return (1..<match.numberOfRanges).compactMap { index in
    Range(match.range(at: index), in: text).map { String(text[$0]) }
  }
}
