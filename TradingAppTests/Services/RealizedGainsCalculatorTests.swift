import XCTest
import RxBlocking
import RxSwift
@testable import TradingApp

final class RealizedGainsCalculatorTests: XCTestCase {

    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    private func d(_ string: String) -> Decimal { Decimal(string: string)! }

    /// An order filled `second` seconds after `start`.
    private func order(
        _ symbol: String,
        _ side: TradeSide,
        _ shares: Decimal,
        at price: Decimal,
        second: TimeInterval
    ) -> OrderRecord {
        OrderRecord(id: UUID(), symbol: symbol, side: side, shares: shares, price: price, filledAt: start.addingTimeInterval(second))
    }

    // MARK: - Single symbol

    func testPartialSellRealizesTheSoldSharesAndKeepsTheRestAtTheSameAverageCost() {
        let buy = order("AAPL", .buy, 10, at: 100, second: 1)
        let sell = order("AAPL", .sell, 4, at: 110, second: 2)

        let result = RealizedGainsCalculator.calculate([buy, sell])

        XCTAssertEqual(result.salesByOrderId[sell.id], RealizedSale(orderId: sell.id, costBasis: 400, realizedAmount: 40, realizedPercent: d("0.1")))
        XCTAssertNil(result.salesByOrderId[buy.id], "Buys realize nothing")
        XCTAssertEqual(result.total, 40)
        XCTAssertEqual(result.heldPositions, ["AAPL": PositionRecord(symbol: "AAPL", shares: 6, avgCost: 100)])
    }

    func testFullExitAtALossClearsTheHolding() {
        let sell = order("AAPL", .sell, 5, at: d("92.5"), second: 2)
        let result = RealizedGainsCalculator.calculate([order("AAPL", .buy, 5, at: 100, second: 1), sell])

        XCTAssertEqual(result.salesByOrderId[sell.id]?.realizedAmount, d("-37.5"))
        XCTAssertEqual(result.salesByOrderId[sell.id]?.realizedPercent, d("-0.075"))
        XCTAssertEqual(result.salesByOrderId[sell.id]?.costBasis, 500)
        XCTAssertEqual(result.total, d("-37.5"))
        XCTAssertTrue(result.heldPositions.isEmpty)
    }

    func testFirstBuyRoundsItsAverageCostToFourPlacesLikeTheRepository() {
        let result = RealizedGainsCalculator.calculate([order("AAPL", .buy, 1, at: d("100.123456"), second: 1)])
        XCTAssertEqual(result.heldPositions["AAPL"]?.avgCost, d("100.1235"))
    }

    func testBuysAtDifferentPricesUseTheRoundedWeightedAverageCost() {
        // (300 x $100 + 400 x $101) / 700 = $100.571428..., stored as $100.5714.
        let sell = order("AAPL", .sell, 700, at: 102, second: 3)
        let result = RealizedGainsCalculator.calculate([
            order("AAPL", .buy, 300, at: 100, second: 1),
            order("AAPL", .buy, 400, at: 101, second: 2),
            sell
        ])

        let avgCost = d("100.5714")
        XCTAssertEqual(avgCost, PortfolioMath.weightedAverageCost(existingShares: 300, existingAvgCost: 100, addedShares: 400, fillPrice: 101))
        // With the rounded cost: $1.4286 x 700 = $1,000.02. The unrounded cost would give $1,000.00.
        XCTAssertEqual(result.salesByOrderId[sell.id]?.realizedAmount, d("1000.02"))
        XCTAssertEqual(result.salesByOrderId[sell.id]?.realizedPercent, (102 - avgCost) / avgCost)
        XCTAssertEqual(result.salesByOrderId[sell.id]?.costBasis, d("70399.98"))
    }

    func testSellingEverythingThenRebuyingStartsAFreshAverageCost() {
        let firstSell = order("AAPL", .sell, 2, at: 60, second: 2)
        let secondSell = order("AAPL", .sell, 1, at: 70, second: 4)
        let result = RealizedGainsCalculator.calculate([
            order("AAPL", .buy, 2, at: 50, second: 1),
            firstSell,
            order("AAPL", .buy, 2, at: 80, second: 3),
            secondSell
        ])

        XCTAssertEqual(result.salesByOrderId[firstSell.id]?.realizedAmount, 20)
        // Measured against $80 (the new buy), not a blend with the old $50 shares.
        XCTAssertEqual(result.salesByOrderId[secondSell.id]?.realizedAmount, -10)
        XCTAssertEqual(result.salesByOrderId[secondSell.id]?.realizedPercent, d("-0.125"))
        XCTAssertEqual(result.total, 10)
        XCTAssertEqual(result.heldPositions, ["AAPL": PositionRecord(symbol: "AAPL", shares: 1, avgCost: 80)])
    }

    func testBreakEvenRealizesZero() {
        let sell = order("AAPL", .sell, 3, at: 100, second: 2)
        let result = RealizedGainsCalculator.calculate([order("AAPL", .buy, 3, at: 100, second: 1), sell])
        XCTAssertEqual(result.salesByOrderId[sell.id]?.realizedAmount, 0)
        XCTAssertEqual(result.salesByOrderId[sell.id]?.realizedPercent, 0)
        XCTAssertEqual(result.total, 0)
    }

    func testLessThanHalfACentRoundsToZero() {
        // ($100.004 - $100.0012) x 1 = $0.0028, which is $0.00 to the cent.
        let sell = order("AAPL", .sell, 1, at: d("100.004"), second: 2)
        let result = RealizedGainsCalculator.calculate([order("AAPL", .buy, 1, at: d("100.0012"), second: 1), sell])
        XCTAssertEqual(result.salesByOrderId[sell.id]?.realizedAmount, 0)
        XCTAssertEqual(result.total, 0)
    }

    // MARK: - Several symbols and ordering

    private func interleavedLedger() -> (orders: [OrderRecord], appleFirstSell: OrderRecord, msftSell: OrderRecord, appleExit: OrderRecord) {
        let appleFirstSell = order("AAPL", .sell, 1, at: 105, second: 3)
        let msftSell = order("MSFT", .sell, 1, at: 290, second: 5)
        let appleExit = order("AAPL", .sell, 2, at: 105, second: 6)
        let orders = [
            order("AAPL", .buy, 2, at: 100, second: 1),
            order("MSFT", .buy, 1, at: 300, second: 2),
            appleFirstSell,
            // 1 share at $100 + 1 at $110: average cost $105.
            order("AAPL", .buy, 1, at: 110, second: 4),
            msftSell,
            appleExit
        ]
        return (orders, appleFirstSell, msftSell, appleExit)
    }

    func testInterleavedSymbolsKeepSeparateAverageCosts() {
        let ledger = interleavedLedger()
        let result = RealizedGainsCalculator.calculate(ledger.orders)

        XCTAssertEqual(result.salesByOrderId[ledger.appleFirstSell.id]?.realizedAmount, 5)
        XCTAssertEqual(result.salesByOrderId[ledger.msftSell.id]?.realizedAmount, -10)
        XCTAssertEqual(result.salesByOrderId[ledger.appleExit.id]?.realizedAmount, 0)
        XCTAssertEqual(result.salesByOrderId.count, 3)
        XCTAssertEqual(result.total, -5)
        XCTAssertTrue(result.heldPositions.isEmpty)
    }

    func testNewestFirstInputGivesTheSameResultAsOldestFirst() {
        let ledger = interleavedLedger()
        // The repository emits orders newest first.
        XCTAssertEqual(
            RealizedGainsCalculator.calculate(ledger.orders.reversed()),
            RealizedGainsCalculator.calculate(ledger.orders)
        )
    }

    func testOrdersFilledAtTheSameInstantKeepTheirInputOrder() {
        let buy = order("AAPL", .buy, 1, at: 100, second: 1)
        let sell = order("AAPL", .sell, 1, at: 120, second: 1)
        XCTAssertEqual(RealizedGainsCalculator.calculate([buy, sell]).salesByOrderId[sell.id]?.realizedAmount, 20)
    }

    // MARK: - Edge cases

    func testEmptyLedgerRealizesNothing() {
        XCTAssertEqual(RealizedGainsCalculator.calculate([]), .empty)
        XCTAssertEqual(RealizedGains.empty.total, 0)
    }

    func testZeroAverageCostGivesAZeroPercentInsteadOfDividingByZero() {
        // $0.00004 rounds to an average cost of $0.0000.
        let sell = order("AAPL", .sell, 1, at: 1, second: 2)
        let result = RealizedGainsCalculator.calculate([order("AAPL", .buy, 1, at: d("0.00004"), second: 1), sell])
        XCTAssertEqual(result.salesByOrderId[sell.id]?.realizedAmount, 1)
        XCTAssertEqual(result.salesByOrderId[sell.id]?.realizedPercent, 0)
    }

    func testSellWithNothingHeldIsSkipped() {
        let sell = order("AAPL", .sell, 1, at: 100, second: 1)
        let result = RealizedGainsCalculator.calculate([sell])
        XCTAssertNil(result.salesByOrderId[sell.id])
        XCTAssertEqual(result.total, 0)
        XCTAssertTrue(result.heldPositions.isEmpty)
    }

    // MARK: - Parity with the repository

    /// Replaying the ledger the repository wrote must land on exactly the positions it stored,
    /// including first-buy rounding, weighted averages, full exits, rebuys and a limit sell fill.
    func testReplayEndsAtTheRepositorysStoredAverageCosts() throws {
        let repository = PortfolioRepository(persistenceController: PersistenceController(inMemory: true))
        func trade(_ symbol: String, _ side: TradeSide, _ shares: String, _ price: String) throws {
            _ = try repository.executeTrade(
                TradeRequest(symbol: symbol, side: side, shares: d(shares), price: d(price))
            ).toBlocking().single()
        }

        try trade("AAPL", .buy, "3", "100.123456")
        try trade("AAPL", .buy, "7", "99.987")
        try trade("AAPL", .sell, "4", "101.5")
        try trade("MSFT", .buy, "2", "300.3333")
        try trade("MSFT", .sell, "2", "299")
        try trade("MSFT", .buy, "1", "310.07")
        try trade("AAPL", .buy, "5", "98.76")
        let limit = try repository.placeLimitOrder(
            LimitOrderRequest(symbol: "AAPL", side: .sell, shares: 2, limitPrice: d("102.34"))
        ).toBlocking().single()
        let limitFill = try repository.fillLimitOrder(id: limit.id, fillPrice: d("102.34")).toBlocking().single()
        try trade("NVDA", .buy, "9", "130.4567")
        try trade("NVDA", .buy, "2", "129.9")

        let orders = try XCTUnwrap(repository.orders.toBlocking().first())
        let stored = try XCTUnwrap(repository.positions.toBlocking().first())
        let result = RealizedGainsCalculator.calculate(orders)

        XCTAssertEqual(orders.count, 10)
        XCTAssertEqual(stored.count, 3)
        XCTAssertEqual(result.heldPositions, Dictionary(uniqueKeysWithValues: stored.map { ($0.symbol, $0) }))
        XCTAssertNotNil(result.salesByOrderId[limitFill.id], "A filled limit sell is included")
        XCTAssertEqual(result.salesByOrderId.count, 3)
    }
}
