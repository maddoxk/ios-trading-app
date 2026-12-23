import UIKit

/// Design tokens mapped to native UIKit semantic colors,
/// Dynamic Type-scaled typography, 4pt spacing grid, and component radii.
enum Theme {

    // MARK: - Semantic Colors

    enum Color {
        // Surfaces
        static let surfaceGround = dynamic(dark: 0x000000, light: 0xFFFFFF)
        static let surfacePanel = dynamic(dark: 0x0D0D0D, light: 0xF5F5F5)
        static let surfaceRaised = dynamic(dark: 0x1A1A1A, light: 0xEDEDED)
        static let surfacePressed = dynamic(dark: 0x262626, light: 0xE0E0E0)
        static let surfaceField = dynamic(dark: 0x1A1A1A, light: 0xF5F5F5)
        static let surfaceChrome = dynamic(dark: 0x000000, light: 0xFFFFFF)
        static let surfaceDisabled = dynamic(dark: 0x1A1A1A, light: 0xEDEDED)
        static let surfaceTooltip = dynamic(dark: 0xFFFFFF, light: 0x000000)

        // Text
        static let textPrimary = dynamic(dark: 0xFFFFFF, light: 0x000000)
        static let textSecondary = dynamic(dark: 0x8C8C8C, light: 0x6B6B6B)
        static let textDisabled = hex(0x6B6B6B)
        static let textOnChrome = dynamic(dark: 0xFFFFFF, light: 0x000000)
        static let textOnAction = hex(0x000000)
        static let textOnTooltip = dynamic(dark: 0x000000, light: 0xFFFFFF)
        /// Link-style text (`AppButton.minimal`). The light value is a deep gold that keeps at least 4.5:1
        /// on every light surface it sits on, including `surfacePressed` while held. See `ThemeContrastTests`.
        static let textLink = dynamic(dark: 0xFFD60A, light: 0x786000)

        // Borders (kept very subtle; the design relies on spacing, not outlines)
        static let borderDefault = dynamic(dark: 0x1F1F1F, light: 0xEBEBEB)
        static let borderSubtle = dynamic(dark: 0x161616, light: 0xF2F2F2)
        static let borderControl = dynamic(dark: 0x3A3A3A, light: 0xCFCFCF)
        static let borderDisabled = dynamic(dark: 0x1F1F1F, light: 0xEBEBEB)

        // Actions
        static let actionPrimary = hex(0xFFD60A)
        static let actionPrimaryHover = hex(0xE6C009)
        static let actionPrimaryActive = hex(0xCCAB08)
        static let actionDanger = hex(0xFF5000)
        static let actionDangerHover = hex(0xE64800)

        // Accent & Focus
        /// Active field and selected option border. The light value matches `accent`: at least 3:1 against
        /// every surface it sits on and against the `borderControl` / `borderSubtle` it replaces.
        static let focusRing = dynamic(dark: 0xFFD60A, light: 0x786000)
        /// Accent foreground: tag text, info glyphs, the selected tab, nav bar tint, chart crosshair.
        /// Never a fill (yellow fills use `actionPrimary` / `selectionBg`), so the light value is the same
        /// deep gold as `textLink`, keeping at least 4.5:1 on every light surface. See `ThemeContrastTests`.
        /// The `AccentColor` asset (system tint for alerts and the search bar) uses the same light value.
        static let accent = dynamic(dark: 0xFFD60A, light: 0x786000)
        static let selectionBg = dynamicRGBA(
            dark: (255, 214, 10, 0.16),
            light: (255, 214, 10, 0.25)
        )
        static let chromeHover = dynamicRGBA(
            dark: (255, 255, 255, 0.08),
            light: (0, 0, 0, 0.06)
        )

        // Status
        static let statusSuccess = hex(0xFFD60A)
        static let statusSuccessText = dynamic(dark: 0xFFD60A, light: 0x8A6D00)
        static let statusSuccessBg = selectionBg

        static let statusWarning = hex(0xFF9F0A)
        static let statusWarningText = dynamic(dark: 0xFF9F0A, light: 0x9A5F00)
        static let statusWarningBg = dynamicRGBA(
            dark: (255, 159, 10, 0.16),
            light: (255, 159, 10, 0.20)
        )

        static let statusDanger = hex(0xFF5000)
        static let statusDangerText = dynamic(dark: 0xFF5000, light: 0xD94400)
        static let statusDangerBg = dynamicRGBA(
            dark: (255, 80, 0, 0.16),
            light: (255, 80, 0, 0.12)
        )

        // Market direction: yellow up, orange-red down
        static let marketUp = hex(0xFFD60A)
        static let marketUpText = dynamic(dark: 0xFFD60A, light: 0x8A6D00)
        static let marketUpBg = selectionBg
        static let marketDown = statusDanger
        static let marketDownText = statusDangerText
        static let marketDownBg = statusDangerBg

        // Categorical series. Light variants are darkened so every swatch keeps at least 4:1
        // against `surfacePanel` in both appearances (dark on #0D0D0D, light on #F5F5F5).
        // viz5 is the neutral grey (used for Cash).
        static let viz1 = dynamic(dark: 0xFFD60A, light: 0x8A6D00)
        static let viz2 = dynamic(dark: 0xFF5000, light: 0xD94400)
        static let viz3 = dynamic(dark: 0x4A9AF0, light: 0x1F6FCC)
        static let viz4 = dynamic(dark: 0xB4A2F2, light: 0x7A5FD6)
        static let viz5 = dynamic(dark: 0x8C8C8C, light: 0x6B6B6B)
        static let viz6 = dynamic(dark: 0xFF9F0A, light: 0xB35900)
        static let viz7 = dynamic(dark: 0x2EC4B6, light: 0x00806F)
        static let viz8 = dynamic(dark: 0xFF6FB5, light: 0xC22E7A)
        static let viz9 = dynamic(dark: 0x7BD88F, light: 0x2E7D3E)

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

        /// Larger reading text for short, important paragraphs (like the welcome pages).
        static var lead: UIFont {
            scaled(.systemFont(ofSize: 17, weight: .regular), textStyle: .body)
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
            dataStrong(compatibleWith: nil)
        }

        /// `dataStrong` at the text size in `traits`, for content rebuilt when the text size changes.
        static func dataStrong(compatibleWith traits: UITraitCollection?) -> UIFont {
            scaled(.monospacedDigitSystemFont(ofSize: 14, weight: .medium), textStyle: .callout, compatibleWith: traits)
        }

        static var priceHero: UIFont {
            scaled(.monospacedDigitSystemFont(ofSize: 32, weight: .semibold), textStyle: .largeTitle)
        }

        static var keypadDigit: UIFont {
            scaled(.monospacedDigitSystemFont(ofSize: 22, weight: .medium), textStyle: .title2)
        }

        private static func scaled(
            _ font: UIFont,
            textStyle: UIFont.TextStyle,
            compatibleWith traits: UITraitCollection? = nil
        ) -> UIFont {
            UIFontMetrics(forTextStyle: textStyle).scaledFont(for: font, compatibleWith: traits)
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
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
    }

    enum Border {
        static let hairline: CGFloat = 1
        static let focus: CGFloat = 2
    }

    enum Motion {
        static let stateChange: TimeInterval = 0.08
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
        navAppearance.shadowColor = .clear

        let navBar = UINavigationBar.appearance()
        navBar.standardAppearance = navAppearance
        navBar.scrollEdgeAppearance = navAppearance
        navBar.compactAppearance = navAppearance
        navBar.tintColor = Color.accent

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = Color.surfaceGround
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
