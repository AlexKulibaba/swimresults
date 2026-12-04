import UIKit

enum DS {
  enum Radius {
    static let card: CGFloat = 14
    static let chip: CGFloat = 999
    static let cube: CGFloat = 6
    static let badge: CGFloat = 4
  }

  static func hairline(for traits: UITraitCollection) -> CGFloat {
    1 / max(traits.displayScale, 1)
  }

  static func label(_ text: String, style: UIFont.TextStyle, weight: UIFont.Weight = .regular,
                    color: UIColor = Color.inkPrimary, mono: Bool = false, lines: Int = 0,
                    size: CGFloat? = nil) -> UILabel {
    let label = UILabel()
    let baseSize = size ?? UIFont.preferredFont(forTextStyle: style,
      compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize
    let base = mono ? UIFont.monospacedDigitSystemFont(ofSize: baseSize, weight: weight)
      : UIFont.systemFont(ofSize: baseSize, weight: weight)
    label.font = UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    label.adjustsFontForContentSizeCategory = true
    label.text = text
    label.textColor = color
    label.numberOfLines = lines
    return label
  }

  static func stack(_ views: [UIView], horizontal: Bool = false, spacing: CGFloat = 6) -> UIStackView {
    stack(views, axis: horizontal ? .horizontal : .vertical, spacing: spacing)
  }

  static func label(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular,
                    style: UIFont.TextStyle = .body, color: UIColor = Color.inkPrimary, mono: Bool = false) -> UILabel {
    label(text, style: style, weight: weight, color: color, mono: mono, size: size)
  }

  static func stack(_ views: [UIView], axis: NSLayoutConstraint.Axis = .vertical,
                    spacing: CGFloat = 0, alignment: UIStackView.Alignment = .fill,
                    padding: NSDirectionalEdgeInsets = .zero) -> UIStackView {
    let stack = UIStackView(arrangedSubviews: views)
    stack.axis = axis
    stack.spacing = spacing
    stack.alignment = alignment
    if padding != .zero {
      stack.isLayoutMarginsRelativeArrangement = true
      stack.directionalLayoutMargins = padding
    }
    return stack
  }
}
