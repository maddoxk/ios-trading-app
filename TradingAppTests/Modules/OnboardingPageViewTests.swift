import XCTest
import UIKit
import RxCocoa
import RxRelay
import RxSwift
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

/// Feeds the welcome screen states by hand and records every page confirmation it sends back.
private final class SpyOnboardingPresenter: OnboardingPresenterProtocol {
    let stateRelay = BehaviorRelay(value: OnboardingPresenter.makeState(startingCash: Decimal(10_000), currentPage: 0))
    var viewState: Driver<OnboardingViewState> { stateRelay.asDriver() }
    private(set) var shownPages: [Int] = []

    func didTapPrimary() {}
    func didTapSkip() {}
    func didShowPage(_ index: Int) { shownPages.append(index) }

    func show(page: Int) {
        stateRelay.accept(OnboardingPresenter.makeState(startingCash: Decimal(10_000), currentPage: page))
    }
}

final class OnboardingViewControllerReduceMotionTests: XCTestCase {

    func testStaleCrossfadeCompletionDoesNotPullTheUserBackAPage() {
        let presenter = SpyOnboardingPresenter()
        let controller = OnboardingViewController(presenter: presenter, isReduceMotionEnabled: { true })
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller
        window.isHidden = false
        addTeardownBlock { window.isHidden = true }
        controller.view.layoutIfNeeded()

        // Next to page 2 starts a crossfade; the page moves on to 3 before that crossfade completes.
        presenter.show(page: 1)
        presenter.show(page: 2)

        let settled = expectation(description: "both crossfades complete")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { settled.fulfill() }
        wait(for: [settled], timeout: 3)

        XCTAssertEqual(presenter.shownPages, [2], "Only the page still on screen (index 2) is confirmed, never the stale index 1")
    }
}
