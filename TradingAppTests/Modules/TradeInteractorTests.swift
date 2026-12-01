import XCTest
import RxBlocking
import RxSwift
@testable import TradingApp

final class TradeInteractorTests: XCTestCase {

    func testSubmitOrderForwardsTradeRequestToRepository() throws {
        let simulator = FakeMarketSimulator()
        let repository = FakePortfolioRepository()
        let interactor = TradeInteractor(
            symbol: "AAPL",
            marketSimulator: simulator,
            repository: repository
        )

        let order = try interactor.submitOrder(
            side: .buy,
            shares: Decimal(5),
            price: Decimal(180)
        ).toBlocking().single()

        XCTAssertEqual(order.symbol, "AAPL")
        XCTAssertEqual(order.side, .buy)
        XCTAssertEqual(order.shares, Decimal(5))
        XCTAssertEqual(repository.executedRequests.count, 1)
    }
}
