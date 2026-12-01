import XCTest
import RxBlocking
import RxSwift
@testable import TradingApp

final class PortfolioInteractorTests: XCTestCase {

    func testPortfolioSnapshotCombinesAccountPositionsOrdersAndQuotes() throws {
        let simulator = FakeMarketSimulator()
        let order = OrderRecord(
            id: UUID(),
            symbol: "AAPL",
            side: .buy,
            shares: Decimal(2),
            price: Decimal(170),
            filledAt: Date()
        )
        let repository = FakePortfolioRepository(
            positions: [PositionRecord(symbol: "AAPL", shares: Decimal(2), avgCost: Decimal(170))],
            orders: [order],
            cash: Decimal(9_660)
        )
        let interactor = PortfolioInteractor(marketSimulator: simulator, repository: repository)

        let snapshot = try interactor.portfolioSnapshot.toBlocking().first()
        XCTAssertEqual(snapshot?.account.cash, Decimal(9_660))
        XCTAssertEqual(snapshot?.positions.count, 1)
        XCTAssertEqual(snapshot?.orders.count, 1)
        XCTAssertEqual(snapshot?.quotesBySymbol["AAPL"]?.price, Decimal(180))
    }
}
