import XCTest
@testable import TradingApp

final class DayChangeCalculatorTests: XCTestCase {

    /// Today began at `dayStart`; anything filled before it was "held from before today".
    private let dayStart = Date(timeIntervalSince1970: 1_700_000_000)

    private func d(_ string: String) -> Decimal { Decimal(string: string)! }

    /// An order filled `second` seconds after the day began (negative is before today).
    private func order(_ symbol: String, _ side: TradeSide, _ shares: Decimal, at price: Decimal, second: TimeInterval) -> OrderRecord {
        OrderRecord(id: UUID(), symbol: symbol, side: side, shares: shares, price: price, filledAt: dayStart.addingTimeInterval(second))
    }

    private func held(_ symbol: String, _ shares: Decimal, avgCost: Decimal = 1) -> PositionRecord {
        PositionRecord(symbol: symbol, shares: shares, avgCost: avgCost)
    }

    /// Both stages, the way the presenter runs them.
    private func calculate(
        positions: [PositionRecord],
        orders: [OrderRecord],
        opens: [String: Decimal],
        prices: [String: Decimal],
        dayStartedAt: Date? = nil
    ) -> (references: [String: Decimal], change: PortfolioDayChange) {
        let references = DayChangeCalculator.referencePrices(
            positions: positions,
            orders: orders,
            dayStartedAt: dayStartedAt ?? dayStart,
            openPrices: opens
        )
        return (references, DayChangeCalculator.change(positions: positions, referencePrices: references, prices: prices))
    }

    // MARK: - Single symbol

    func testNoHoldingsIsEmptyEvenWithFillsToday() {
        let buy = order("AAPL", .buy, 5, at: 100, second: 10)
        let sell = order("AAPL", .sell, 5, at: 101, second: 20)
        let result = calculate(positions: [], orders: [sell, buy], opens: ["AAPL": 100], prices: ["AAPL": 102])

        XCTAssertEqual(result.references, [:])
        XCTAssertEqual(result.change, .empty)
        XCTAssertEqual(result.change.total, .zero)
        XCTAssertEqual(result.change.percent, .zero)
    }

    func testSharesHeldFromBeforeTodayCountFromTheDayOpen() {
        let yesterday = order("AAPL", .buy, 10, at: 90, second: -3_600)
        let result = calculate(
            positions: [held("AAPL", 10, avgCost: 90)],
            orders: [yesterday],
            opens: ["AAPL": 100],
            prices: ["AAPL": 102]
        )

        XCTAssertEqual(result.references, ["AAPL": 100], "The day open, not the average cost")
        XCTAssertEqual(result.change.positionsBySymbol["AAPL"], PositionDayChange(amount: 20, percent: d("0.02")))
        XCTAssertEqual(result.change.total, 20)
        XCTAssertEqual(result.change.percent, d("0.02"))
    }

    func testSharesBoughtTodayCountFromTheirFillPrice() {
        let buy = order("AAPL", .buy, 5, at: 180, second: 60)
        let positions = [held("AAPL", 5, avgCost: 180)]

        let atFill = calculate(positions: positions, orders: [buy], opens: ["AAPL": 170], prices: ["AAPL": 180])
        XCTAssertEqual(atFill.references, ["AAPL": 180])
        XCTAssertEqual(atFill.change.positionsBySymbol["AAPL"], PositionDayChange(amount: 0, percent: 0), "No made-up gain from the open")
        XCTAssertEqual(atFill.change.total, 0)

        let later = calculate(positions: positions, orders: [buy], opens: ["AAPL": 170], prices: ["AAPL": 183])
        XCTAssertEqual(later.change.positionsBySymbol["AAPL"]?.amount, 15)
        XCTAssertEqual(later.change.positionsBySymbol["AAPL"]?.percent, Decimal(3) / Decimal(180))
    }

    func testAFillAtTheExactDayStartCountsAsToday() {
        let buy = order("AAPL", .buy, 2, at: 50, second: 0)
        let result = calculate(positions: [held("AAPL", 2)], orders: [buy], opens: ["AAPL": 40], prices: ["AAPL": 50])
        XCTAssertEqual(result.references, ["AAPL": 50])
        XCTAssertEqual(result.change.total, 0)
    }

    func testHeldFromBeforePlusMoreBoughtTodayPoolsLikeAverageCost() {
        let yesterday = order("AAPL", .buy, 10, at: 90, second: -60)
        let today = order("AAPL", .buy, 10, at: 110, second: 60)
        let result = calculate(
            positions: [held("AAPL", 20, avgCost: 100)],
            orders: [today, yesterday],
            opens: ["AAPL": 100],
            prices: ["AAPL": 112]
        )

        // 10 at the $100 open and 10 at the $110 fill.
        XCTAssertEqual(result.references, ["AAPL": 105])
        XCTAssertEqual(result.change.positionsBySymbol["AAPL"], PositionDayChange(amount: 140, percent: Decimal(7) / Decimal(105)))
    }

    func testPooledReferenceIsRoundedLikeTheRepositorysAverageCost() {
        let today = order("AAPL", .buy, 2, at: 100, second: 60)
        let result = calculate(positions: [held("AAPL", 3)], orders: [today], opens: ["AAPL": 101], prices: ["AAPL": 101])
        let expected = PortfolioMath.weightedAverageCost(existingShares: 1, existingAvgCost: 101, addedShares: 2, fillPrice: 100)
        XCTAssertEqual(expected, d("100.3333"))
        XCTAssertEqual(result.references, ["AAPL": expected])
        // 3 × (101 - 100.3333) = 2.0001
        XCTAssertEqual(result.change.positionsBySymbol["AAPL"]?.amount, d("2"))
    }

    func testAPartialSellTodayLeavesThePoolAtItsRunningReference() {
        let yesterday = order("AAPL", .buy, 10, at: 90, second: -60)
        let buy = order("AAPL", .buy, 10, at: 110, second: 60)
        let sell = order("AAPL", .sell, 5, at: 120, second: 120)
        let result = calculate(
            positions: [held("AAPL", 15, avgCost: 100)],
            orders: [sell, buy, yesterday],
            opens: ["AAPL": 100],
            prices: ["AAPL": 108]
        )

        XCTAssertEqual(result.references, ["AAPL": 105], "A sell doesn't move the reference")
        XCTAssertEqual(result.change.positionsBySymbol["AAPL"]?.amount, 45)
    }

    func testAPartialSellOfSharesHeldFromBeforeKeepsTheOpen() {
        let yesterday = order("AAPL", .buy, 10, at: 90, second: -60)
        let sell = order("AAPL", .sell, 4, at: 104, second: 60)
        let result = calculate(
            positions: [held("AAPL", 6, avgCost: 90)],
            orders: [sell, yesterday],
            opens: ["AAPL": 100],
            prices: ["AAPL": 103]
        )
        XCTAssertEqual(result.references, ["AAPL": 100])
        XCTAssertEqual(result.change.positionsBySymbol["AAPL"], PositionDayChange(amount: 18, percent: d("0.03")))
    }

    func testSellingEverythingTodayThenBuyingAgainStartsFromTheNewFill() {
        let yesterday = order("AAPL", .buy, 10, at: 90, second: -60)
        let sellAll = order("AAPL", .sell, 10, at: 105, second: 60)
        let rebuy = order("AAPL", .buy, 3, at: 107, second: 120)
        let result = calculate(
            positions: [held("AAPL", 3, avgCost: 107)],
            orders: [rebuy, sellAll, yesterday],
            opens: ["AAPL": 100],
            prices: ["AAPL": 110]
        )
        XCTAssertEqual(result.references, ["AAPL": 107], "The old shares and the open are gone")
        XCTAssertEqual(result.change.positionsBySymbol["AAPL"]?.amount, 9)
    }

    // MARK: - Several symbols

    func testASymbolSoldOutTodayContributesNothing() {
        let soldOut = [
            order("TSLA", .buy, 4, at: 200, second: -60),
            order("TSLA", .sell, 4, at: 210, second: 60)
        ]
        let result = calculate(
            positions: [held("AAPL", 10)],
            orders: soldOut,
            opens: ["AAPL": 100, "TSLA": 200],
            prices: ["AAPL": 101, "TSLA": 250]
        )
        XCTAssertEqual(Set(result.change.positionsBySymbol.keys), ["AAPL"])
        XCTAssertEqual(result.change.total, 10, "TSLA's sale shows in Realized from sales instead")
    }

    func testSeveralSymbolsAddUpAndThePercentIsOverTheReferenceValue() {
        let msftToday = order("MSFT", .buy, 2, at: 400, second: 60)
        let result = calculate(
            positions: [held("AAPL", 10), held("MSFT", 2)],
            orders: [msftToday],
            opens: ["AAPL": 100, "MSFT": 390],
            prices: ["AAPL": 98, "MSFT": 410]
        )

        XCTAssertEqual(result.change.positionsBySymbol["AAPL"], PositionDayChange(amount: -20, percent: d("-0.02")))
        XCTAssertEqual(result.change.positionsBySymbol["MSFT"], PositionDayChange(amount: 20, percent: d("0.025")))
        XCTAssertEqual(result.change.total, 0)
        XCTAssertEqual(result.change.percent, 0)

        let down = DayChangeCalculator.change(
            positions: [held("AAPL", 10), held("MSFT", 2)],
            referencePrices: result.references,
            prices: ["AAPL": 97, "MSFT": 405]
        )
        // -30 + 10 over 10 × 100 + 2 × 400.
        XCTAssertEqual(down.total, -20)
        XCTAssertEqual(down.percent, Decimal(-20) / Decimal(1_800))
    }

    func testTheTotalIsRoundedOnceFromUnroundedPositions() {
        // Each position moves half a cent: rounded alone each shows $0.01, together they're $0.01.
        let result = calculate(
            positions: [held("AAPL", d("0.5")), held("MSFT", d("0.5"))],
            orders: [],
            opens: ["AAPL": 100, "MSFT": 200],
            prices: ["AAPL": d("100.01"), "MSFT": d("200.01")]
        )
        XCTAssertEqual(result.change.positionsBySymbol["AAPL"]?.amount, d("0.01"))
        XCTAssertEqual(result.change.positionsBySymbol["MSFT"]?.amount, d("0.01"))
        XCTAssertEqual(result.change.total, d("0.01"))
    }

    // MARK: - Guards and ordering

    func testAZeroReferenceNeverDividesByZero() {
        let result = calculate(positions: [held("AAPL", 10)], orders: [], opens: ["AAPL": 0], prices: ["AAPL": 5])
        XCTAssertEqual(result.change.positionsBySymbol["AAPL"], PositionDayChange(amount: 50, percent: 0))
        XCTAssertEqual(result.change.total, 50)
        XCTAssertEqual(result.change.percent, 0)
    }

    func testAPositionWithoutAQuoteIsLeftOut() {
        let noOpen = calculate(positions: [held("AAPL", 10)], orders: [], opens: [:], prices: ["AAPL": 5])
        XCTAssertEqual(noOpen.references, [:])
        XCTAssertEqual(noOpen.change, .empty)

        let noPrice = calculate(positions: [held("AAPL", 10)], orders: [], opens: ["AAPL": 5], prices: [:])
        XCTAssertEqual(noPrice.change, .empty)
    }

    func testNewestFirstAndOldestFirstFillsGiveTheSameResult() {
        let fills = [
            order("AAPL", .buy, 4, at: 101, second: 10),
            order("AAPL", .sell, 6, at: 99, second: 20),
            order("AAPL", .buy, 2, at: d("102.37"), second: 30),
            order("MSFT", .buy, 1, at: 400, second: 40),
            order("AAPL", .buy, d("0.5"), at: 98, second: 50)
        ]
        let positions = [held("AAPL", d("10.5")), held("MSFT", 1)]
        let opens: [String: Decimal] = ["AAPL": 100, "MSFT": 395]
        let prices: [String: Decimal] = ["AAPL": d("100.55"), "MSFT": 402]

        let oldestFirst = calculate(positions: positions, orders: fills, opens: opens, prices: prices)
        let newestFirst = calculate(positions: positions, orders: fills.reversed(), opens: opens, prices: prices)
        XCTAssertEqual(oldestFirst.references, newestFirst.references)
        XCTAssertEqual(oldestFirst.change, newestFirst.change)
        // The 6-share sell happens after the first buy, so the pool never empties.
        XCTAssertNotEqual(oldestFirst.references["AAPL"], 100)
    }

    func testADayResetRebasesEverythingToTheNewOpen() {
        let fills = [
            order("AAPL", .buy, 10, at: 90, second: -60),
            order("AAPL", .buy, 5, at: 110, second: 60),
            order("AAPL", .sell, 3, at: 115, second: 120)
        ]
        let positions = [held("AAPL", 12)]
        let before = calculate(positions: positions, orders: fills, opens: ["AAPL": 100], prices: ["AAPL": 112])
        XCTAssertNotEqual(before.change.total, 0)

        // Pull-to-refresh: a new day starts after every fill, and the open moves to the price.
        let reset = calculate(
            positions: positions,
            orders: fills,
            opens: ["AAPL": 112],
            prices: ["AAPL": 112],
            dayStartedAt: dayStart.addingTimeInterval(600)
        )
        XCTAssertEqual(reset.references, ["AAPL": 112])
        XCTAssertEqual(reset.change.positionsBySymbol["AAPL"], PositionDayChange(amount: 0, percent: 0))
        XCTAssertEqual(reset.change.total, 0)
    }
}
