import UIKit

/// Meridian Design System v2 tokens mapped to native UIKit semantic colors,
/// Dynamic Type-scaled typography, 4pt spacing grid, and component radii.
enum Theme {

    // MARK: - Semantic Colors

    enum Color {
        // Surfaces
        static let surfaceGround = dynamic(dark: 0x0E1116, light: 0xF4F6F8)
        static let surfacePanel = dynamic(dark: 0x151A21, light: 0xFFFFFF)
        static let surfaceRaised = dynamic(dark: 0x1C232C, light: 0xEEF1F4)
        static let surfacePressed = dynamic(dark: 0x26303B, light: 0xE1E6EB)
        static let surfaceField = dynamic(dark: 0x0B0E12, light: 0xFFFFFF)
        static let surfaceChrome = hex(0x660033) // Wine #660033 in both themes
        static let surfaceDisabled = dynamic(dark: 0x1C232C, light: 0xEEF1F4)
        static let surfaceTooltip = dynamic(dark: 0xF4F6F8, light: 0x11161C)

        // Text
        static let textPrimary = dynamic(dark: 0xF4F6F8, light: 0x11161C)
        static let textSecondary = dynamic(dark: 0x9AA6B2, light: 0x56636F)
        static let textDisabled = hex(0x6B7885)
        static let textOnChrome = hex(0xFBEEF4)
        static let textOnAction = hex(0xFFFFFF)
        static let textOnTooltip = dynamic(dark: 0x11161C, light: 0xF4F6F8)
        static let textLink = dynamic(dark: 0x9BD36A, light: 0x00520A)

        // Borders
        static let borderDefault = dynamic(dark: 0x2E3844, light: 0xD3DAE1)
        static let borderSubtle = dynamic(dark: 0x222A34, light: 0xE5E9ED)
        static let borderControl = hex(0x6B7885)
        static let borderDisabled = dynamic(dark: 0x222A34, light: 0xE1E6EB)

        // Actions
        static let actionPrimary = dynamic(dark: 0x3A7A0D, light: 0x00520A)
        static let actionPrimaryHover = dynamic(dark: 0x2F650A, light: 0x0A6B14)
        static let actionPrimaryActive = dynamic(dark: 0x24500A, light: 0x003D07)
        static let actionDanger = dynamic(dark: 0xC93A33, light: 0xC0322B)
        static let actionDangerHover = dynamic(dark: 0xC0322B, light: 0xA8261F)

        // Accent & Focus
        static let focusRing = dynamic(dark: 0xE673AC, light: 0x660033)
        static let accent = dynamic(dark: 0xE673AC, light: 0x660033)
        static let selectionBg = dynamicRGBA(
            dark: (70, 145, 16, 0.24),
            light: (0, 82, 10, 0.10)
        )
        static let chromeHover = UIColor(red: 251 / 255, green: 238 / 255, blue: 244 / 255, alpha: 0.12)

        // Status
        static let statusSuccess = dynamic(dark: 0x2AA58A, light: 0x0F7A66)
        static let statusSuccessText = dynamic(dark: 0x5FD6BD, light: 0x0B6B59)
        static let statusSuccessBg = dynamicRGBA(
            dark: (42, 165, 138, 0.20),
            light: (15, 122, 102, 0.12)
        )

        static let statusWarning = dynamic(dark: 0xD98E1F, light: 0xB06B00)
        static let statusWarningText = dynamic(dark: 0xF0B155, light: 0x8A5400)
        static let statusWarningBg = dynamicRGBA(
            dark: (217, 142, 31, 0.20),
            light: (176, 107, 0, 0.12)
        )

        static let statusDanger = dynamic(dark: 0xC93A33, light: 0xC0322B)
        static let statusDangerText = dynamic(dark: 0xFF8A80, light: 0xA8261F)
        static let statusDangerBg = dynamicRGBA(
            dark: (201, 58, 51, 0.22),
            light: (192, 50, 43, 0.12)
        )

        // Market direction (one green + one red semantic family across charts, pills, and flashes)
        static let marketUp = dynamic(dark: 0x5FAE2A, light: 0x3A7A0D)
        static let marketUpText = dynamic(dark: 0x9BD36A, light: 0x00520A)
        static let marketUpBg = selectionBg
        static let marketUpFlash = dynamicRGBA(
            dark: (95, 174, 42, 0.30),
            light: (58, 122, 13, 0.30)
        )

        static let marketDown = statusDanger
        static let marketDownText = statusDangerText
        static let marketDownBg = statusDangerBg
        static let marketDownFlash = dynamicRGBA(
            dark: (201, 58, 51, 0.30),
            light: (192, 50, 43, 0.30)
        )

        // Categorical series
        static let viz1 = dynamic(dark: 0x5FAE2A, light: 0x3A7A0D)
        static let viz2 = dynamic(dark: 0xE673AC, light: 0xC2447F)
        static let viz3 = dynamic(dark: 0xD98E1F, light: 0xB06B00)
        static let viz4 = dynamic(dark: 0x4A9AF0, light: 0x1F6FD1)
        static let viz5 = dynamic(dark: 0xC25A8C, light: 0x660033)
        static let viz6 = dynamic(dark: 0xB4A2F2, light: 0x6A55C7)

        // MARK: - Helpers

        private static func dynamic(dark: UInt32, light: UInt32) -> UIColor {
            UIColor { traits in
                traits.userInterfaceStyle == .dark ? hex(dark) : hex(light)
            }
        }

        private static func dynamicRGBA(
            dark: (CGFloat, CGFloat, CGFloat, CGFloat),
            light: (CGFloat, CGFloat, CGFloat, CGFloat)
        ) -> UIColor {
            UIColor { traits in
                let c = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(red: c.0 / 255.0, green: c.1 / 255.0, blue: c.2 / 255.0, alpha: c.3)
            }
        }

        private static func hex(_ value: UInt32, alpha: CGFloat = 1.0) -> UIColor {
            let r = CGFloat((value >> 16) & 0xFF) / 255.0
            let g = CGFloat((value >> 8) & 0xFF) / 255.0
            let b = CGFloat(value & 0xFF) / 255.0
            return UIColor(red: r, green: g, blue: b, alpha: alpha)
        }
    }

    // MARK: - Typography (Dynamic Type via UIFontMetrics)

    enum Font {
        static var display: UIFont {
            scaled(.systemFont(ofSize: 28, weight: .semibold), textStyle: .title1)
        }

        static var heading: UIFont {
            scaled(.systemFont(ofSize: 18, weight: .semibold), textStyle: .title3)
        }

        static var title: UIFont {
            scaled(.systemFont(ofSize: 15, weight: .semibold), textStyle: .headline)
        }

        static var body: UIFont {
            scaled(.systemFont(ofSize: 14, weight: .regular), textStyle: .body)
        }

        static var small: UIFont {
            scaled(.systemFont(ofSize: 12, weight: .regular), textStyle: .footnote)
        }

        static var label: UIFont {
            scaled(.systemFont(ofSize: 11, weight: .semibold), textStyle: .caption2)
        }

        static var data: UIFont {
            scaled(.monospacedDigitSystemFont(ofSize: 13, weight: .regular), textStyle: .callout)
        }

        static var dataStrong: UIFont {
            scaled(.monospacedDigitSystemFont(ofSize: 14, weight: .medium), textStyle: .callout)
        }

        static var priceHero: UIFont {
            scaled(.monospacedDigitSystemFont(ofSize: 32, weight: .semibold), textStyle: .largeTitle)
        }

        static var keypadDigit: UIFont {
            scaled(.monospacedDigitSystemFont(ofSize: 22, weight: .medium), textStyle: .title2)
        }

        private static func scaled(_ font: UIFont, textStyle: UIFont.TextStyle) -> UIFont {
            UIFontMetrics(forTextStyle: textStyle).scaledFont(for: font)
        }
    }

    // MARK: - 4px Grid Spacing & Radii

    enum Space {
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s6: CGFloat = 24
        static let s8: CGFloat = 32
    }

    enum Radius {
        static let sm: CGFloat = 2
        static let md: CGFloat = 4
        static let lg: CGFloat = 6
    }

    enum Border {
        static let hairline: CGFloat = 1
        static let focus: CGFloat = 2
    }

    enum Motion {
        static let stateChange: TimeInterval = 0.08
        static let priceFlash: TimeInterval = 0.60
    }

    // MARK: - Global Chrome Appearance

    static func configureAppearance() {
        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = Color.surfaceChrome
        navAppearance.titleTextAttributes = [
            .foregroundColor: Color.textOnChrome,
            .font: Font.heading
        ]
        navAppearance.largeTitleTextAttributes = [
            .foregroundColor: Color.textOnChrome,
            .font: Font.display
        ]
        navAppearance.shadowColor = Color.borderDefault

        let navBar = UINavigationBar.appearance()
        navBar.standardAppearance = navAppearance
        navBar.scrollEdgeAppearance = navAppearance
        navBar.compactAppearance = navAppearance
        navBar.tintColor = Color.textOnChrome

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = Color.surfacePanel
        tabAppearance.shadowColor = Color.borderDefault

        let itemAppearance = tabAppearance.stackedLayoutAppearance
        itemAppearance.normal.iconColor = Color.textSecondary
        itemAppearance.normal.titleTextAttributes = [.foregroundColor: Color.textSecondary]
        itemAppearance.selected.iconColor = Color.accent
        itemAppearance.selected.titleTextAttributes = [.foregroundColor: Color.accent]

        let tabBar = UITabBar.appearance()
        tabBar.standardAppearance = tabAppearance
        tabBar.scrollEdgeAppearance = tabAppearance
        tabBar.tintColor = Color.accent
    }
}
