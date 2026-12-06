import UIKit

extension DS {
  enum ChipTier: Equatable { case primary, secondary }
  enum BadgeTone: Equatable { case amber, blue, green, muted, red, neutral }

  static func swimmerAvatar(firstName: String, lastName: String, accessibilityLabel: String? = nil,
                            action: (() -> Void)? = nil) -> UIView {
    let initials = [firstName, lastName].compactMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).first }
    return avatar(title: initials.isEmpty ? "?" : String(initials).uppercased(),
                  accessibilityLabel: accessibilityLabel, action: action)
  }

  static func groupAvatar() -> UIView {
    avatar(image: UIImage(systemName: "person.3.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)))
  }

  private static func avatar(title: String? = nil, image: UIImage? = nil,
                             accessibilityLabel: String? = nil, action: (() -> Void)? = nil) -> UIButton {
    var config = UIButton.Configuration.plain()
    config.title = title
    config.image = image
    config.contentInsets = .zero
    config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
      var outgoing = incoming
      outgoing.font = .systemFont(ofSize: 15, weight: .bold)
      return outgoing
    }
    let button = UIButton(configuration: config)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.tintColor = Color.avatarInk
    button.backgroundColor = Color.avatarFill
    button.layer.cornerRadius = 22
    NSLayoutConstraint.activate([
      button.widthAnchor.constraint(equalToConstant: 44),
      button.heightAnchor.constraint(equalToConstant: 44),
    ])
    button.titleLabel?.adjustsFontSizeToFitWidth = true
    button.titleLabel?.minimumScaleFactor = 0.6
    button.accessibilityLabel = accessibilityLabel
    button.isAccessibilityElement = action != nil
    button.isUserInteractionEnabled = action != nil
    if let action { button.addAction(UIAction { _ in action() }, for: .touchUpInside) }
    return button
  }

  static func chip(_ title: String, tier: ChipTier = .primary, selected: Bool,
                   icon: UIImage? = nil, trailingIcon: UIImage? = nil,
                   traits: UITraitCollection? = nil, identifier: String? = nil,
                   action: @escaping () -> Void) -> UIButton {
    let isSecondary = tier == .secondary
    var config = UIButton.Configuration.plain()
    config.buttonSize = .mini
    config.contentInsets = isSecondary
      ? NSDirectionalEdgeInsets(top: 4, leading: 9, bottom: 4, trailing: 9)
      : NSDirectionalEdgeInsets(top: 5, leading: 11, bottom: 5, trailing: 11)

    let font = UIFontMetrics(forTextStyle: isSecondary ? .caption2 : .footnote).scaledFont(
      for: UIFont.systemFont(ofSize: isSecondary ? 12 : 13, weight: selected ? .semibold : .medium))
    let fg: UIColor = selected
      ? (isSecondary ? Color.accent.ink : Color.inkOnPrimary)
      : (isSecondary ? Color.inkSecondary : Color.inkPrimary)

    var attributed = AttributedString(title)
    attributed.font = font
    attributed.foregroundColor = fg
    config.attributedTitle = attributed
    config.baseForegroundColor = fg

    if let trailingIcon {
      config.image = trailingIcon
      config.imagePlacement = .trailing
      config.imagePadding = 3
    } else if let icon {
      config.image = icon
      config.imagePlacement = .leading
      config.imagePadding = 4
    }

    let scale = max(traits?.displayScale ?? UIScreen.main.scale, 1)
    var background = UIBackgroundConfiguration.clear()
    background.cornerRadius = Radius.chip
    if selected {
      background.backgroundColor = isSecondary ? Color.accent.softFill : Color.inkPrimary
      background.strokeColor = isSecondary ? Color.accent.border : .clear
      background.strokeWidth = isSecondary ? 1 / scale : 0
    } else {
      background.backgroundColor = isSecondary ? .clear : Color.surface
      background.strokeColor = Color.borderStrong
      background.strokeWidth = 1 / scale
    }
    config.background = background

    let button = UIButton(configuration: config, primaryAction: UIAction { _ in action() })
    button.accessibilityIdentifier = identifier
    button.setContentHuggingPriority(.required, for: .horizontal)
    button.setContentCompressionResistancePriority(.required, for: .horizontal)
    if selected { button.accessibilityTraits.insert(.selected) }
    return button
  }

  static func filterResetChip(traits: UITraitCollection, identifier: String,
                              action: @escaping () -> Void) -> UIButton {
    let button = chip("×", tier: .secondary, selected: false, traits: traits, identifier: identifier, action: action)
    button.accessibilityLabel = "Filter zurücksetzen"
    return button
  }

  static func rail(_ views: [UIView], identifier: String? = nil, minHeight: CGFloat,
                   spacing: CGFloat = 6, insets: NSDirectionalEdgeInsets = .zero) -> UIScrollView {
    let scroll = UIScrollView()
    scroll.accessibilityIdentifier = identifier
    scroll.showsHorizontalScrollIndicator = false
    scroll.alwaysBounceHorizontal = true
    scroll.isDirectionalLockEnabled = true
    let row = stack(views, axis: .horizontal, spacing: spacing, alignment: .center)
    row.isLayoutMarginsRelativeArrangement = insets != .zero
    row.directionalLayoutMargins = insets
    scroll.addSubview(row)
    row.translatesAutoresizingMaskIntoConstraints = false
    let height = UIFontMetrics(forTextStyle: .footnote).scaledValue(for: minHeight)
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
      row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
      row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
      row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
      row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
      scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: height),
    ])
    return scroll
  }

  @MainActor static func styleCard(_ view: UIView, traits: UITraitCollection) {
    view.backgroundColor = Color.surface
    view.layer.cornerRadius = Radius.card
    view.layer.cornerCurve = .continuous
    applyBorder(to: view, tint: Color.borderSubtle, traits: traits)
  }

  @MainActor static func applyBorder(to view: UIView, tint: UIColor, traits: UITraitCollection) {
    func update(_ view: UIView, _ traits: UITraitCollection) {
      view.layer.borderWidth = hairline(for: traits)
      view.layer.borderColor = tint.resolvedColor(with: traits).cgColor
    }
    update(view, traits)
    view.registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitDisplayScale.self]) {
      (view: UIView, _) in update(view, view.traitCollection)
    }
  }

  static func card(borderColor: UIColor = Color.borderSubtle,
                   backgroundColor: UIColor = Color.surface,
                   cornerRadius: CGFloat = Radius.card) -> DSCardStackView {
    let view = DSCardStackView(borderTint: borderColor)
    view.axis = .vertical
    view.backgroundColor = backgroundColor
    view.layer.cornerRadius = cornerRadius
    view.layer.cornerCurve = .continuous
    view.clipsToBounds = true
    return view
  }

  static func badge(_ text: String, tone: BadgeTone = .neutral, mono: Bool = false,
                    pill: Bool = false) -> UILabel {
    let signal: Color.Signal?
    switch tone {
    case .amber: signal = Color.live
    case .blue: signal = Color.accent
    case .green: signal = Color.positive
    case .red: signal = Color.danger
    case .muted, .neutral: signal = nil
    }
    let label = PaddedBadgeLabel()
    label.text = text
    let base: UIFont = mono
      ? .monospacedDigitSystemFont(ofSize: 10.5, weight: .bold)
      : .systemFont(ofSize: 10.5, weight: .bold)
    label.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(for: base)
    label.adjustsFontForContentSizeCategory = true
    label.textColor = signal?.ink ?? (tone == .muted ? Color.inkMuted : Color.inkSecondary)
    label.backgroundColor = signal?.softFill ?? Color.surfaceSubtle
    label.layer.cornerRadius = pill ? Radius.chip : Radius.badge
    label.layer.cornerCurve = .continuous
    label.clipsToBounds = true
    label.insets = pill ? UIEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)
      : UIEdgeInsets(top: 2, left: 5, bottom: 2, right: 5)
    label.setContentHuggingPriority(.required, for: .horizontal)
    label.setContentCompressionResistancePriority(.required, for: .horizontal)
    return label
  }

  /// Positive/negative outcomes use the same pill on result and comparison screens.
  static func resultDeltaBadge(_ text: String, favorable: Bool?) -> UILabel {
    let tone: BadgeTone = favorable.map { $0 ? .green : .red } ?? .neutral
    return badge(text, tone: tone, mono: true, pill: true)
  }

  final class HeatCubeButton: UIButton {
    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
      bounds.insetBy(dx: -8, dy: -8).contains(point)
    }
  }

  @MainActor static func heatCube(number: String, state: String, followed: Bool = false,
                       traits: UITraitCollection? = nil,
                       action: @escaping () -> Void) -> HeatCubeButton {
    let button = HeatCubeButton(type: .system)
    let isRunning = state == "running"
    let isFinished = state == "finished"
    button.setTitle(number, for: .normal)
    let metrics = UIFontMetrics(forTextStyle: .caption2)
    button.titleLabel?.font = metrics.scaledFont(for: .monospacedDigitSystemFont(ofSize: 12, weight: .bold))
    button.titleLabel?.adjustsFontForContentSizeCategory = true
    button.layer.cornerRadius = Radius.cube
    button.layer.cornerCurve = .continuous
    if isRunning {
      button.backgroundColor = Color.liveSolid
      button.setTitleColor(Color.inkOnLiveSolid, for: .normal)
    } else if isFinished {
      button.backgroundColor = Color.surfaceSubtle
      button.setTitleColor(Color.inkMuted, for: .normal)
    } else {
      button.backgroundColor = followed ? Color.accent.softFill : .clear
      button.setTitleColor(followed ? Color.accent.ink : Color.inkSecondary, for: .normal)
    }
    if followed || (!isRunning && !isFinished) {
      applyBorder(to: button, tint: followed ? Color.accent.ink : Color.borderStrong,
                  traits: traits ?? button.traitCollection)
    }
    let size = max(26, metrics.scaledValue(for: 26))
    NSLayoutConstraint.activate([button.widthAnchor.constraint(equalToConstant: size), button.heightAnchor.constraint(equalToConstant: size)])
    button.addAction(UIAction { _ in action() }, for: .touchUpInside)
    return button
  }
}

final class DSCardStackView: UIStackView {
  var borderTint: UIColor {
    didSet { updateBorder() }
  }

  init(borderTint: UIColor) {
    self.borderTint = borderTint
    super.init(frame: .zero)
    registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitDisplayScale.self]) {
      (view: DSCardStackView, _) in
      view.updateBorder()
    }
    updateBorder()
  }

  required init(coder: NSCoder) {
    borderTint = DS.Color.borderSubtle
    super.init(coder: coder)
    registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitDisplayScale.self]) {
      (view: DSCardStackView, _) in
      view.updateBorder()
    }
    updateBorder()
  }

  private func updateBorder() {
    layer.borderColor = borderTint.resolvedColor(with: traitCollection).cgColor
    layer.borderWidth = DS.hairline(for: traitCollection)
  }
}

private final class PaddedBadgeLabel: UILabel {
  var insets = UIEdgeInsets.zero
  override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
  override var intrinsicContentSize: CGSize {
    let size = super.intrinsicContentSize
    return CGSize(width: size.width + insets.left + insets.right, height: size.height + insets.top + insets.bottom)
  }
}

final class PreviewContextMenuDelegate: NSObject, UIContextMenuInteractionDelegate {
  static var key: UInt8 = 0
  private let previewProvider: () -> UIViewController?
  private let openTitle: String
  private let open: () -> Void
  private let secondaryTitle: String?
  private let secondary: (() -> Void)?

  init(previewProvider: @escaping () -> UIViewController?, openTitle: String = "Öffnen",
       open: @escaping () -> Void, secondaryTitle: String? = nil,
       secondary: (() -> Void)? = nil) {
    self.previewProvider = previewProvider
    self.openTitle = openTitle
    self.open = open
    self.secondaryTitle = secondaryTitle
    self.secondary = secondary
  }

  func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                              configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
    UIContextMenuConfiguration(identifier: nil, previewProvider: { [weak self] in self?.previewProvider() }) { [weak self] _ in
      guard let self else { return nil }
      var actions = [UIAction(title: self.openTitle, image: UIImage(systemName: "arrow.up.forward.app")) { _ in self.open() }]
      if let title = self.secondaryTitle, let secondary = self.secondary {
        actions.append(UIAction(title: title, image: UIImage(systemName: "minus.circle")) { _ in secondary() })
      }
      return UIMenu(children: actions)
    }
  }

  func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                              willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration,
                              animator: UIContextMenuInteractionCommitAnimating) {
    animator.addCompletion { [weak self] in self?.open() }
  }
}
