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

/// Brushed metallic foil surface with bevel hairlines and a subtle diagonal sheen sweep.
final class MetallicPlateView: UIView {
  private let tier: PlacementTier
  private let baseGradient = CAGradientLayer()
  private let sheenLayer = CAGradientLayer()
  private let topHighlight = CALayer()
  private let bottomShade = CALayer()
  private var didStartAnimation = false

  init(tier: PlacementTier, angle145: Bool = true) {
    self.tier = tier
    super.init(frame: .zero)
    clipsToBounds = true
    guard tier.isMetallic else {
      backgroundColor = .tertiarySystemFill
      return
    }

    baseGradient.colors = tier.gradientColors.map(\.cgColor)
    baseGradient.locations = tier.gradientLocations
    baseGradient.startPoint = angle145 ? CGPoint(x: 0.1, y: 0) : CGPoint(x: 0, y: 0)
    baseGradient.endPoint = angle145 ? CGPoint(x: 0.9, y: 1) : CGPoint(x: 1, y: 1)
    layer.insertSublayer(baseGradient, at: 0)

    let peak = UIColor.white.withAlphaComponent(tier.shimmerAlpha).cgColor
    let clear = UIColor.white.withAlphaComponent(0).cgColor
    sheenLayer.colors = [clear, clear, peak, clear, clear]
    sheenLayer.locations = [0, 0.38, 0.5, 0.62, 1]
    sheenLayer.startPoint = CGPoint(x: 0, y: 0.15)
    sheenLayer.endPoint = CGPoint(x: 1, y: 0.85)
    layer.insertSublayer(sheenLayer, above: baseGradient)

    topHighlight.backgroundColor = UIColor.white.withAlphaComponent(tier.topHighlightAlpha).cgColor
    bottomShade.backgroundColor = UIColor.black.withAlphaComponent(tier.bottomShadeAlpha).cgColor
    layer.addSublayer(topHighlight)
    layer.addSublayer(bottomShade)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard tier.isMetallic, bounds.width > 0, bounds.height > 0 else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    baseGradient.frame = bounds
    let sheenWidth = max(bounds.width, bounds.height) * 2.2
    sheenLayer.frame = CGRect(x: -sheenWidth, y: -bounds.height * 0.25,
                              width: sheenWidth, height: bounds.height * 1.5)
    let px = 1 / max(traitCollection.displayScale, 1)
    topHighlight.frame = CGRect(x: 0, y: 0, width: bounds.width, height: px)
    bottomShade.frame = CGRect(x: 0, y: bounds.height - px, width: bounds.width, height: px)
    CATransaction.commit()
    updateAnimation()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil {
      updateAnimation()
    } else {
      sheenLayer.removeAnimation(forKey: "metallicSheen")
      didStartAnimation = false
    }
  }

  private func updateAnimation() {
    guard tier.isMetallic, window != nil, bounds.width > 0 else { return }
    if UIAccessibility.isReduceMotionEnabled {
      sheenLayer.removeAnimation(forKey: "metallicSheen")
      sheenLayer.isHidden = true
      didStartAnimation = false
      return
    }
    sheenLayer.isHidden = false
    guard !didStartAnimation else { return }
    didStartAnimation = true

    // Slow, subtle glint sweep followed by a calm pause so badges feel machined, not flashy.
    let travel = bounds.width + sheenLayer.bounds.width
    let sweep = CAKeyframeAnimation(keyPath: "transform.translation.x")
    sweep.values = [0, 0, travel, travel]
    sweep.keyTimes = [0, 0.62, 0.88, 1.0]
    sweep.timingFunctions = [
      CAMediaTimingFunction(name: .linear),
      CAMediaTimingFunction(name: .easeInEaseOut),
      CAMediaTimingFunction(name: .linear),
    ]
    sweep.duration = 6.0
    sweep.repeatCount = .infinity
    sweep.isRemovedOnCompletion = false
    // Offset slightly per tier so adjacent badges don't flash in lockstep.
    let phaseOffset: CFTimeInterval
    switch tier {
    case .gold: phaseOffset = 0.0
    case .silver: phaseOffset = 1.4
    case .bronze: phaseOffset = 2.8
    case .top8: phaseOffset = 4.1
    case .other: phaseOffset = 0.0
    }
    sweep.beginTime = CACurrentMediaTime() - phaseOffset
    sheenLayer.add(sweep, forKey: "metallicSheen")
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
