import XCTest
@testable import TradingApp

final class AllocationCalculatorTests: XCTestCase {

    private let sectors: [String: String] = [
        "AAPL": "Technology", "MSFT": "Technology", "NVDA": "Semiconductors",
        "JPM": "Financials", "AMZN": "Consumer"
    ]

    private func quote(_ symbol: String, _ price: Decimal) -> Quote {
        let ticker = Ticker(symbol: symbol, name: symbol, sector: "ignored", initialPrice: price, annualDrift: 0, annualVolatility: 0)
        return Quote(ticker: ticker, price: price, openPrice: price, highPrice: price, lowPrice: price, volume: 0, timestamp: Date(timeIntervalSince1970: 0))
    }

    private func position(_ symbol: String, shares: Decimal, avgCost: Decimal) -> PositionRecord {
        PositionRecord(symbol: symbol, shares: shares, avgCost: avgCost)
    }

    // MARK: - Slices

    func testAggregatesSectorsSortsByValueAndPutsCashLast() {
        let slices = AllocationCalculator.slices(
            cash: 2_000,
            positions: [
                position("AAPL", shares: 10, avgCost: 100),   // 10 x 150 = 1,500
                position("MSFT", shares: 5, avgCost: 300),    // 5 x 300  = 1,500
                position("JPM", shares: 20, avgCost: 200)     // 20 x 250 = 5,000
            ],
            quotesBySymbol: ["AAPL": quote("AAPL", 150), "MSFT": quote("MSFT", 300), "JPM": quote("JPM", 250)],
            sectorBySymbol: sectors
        )

        XCTAssertEqual(slices.map(\.name), ["Financials", "Technology", "Cash"])
        XCTAssertEqual(slices.map(\.value), [5_000, 3_000, 2_000])
        XCTAssertEqual(slices.map(\.percent), [50, 30, 20])
        XCTAssertEqual(slices.map(\.isCash), [false, false, true])
    }

    func testCashStaysLastEvenWhenLargest() {
        let slices = AllocationCalculator.slices(
            cash: 9_000,
            positions: [position("AAPL", shares: 10, avgCost: 100)],
            quotesBySymbol: ["AAPL": quote("AAPL", 100)],
            sectorBySymbol: sectors
        )
        XCTAssertEqual(slices.map(\.name), ["Technology", "Cash"])
        XCTAssertEqual(slices.map(\.percent), [10, 90])
    }

    func testMissingQuoteFallsBackToAverageCost() {
        let slices = AllocationCalculator.slices(
            cash: 0,
            positions: [position("NVDA", shares: 4, avgCost: Decimal(string: "125.50")!)],
            quotesBySymbol: [:],
            sectorBySymbol: sectors
        )
        XCTAssertEqual(slices, [AllocationSlice(name: "Semiconductors", isCash: false, value: Decimal(string: "502.00")!, percent: 100)])
    }

    func testUnknownSymbolGoesToOtherAndZeroCashIsOmitted() {
        let slices = AllocationCalculator.slices(
            cash: 0,
            positions: [position("ZZZZ", shares: 1, avgCost: 10), position("AAPL", shares: 1, avgCost: 30)],
            quotesBySymbol: [:],
            sectorBySymbol: sectors
        )
        XCTAssertEqual(slices.map(\.name), ["Technology", AllocationCalculator.otherSectorName])
        XCTAssertEqual(slices.map(\.percent), [75, 25])
    }

    func testTechnologyAndSemiconductorsStaySeparateInTheRealUniverse() {
        let slices = AllocationCalculator.slices(
            cash: 0,
            positions: [position("AAPL", shares: 1, avgCost: 100), position("NVDA", shares: 1, avgCost: 100)],
            quotesBySymbol: [:]
        )
        XCTAssertEqual(Set(slices.map(\.name)), ["Technology", "Semiconductors"])
    }

    func testNoPositionsIsAllCash() {
        let slices = AllocationCalculator.slices(cash: 10_000, positions: [], quotesBySymbol: [:], sectorBySymbol: sectors)
        XCTAssertEqual(slices, [AllocationSlice(name: "Cash", isCash: true, value: 10_000, percent: 100)])
    }

    func testZeroShareAndZeroEverythingEdgeCases() {
        let zeroShares = AllocationCalculator.slices(
            cash: 500,
            positions: [position("AAPL", shares: 0, avgCost: 100)],
            quotesBySymbol: [:],
            sectorBySymbol: sectors
        )
        XCTAssertEqual(zeroShares.map(\.name), ["Cash"])

        let empty = AllocationCalculator.slices(cash: 0, positions: [], quotesBySymbol: [:], sectorBySymbol: sectors)
        XCTAssertEqual(empty, [AllocationSlice(name: "Cash", isCash: true, value: 0, percent: 100)])
    }

    func testEqualValueSectorsTieBreakByName() {
        let slices = AllocationCalculator.slices(
            cash: 0,
            positions: [position("JPM", shares: 1, avgCost: 100), position("AMZN", shares: 1, avgCost: 100)],
            quotesBySymbol: [:],
            sectorBySymbol: sectors
        )
        XCTAssertEqual(slices.map(\.name), ["Consumer", "Financials"])
    }

    // MARK: - Largest remainder

    func testLargestRemainderThirdsSumTo100() {
        XCTAssertEqual(AllocationCalculator.largestRemainderPercents([1, 1, 1]), [34, 33, 33])
    }

    func testLargestRemainderGivesPointsToBiggestRemainders() {
        // Exact: 41.5, 41.5, 17.0 -> floors 41, 41, 17 (99) -> first 41.5 gets the point.
        XCTAssertEqual(AllocationCalculator.largestRemainderPercents([415, 415, 170]), [42, 41, 17])
        // Exact: 66.66.., 16.66.., 16.66.. -> 67, 17, 16.
        XCTAssertEqual(AllocationCalculator.largestRemainderPercents([4, 1, 1]), [67, 17, 16])
    }

    func testLargestRemainderTinySliceAndDegenerateInputs() {
        let percents = AllocationCalculator.largestRemainderPercents([Decimal(string: "9990")!, Decimal(string: "4")!, 6])
        XCTAssertEqual(percents, [100, 0, 0])
        XCTAssertEqual(AllocationCalculator.largestRemainderPercents([]), [])
        XCTAssertEqual(AllocationCalculator.largestRemainderPercents([0, 0]), [0, 0])
        XCTAssertEqual(AllocationCalculator.largestRemainderPercents([-5, 5]), [0, 100])
    }

    func testPercentsAlwaysSumTo100ForManyMixes() {
        var generator = SeededGenerator(seed: 42)
        for _ in 0..<200 {
            let count = Int.random(in: 1...8, using: &generator)
            let values = (0..<count).map { _ in Decimal(Int.random(in: 1...1_000_000, using: &generator)) / 100 }
            let sum = AllocationCalculator.largestRemainderPercents(values).reduce(Decimal.zero, +)
            XCTAssertEqual(sum, 100, "\(values)")
        }
    }

    // MARK: - Insight

    private func sector(_ name: String, _ value: Decimal) -> AllocationSlice {
        AllocationSlice(name: name, isCash: false, value: value, percent: 0)
    }

    private let cash = AllocationSlice(name: "Cash", isCash: true, value: 50_000, percent: 0)

    func testInsightAllCashAndSingleSector() {
        XCTAssertEqual(AllocationInsight.evaluate([cash]), .allCash)
        XCTAssertEqual(AllocationInsight.evaluate([]), .allCash)
        XCTAssertEqual(AllocationInsight.evaluate([sector("Media", 10), cash]), .singleSector(name: "Media"))
    }

    func testInsightIgnoresCashWhenWeighting() {
        // Technology is only about 1.2% of the whole account (600 of 51,000), but 60% of the money in stocks.
        let slices = [sector("Technology", 600), sector("Media", 400), cash]
        XCTAssertEqual(AllocationInsight.evaluate(slices), .concentrated(name: "Technology", percent: 60))
    }

    func testInsightConcentratedAtExactlyFiftyPercent() {
        XCTAssertEqual(
            AllocationInsight.evaluate([sector("Technology", 50), sector("Media", 25), sector("Consumer", 25)]),
            .concentrated(name: "Technology", percent: 50)
        )
    }

    func testInsightWellSpreadNeedsThreeSectorsAndLargestAtMost35() {
        XCTAssertEqual(
            AllocationInsight.evaluate([sector("Technology", 35), sector("Media", 35), sector("Consumer", 30)]),
            .wellSpread(sectorCount: 3, largestPercent: 35)
        )
        // Largest 36% is not "nicely spread".
        XCTAssertEqual(
            AllocationInsight.evaluate([sector("Technology", 36), sector("Media", 34), sector("Consumer", 30)]),
            .neutral(name: "Technology", percent: 36)
        )
    }

    func testInsightNeutralBetweenSpreadAndConcentrated() {
        // 45/30/25: not concentrated, not spread.
        XCTAssertEqual(
            AllocationInsight.evaluate([sector("Technology", 45), sector("Media", 30), sector("Consumer", 25)]),
            .neutral(name: "Technology", percent: 45)
        )
    }

    func testInsightCopyIsEducationalAndNamesTheSector() {
        let other = AllocationCalculator.otherSectorName
        let messages = [
            AllocationInsight.allCash,
            .singleSector(name: "Media"),
            .concentrated(name: "Technology", percent: 68),
            .wellSpread(sectorCount: 4, largestPercent: 30),
            .neutral(name: other, percent: 40),
            .singleSector(name: other),
            .neutral(name: "Technology", percent: 42)
        ].map(\.message)

        XCTAssertEqual(messages[0], "You're all in cash. Buy a stock to see how your portfolio is spread.")
        // Stays within stocks: cash isn't affected by a sector's bad day.
        XCTAssertEqual(
            messages[1],
            "All of your money in stocks is in Media. When that industry has a bad day, all of your stocks feel it."
        )

        XCTAssertEqual(
            messages[2],
            "68% of your money in stocks is in Technology. Spreading across more sectors can reduce how much one industry's bad day affects you."
        )
        XCTAssertEqual(messages[3], "Nicely spread: your money in stocks is across 4 sectors, and none is more than 30%.")
        XCTAssertEqual(messages[4], "Your largest sector is one the app doesn't list, at 40% of your money in stocks.")
        XCTAssertEqual(
            messages[5],
            "All of your money in stocks is in a sector the app doesn't list. When that industry has a bad day, all of your stocks feel it."
        )
        XCTAssertEqual(messages[6], "Your largest sector is Technology, at 42% of your money in stocks.")

        // "largest" is banned for company claims ("the largest chipmaker"); here it only names
        // the biggest slice of the user's own portfolio, so it's allowed for these messages.
        for message in messages {
            XCTAssertEqual(
                CopyGuard.violations(in: message, alsoBanning: ["everything you own"], allowing: ["largest"]),
                [],
                message
            )
        }
    }
}
