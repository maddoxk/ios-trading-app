import XCTest
import RxBlocking
import RxSwift
@testable import TradingApp

final class OnboardingInteractorTests: XCTestCase {

    func testStartingCashFollowsTheAccountAndSkipsRepeats() throws {
        let repository = FakePortfolioRepository()
        let interactor = OnboardingInteractor(repository: repository, preferences: FakeOnboardingPreferences())

        var values: [Decimal] = []
        let subscription = interactor.startingCash.subscribe(onNext: { values.append($0) })
        defer { subscription.dispose() }

        // A trade changes cash but not starting cash, so nothing new is emitted.
        repository.accountRelay.accept(AccountSummary(cash: Decimal(9_000), startingCash: Decimal(10_000), createdAt: Date()))
        _ = try repository.resetAccount(startingCash: Decimal(500)).toBlocking().single()

        XCTAssertEqual(values, [Decimal(10_000), Decimal(500)])
    }

    func testMarkWelcomeCompletedWritesThePreference() {
        let preferences = FakeOnboardingPreferences()
        let interactor = OnboardingInteractor(repository: FakePortfolioRepository(), preferences: preferences)
        interactor.markWelcomeCompleted()
        XCTAssertEqual(preferences.markCount, 1)
        XCTAssertTrue(preferences.hasCompletedWelcome)
    }

    func testBuilderOnlyBuildsTheWelcomeWhenNotSeen() {
        let repository = FakePortfolioRepository()
        XCTAssertNotNil(OnboardingBuilder.buildIfNeeded(repository: repository, preferences: FakeOnboardingPreferences()))
        XCTAssertNil(OnboardingBuilder.buildIfNeeded(
            repository: repository,
            preferences: FakeOnboardingPreferences(hasCompletedWelcome: true)
        ))

        let welcome = OnboardingBuilder.build(repository: repository, preferences: FakeOnboardingPreferences())
        XCTAssertEqual(welcome.modalPresentationStyle, .fullScreen)
    }
}
