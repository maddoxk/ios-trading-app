import XCTest
import RxSwift
import RxBlocking
@testable import TradingApp

final class WatchlistInteractorTests: XCTestCase {

    func testAddRemoveAndResetDayDelegateToServices() {
        let simulator = FakeMarketSimulator()
        let repository = FakePortfolioRepository(watchlist: [
            WatchlistEntry(symbol: "AAPL", sortIndex: 0, addedAt: Date())
        ])
        let interactor = WatchlistInteractor(marketSimulator: simulator, repository: repository)

        interactor.addTicker(symbol: "NVDA")
        XCTAssertEqual(repository.addedSymbols, ["NVDA"])

        interactor.removeTicker(symbol: "AAPL")
        XCTAssertEqual(repository.removedSymbols, ["AAPL"])

        interactor.resetDay()
        XCTAssertEqual(simulator.resetDayCallCount, 1)
    }

    func testAvailableUniverseMarksTrackedSymbols() throws {
        let simulator = FakeMarketSimulator()
        let repository = FakePortfolioRepository(watchlist: [
            WatchlistEntry(symbol: "AAPL", sortIndex: 0, addedAt: Date())
        ])
        let interactor = WatchlistInteractor(marketSimulator: simulator, repository: repository)

        let universe = try interactor.availableUniverse.toBlocking().first() ?? []
        XCTAssertEqual(universe.count, 3)
        XCTAssertEqual(universe.first(where: { $0.symbol == "AAPL" })?.isInWatchlist, true)
        XCTAssertEqual(universe.first(where: { $0.symbol == "MSFT" })?.isInWatchlist, false)
    }
}
