import XCTest
import UIKit
@testable import TradingApp

/// Checks link text against every surface a link-style (`AppButton.minimal`) button sits on,
/// using the WCAG 2.x relative-luminance formula. 15 pt semibold is "normal" text, so the bar is 4.5:1.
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
        let ratios = linkSurfaces.map { Self.contrastRatio(link, $0.color.resolvedColor(with: light)) }
        let expected = [6.05, 5.55, 5.17, 4.58]
        for (ratio, (want, surface)) in zip(ratios, zip(expected, linkSurfaces)) {
            XCTAssertEqual(ratio, want, accuracy: 0.01, surface.name)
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

    static func hex(_ color: UIColor) -> Int {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &alpha)
        return (Int((r * 255).rounded()) << 16) | (Int((g * 255).rounded()) << 8) | Int((b * 255).rounded())
    }
}
