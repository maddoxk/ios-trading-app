import XCTest
import RxBlocking
import RxSwift
@testable import TradingApp

final class PracticeAccountInteractorTests: XCTestCase {

    func testForwardsAccountAndResetToTheRepository() throws {
        let repository = FakePortfolioRepository(
            positions: [PositionRecord(symbol: "AAPL", shares: Decimal(1), avgCost: Decimal(100))],
            cash: Decimal(9_900)
        )
        let interactor = PracticeAccountInteractor(repository: repository)
        XCTAssertEqual(try interactor.account.toBlocking().first()?.cash, Decimal(9_900))

        let summary = try interactor.resetAccount(startingCash: Decimal(500)).toBlocking().single()
        XCTAssertEqual(repository.resetRequests, [Decimal(500)])
        XCTAssertEqual(summary.startingCash, Decimal(500))
        XCTAssertEqual(try interactor.account.toBlocking().first()?.cash, Decimal(500))
        XCTAssertEqual(try repository.positions.toBlocking().first(), [])
    }

    func testSurfacesRepositoryFailures() {
        let repository = FakePortfolioRepository()
        repository.nextResetResult = .error(TradeError.invalidStartingBalance)
        let interactor = PracticeAccountInteractor(repository: repository)
        XCTAssertThrowsError(try interactor.resetAccount(startingCash: .zero).toBlocking().single()) { error in
            XCTAssertEqual(error as? TradeError, .invalidStartingBalance)
        }
    }
}
