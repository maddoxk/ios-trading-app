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

    func testWatchlistOnlyChangesDoNotPushAnUnchangedSnapshot() throws {
        let repository = PortfolioRepository(
            persistenceController: PersistenceController(inMemory: true),
            startPriceProvider: { ["AAPL": 180] }
        )
        let interactor = PortfolioInteractor(marketSimulator: FakeMarketSimulator(), repository: repository)
        let disposeBag = DisposeBag()
        var snapshots: [PortfolioSnapshotData] = []
        var ledgerEmissions = 0
        interactor.portfolioSnapshot.subscribe(onNext: { snapshots.append($0) }).disposed(by: disposeBag)
        repository.ledger.subscribe(onNext: { _ in ledgerEmissions += 1 }).disposed(by: disposeBag)
        XCTAssertEqual(snapshots.count, 1)

        for edit in [{ repository.addToWatchlist(symbol: "NVDA") }, { repository.removeFromWatchlist(symbol: "NVDA") }] {
            let before = ledgerEmissions
            edit()
            _ = try repository.ledger.skip(1).toBlocking(timeout: 2).first()
            XCTAssertEqual(ledgerEmissions, before + 1, "The repository re-sent its unchanged ledger")
        }
        XCTAssertEqual(snapshots.count, 1, "…but Portfolio saw no new snapshot")

        // A real ledger change still comes through, with the start prices from the same value.
        _ = try repository.executeTrade(TradeRequest(symbol: "AAPL", side: .buy, shares: 1, price: 180)).toBlocking().single()
        XCTAssertEqual(snapshots.count, 2)
        XCTAssertEqual(snapshots.last?.positions.map(\.symbol), ["AAPL"])
        XCTAssertEqual(snapshots.map(\.startPrices), [["AAPL": 180], ["AAPL": 180]])
    }
}
