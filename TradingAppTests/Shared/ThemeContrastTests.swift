import XCTest
import UIKit
@testable import TradingApp

/// Checks link text, accent foregrounds and the focus ring against the surfaces they sit on,
/// using the WCAG 2.x relative-luminance formula. Text bars are 4.5:1 (15 pt semibold is "normal" text);
/// the focus ring is non-text UI, so its bar is 3:1 against surfaces and neighbouring borders.
final class ThemeContrastTests: XCTestCase {

    private let light = UITraitCollection(userInterfaceStyle: .light)
    private let dark = UITraitCollection(userInterfaceStyle: .dark)

    /// Onboarding Skip and Practice Account Cancel sit on the ground; Portfolio and Stock Detail
    /// "Remove" sit inside `AppPanelView`; raised and pressed (the held state) are checked for headroom.
    private var linkSurfaces: [(name: String, color: UIColor)] {
        [
            ("surfaceGround", Theme.Color.surfaceGround),
            ("surfacePanel", Theme.Color.surfacePanel),
            ("surfaceRaised", Theme.Color.surfaceRaised),
            ("surfacePressed", Theme.Color.surfacePressed)
        ]
    }

    func testLightModeLinkTextMeetsWCAGAAOnEverySurfaceItSitsOn() {
        let link = Theme.Color.textLink.resolvedColor(with: light)
        for surface in linkSurfaces {
            let ratio = Self.contrastRatio(link, surface.color.resolvedColor(with: light))
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "textLink on \(surface.name) is \(String(format: "%.2f", ratio)):1")
        }
    }

    func testLightModeLinkRatiosArePinned() {
        let link = Theme.Color.textLink.resolvedColor(with: light)
        assertPinnedRatios(of: link, on: linkSurfaces.map { ($0.name, $0.color.resolvedColor(with: light)) }, [
            "surfaceGround": 6.05,
            "surfacePanel": 5.55,
            "surfaceRaised": 5.17,
            "surfacePressed": 4.58
        ])
    }

    /// Pins are keyed by surface name, so reordering surfaces can't shift a ratio onto the wrong
    /// one, and a surface added or removed without updating its pin fails.
    private func assertPinnedRatios(
        of foreground: UIColor,
        on surfaces: [(name: String, color: UIColor)],
        _ expected: [String: Double],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let names = surfaces.map(\.name)
        XCTAssertEqual(Set(names).count, names.count, "Surface names must be unique", file: file, line: line)
        XCTAssertEqual(Set(names), Set(expected.keys), "Every surface needs a pin and every pin a surface", file: file, line: line)
        for surface in surfaces {
            guard let want = expected[surface.name] else { continue }
            XCTAssertEqual(Self.contrastRatio(foreground, surface.color), want, accuracy: 0.01, surface.name, file: file, line: line)
        }
    }

    func testDarkModeLinkIsUnchangedBrandYellowAndPasses() {
        let link = Theme.Color.textLink.resolvedColor(with: dark)
        XCTAssertEqual(Self.hex(link), 0xFFD60A)
        XCTAssertEqual(Self.hex(Theme.Color.textLink.resolvedColor(with: light)), 0x786000)
        for surface in linkSurfaces {
            let ratio = Self.contrastRatio(link, surface.color.resolvedColor(with: dark))
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "dark textLink on \(surface.name)")
        }
    }

    func testContrastHelperMatchesKnownWCAGValues() {
        XCTAssertEqual(Self.contrastRatio(.black, .white), 21, accuracy: 0.001)
        XCTAssertEqual(Self.contrastRatio(.white, .white), 1, accuracy: 0.001)
        // The old light link, from the issue's measurements.
        let old = UIColor(red: 0xB3 / 255, green: 0x8F / 255, blue: 0, alpha: 1)
        XCTAssertEqual(Self.contrastRatio(old, .white), 3.07, accuracy: 0.01)
    }

    // MARK: - Accent and focus ring (#33)

    /// `selectionBg` is translucent, so it's measured composited over the ground it sits on
    /// (Practice Account option buttons).
    private var selectionOnGround: UIColor {
        Self.composite(Theme.Color.selectionBg.resolvedColor(with: light), over: Theme.Color.surfaceGround.resolvedColor(with: light))
    }

    /// Accent foregrounds: tab bar and nav bar on the ground, info glyphs on the ground and panels,
    /// the chart crosshair on a panel, `AppTagView.accent` on raised (pressed for headroom), and the
    /// Practice Account checkmark on a selected option.
    private var accentSurfaces: [(name: String, color: UIColor)] {
        linkSurfaces.map { ($0.name, $0.color.resolvedColor(with: light)) } + [("selectionBg on ground", selectionOnGround)]
    }

    /// The Trade field ring sits on raised inside and ground outside, and replaces `borderSubtle`.
    /// The selected Practice Account option sits on `selectionBg` beside options outlined in `borderControl`.
    private var focusRingNeighbours: [(name: String, color: UIColor)] {
        [
            ("surfaceGround", Theme.Color.surfaceGround.resolvedColor(with: light)),
            ("surfaceRaised", Theme.Color.surfaceRaised.resolvedColor(with: light)),
            ("selectionBg on ground", selectionOnGround),
            ("borderControl", Theme.Color.borderControl.resolvedColor(with: light)),
            ("borderSubtle", Theme.Color.borderSubtle.resolvedColor(with: light))
        ]
    }

    func testLightModeAccentTextMeetsWCAGAAOnEverySurfaceItSitsOn() {
        let accent = Theme.Color.accent.resolvedColor(with: light)
        for surface in accentSurfaces {
            let ratio = Self.contrastRatio(accent, surface.color)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "accent on \(surface.name) is \(String(format: "%.2f", ratio)):1")
        }
    }

    func testLightModeAccentRatiosArePinned() {
        let accent = Theme.Color.accent.resolvedColor(with: light)
        assertPinnedRatios(of: accent, on: accentSurfaces, [
            "surfaceGround": 6.05,
            "surfacePanel": 5.55,
            "surfaceRaised": 5.17,
            "surfacePressed": 4.58,
            "selectionBg on ground": 5.49
        ])
    }

    func testLightModeFocusRingMeetsNonTextContrastAgainstSurfacesAndUnfocusedBorders() {
        let ring = Theme.Color.focusRing.resolvedColor(with: light)
        let expected = [6.05, 5.17, 5.49, 3.88, 5.40]
        XCTAssertEqual(expected.count, focusRingNeighbours.count)
        for (want, neighbour) in zip(expected, focusRingNeighbours) {
            let ratio = Self.contrastRatio(ring, neighbour.color)
            XCTAssertGreaterThanOrEqual(ratio, 3, "focusRing vs \(neighbour.name) is \(String(format: "%.2f", ratio)):1")
            XCTAssertEqual(ratio, want, accuracy: 0.01, neighbour.name)
        }
    }

    func testLightAccentFocusRingAndSystemTintShareTheLinkGold() throws {
        XCTAssertEqual(Self.hex(Theme.Color.accent.resolvedColor(with: light)), 0x786000)
        XCTAssertEqual(Self.hex(Theme.Color.focusRing.resolvedColor(with: light)), 0x786000)
        // The asset catalog's AccentColor tints system UI (alert buttons, search bar Cancel, cursors).
        let systemTint = try XCTUnwrap(UIColor(named: "AccentColor"))
        XCTAssertEqual(Self.hex(systemTint.resolvedColor(with: light)), 0x786000)
    }

    func testDarkModeAccentFocusRingAndSystemTintAreUnchangedBrandYellow() throws {
        XCTAssertEqual(Self.hex(Theme.Color.accent.resolvedColor(with: dark)), 0xFFD60A)
        XCTAssertEqual(Self.hex(Theme.Color.focusRing.resolvedColor(with: dark)), 0xFFD60A)
        let systemTint = try XCTUnwrap(UIColor(named: "AccentColor"))
        XCTAssertEqual(Self.hex(systemTint.resolvedColor(with: dark)), 0xFFD60A)
    }

    func testOldLightAccentFailedOnRaised() {
        // The tag's old colour, from the #33 measurements, so the pinned ratios above are trusted.
        let old = UIColor(red: 0xB3 / 255, green: 0x8F / 255, blue: 0, alpha: 1)
        XCTAssertEqual(Self.contrastRatio(old, Theme.Color.surfaceRaised.resolvedColor(with: light)), 2.62, accuracy: 0.01)
        XCTAssertEqual(Self.contrastRatio(old, Theme.Color.borderControl.resolvedColor(with: light)), 1.97, accuracy: 0.01)
    }

    // MARK: - WCAG helpers

    static func contrastRatio(_ a: UIColor, _ b: UIColor) -> Double {
        let la = relativeLuminance(a)
        let lb = relativeLuminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func relativeLuminance(_ color: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &alpha)
        func linear(_ c: CGFloat) -> Double {
            let c = Double(c)
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// Source-over blend of a translucent colour onto an opaque one.
    static func composite(_ top: UIColor, over bottom: UIColor) -> UIColor {
        var tr: CGFloat = 0, tg: CGFloat = 0, tb: CGFloat = 0, ta: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        top.getRed(&tr, green: &tg, blue: &tb, alpha: &ta)
        bottom.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        func blend(_ t: CGFloat, _ b: CGFloat) -> CGFloat { t * ta + b * (1 - ta) }
        return UIColor(red: blend(tr, br), green: blend(tg, bg), blue: blend(tb, bb), alpha: 1)
    }

    static func hex(_ color: UIColor) -> Int {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &alpha)
        return (Int((r * 255).rounded()) << 16) | (Int((g * 255).rounded()) << 8) | Int((b * 255).rounded())
    }
}
