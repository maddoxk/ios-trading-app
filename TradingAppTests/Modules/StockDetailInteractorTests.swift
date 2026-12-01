import XCTest
import RxSwift
import RxBlocking
@testable import TradingApp

final class StockDetailInteractorTests: XCTestCase {

    func testQuoteAndCandlesResolveForSymbol() throws {
        let simulator = FakeMarketSimulator()
        let repository = FakePortfolioRepository()
        let interactor = StockDetailInteractor(
            symbol: "AAPL",
            marketSimulator: simulator,
            repository: repository
        )

        let quote = try interactor.quote.toBlocking().first()
        XCTAssertEqual(quote?.ticker.symbol, "AAPL")
        XCTAssertEqual(quote?.price, Decimal(180))

        let candles = try interactor.candles(for: .oneWeek).toBlocking().first() ?? []
        XCTAssertEqual(candles.count, 1)
    }

    func testPositionFiltersMatchingSymbolWithPositiveShares() throws {
        let simulator = FakeMarketSimulator()
        let repository = FakePortfolioRepository(positions: [
            PositionRecord(symbol: "MSFT", shares: Decimal(5), avgCost: Decimal(390)),
            PositionRecord(symbol: "AAPL", shares: Decimal(3), avgCost: Decimal(175))
        ])
        let interactor = StockDetailInteractor(
            symbol: "AAPL",
            marketSimulator: simulator,
            repository: repository
        )

        let position = try interactor.position.toBlocking().first() ?? nil
        XCTAssertEqual(position?.symbol, "AAPL")
        XCTAssertEqual(position?.shares, Decimal(3))
    }
}
