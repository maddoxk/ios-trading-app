import XCTest
import UIKit
@testable import TradingApp

/// The decorative glyph sits on the leading edge: left in English, right in Arabic or Hebrew.
final class OnboardingPageViewTests: XCTestCase {

    private func layoutPage(direction: UITraitEnvironmentLayoutDirection) -> (OnboardingPageView, CGRect) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let pageView = OnboardingPageView(frame: window.bounds)
        window.traitOverrides.layoutDirection = direction
        window.addSubview(pageView)
        window.isHidden = false
        addTeardownBlock { window.isHidden = true }
        pageView.configure(with: OnboardingPresenter.makePages(startingCash: Decimal(10_000))[0])
        pageView.setNeedsLayout()
        pageView.layoutIfNeeded()
        let glyphFrame = pageView.glyphView.convert(pageView.glyphView.bounds, to: pageView)
        let titleFrame = pageView.titleLabel.convert(pageView.titleLabel.bounds, to: pageView)
        XCTAssertGreaterThan(glyphFrame.width, 0)
        XCTAssertLessThan(glyphFrame.width, titleFrame.width, "The glyph hugs its symbol instead of filling the row")
        return (pageView, glyphFrame)
    }

    func testGlyphSitsOnTheLeftInLeftToRight() {
        let (pageView, glyph) = layoutPage(direction: .leftToRight)
        let title = pageView.titleLabel.convert(pageView.titleLabel.bounds, to: pageView)
        XCTAssertEqual(glyph.minX, title.minX, accuracy: 0.5)
        XCTAssertLessThan(glyph.maxX, title.maxX)
    }

    func testGlyphSitsOnTheRightInRightToLeft() {
        let (pageView, glyph) = layoutPage(direction: .rightToLeft)
        let title = pageView.titleLabel.convert(pageView.titleLabel.bounds, to: pageView)
        XCTAssertEqual(glyph.maxX, title.maxX, accuracy: 0.5)
        XCTAssertGreaterThan(glyph.minX, title.minX)
    }
}
