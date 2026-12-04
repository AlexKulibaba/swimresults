import UIKit

extension DS {
  /// Semantic roles for custom UIKit content. Native controls keep their system chrome.
  enum Color {
    struct Signal {
      let ink: UIColor
      let softFill: UIColor
      let border: UIColor
    }

    static let canvas = adaptive(0xF2F2F7, 0x050608)
    static let surface = adaptive(0xFFFFFF, 0x12151C)
    static let surfaceSubtle = adaptive(0xF7F8FA, 0x171B24)
    static let surfacePressed = adaptive(0xECEEF3, 0x1E2430)

    static let inkPrimary = adaptive(0x0B0D12, 0xF3F5F8, high: (0x000000, 0xFFFFFF))
    static let inkSecondary = adaptive(0x3C4252, 0xC5CCD8, high: (0x202431, 0xE2E7EF))
    static let inkMuted = adaptive(0x626C7C, 0x8A96AA, high: (0x444D5C, 0xBEC8D7))
    static let inkOnPrimary = adaptive(0xFFFFFF, 0x0B0D12)

    static let borderSubtle = translucent(0x0F172A, 0xFFFFFF, lightAlpha: 0.09, darkAlpha: 0.085, highAlpha: 0.35)
    static let borderStrong = translucent(0x0F172A, 0xFFFFFF, lightAlpha: 0.17, darkAlpha: 0.16, highAlpha: 0.60)

    static let accent = Signal(
      ink: adaptive(0x0052CC, 0x6EABFF, high: (0x003C9C, 0xABD0FF)),
      softFill: translucent(0x0066FF, 0x3B8BFF, lightAlpha: 0.10, darkAlpha: 0.16, highAlpha: 0.18),
      border: translucent(0x0052CC, 0x6EABFF, lightAlpha: 0.45, darkAlpha: 0.48, highAlpha: 0.85))
    static let live = Signal(
      ink: adaptive(0x92400E, 0xFBBF24, high: (0x71300B, 0xFFDC76)),
      softFill: translucent(0xF59E0B, 0xF59E0B, lightAlpha: 0.14, darkAlpha: 0.16, highAlpha: 0.20),
      border: translucent(0xB45309, 0xFBBF24, lightAlpha: 0.45, darkAlpha: 0.48, highAlpha: 0.85))
    static let positive = Signal(
      ink: adaptive(0x166534, 0x34D399, high: (0x104A27, 0x90F0C9)),
      softFill: translucent(0x16A34A, 0x34D399, lightAlpha: 0.12, darkAlpha: 0.14, highAlpha: 0.18),
      border: translucent(0x166534, 0x34D399, lightAlpha: 0.42, darkAlpha: 0.45, highAlpha: 0.85))
    static let danger = Signal(
      ink: adaptive(0xB91C1C, 0xF87171, high: (0x881515, 0xFFAAAA)),
      softFill: translucent(0xDC2626, 0xF87171, lightAlpha: 0.11, darkAlpha: 0.14, highAlpha: 0.18),
      border: translucent(0xB91C1C, 0xF87171, lightAlpha: 0.42, darkAlpha: 0.45, highAlpha: 0.85))
    static let liveSolid = adaptive(0xF59E0B, 0xF59E0B, high: (0xFFBE39, 0xFFBE39))
    static let inkOnLiveSolid = rgb(0x302100)

    // Identity treatment from Meine Starts; independent of result and follow states.
    static let avatarFill = UIColor(red: 0.56, green: 0.94, blue: 0.65, alpha: 1)
    static let avatarInk = UIColor(red: 0.04, green: 0.15, blue: 0.08, alpha: 1)

    private static func adaptive(_ light: UInt32, _ dark: UInt32, high: (UInt32, UInt32)? = nil) -> UIColor {
      UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        if traits.accessibilityContrast == .high, let high { return rgb(isDark ? high.1 : high.0) }
        return rgb(isDark ? dark : light)
      }
    }

    private static func translucent(_ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat,
                                    darkAlpha: CGFloat, highAlpha: CGFloat) -> UIColor {
      UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        return rgb(isDark ? dark : light, alpha: traits.accessibilityContrast == .high
          ? highAlpha : (isDark ? darkAlpha : lightAlpha))
      }
    }

    private static func rgb(_ hex: UInt32, alpha: CGFloat = 1) -> UIColor {
      UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
              blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
  }
}
