import XCTest
@testable import TradingApp

final class EqualWeightCalculatorTests: XCTestCase {

    private let symbols = ["AAPL", "MSFT", "NVDA", "AMZN", "GOOGL", "META", "TSLA", "AMD", "NFLX", "JPM", "V", "COST", "DIS", "KO"]

    private func dec(_ string: String) -> Decimal { Decimal(string: string)! }

    func testFourteenStocksHandComputed() throws {
        // $14,000 across 14 stocks is $1,000 each. Every stock started at $100, so each holds
        // 10 shares; they're now $100, $105, … $165. Value = 10 × (100 + 105 + … + 165)
        // = 10 × 1,855 = $18,550.00.
        let start = Dictionary(uniqueKeysWithValues: symbols.map { ($0, Decimal(100)) })
        let current = Dictionary(uniqueKeysWithValues: symbols.enumerated().map { ($1, Decimal(100 + 5 * $0)) })

        let reference = try XCTUnwrap(EqualWeightCalculator.reference(startingCash: 14_000, startPrices: start, currentPrices: current))
        XCTAssertEqual(reference, EqualWeightReference(value: dec("18550.00"), symbolCount: 14))
    }

    func testFractionalSharesAreNotRoundedBeforeValuing() throws {
        // $10,000 / 3 = $3,333.33… each. Exact: 66.66… × $60 + 16.66… × $150 + 26.66… × $125
        // = 4,000 + 2,500 + 3,333.33… = $9,833.33. Rounding shares to 4 places first would
        // give $9,833.34.
        let reference = try XCTUnwrap(EqualWeightCalculator.reference(
            startingCash: 10_000,
            startPrices: ["A": 50, "B": 200, "C": 125],
            currentPrices: ["A": 60, "B": 150, "C": 125]
        ))
        XCTAssertEqual(reference.value, dec("9833.33"))
        XCTAssertEqual(reference.symbolCount, 3)
    }

    func testTenThousandOverFourteenAtAPriceWithNoExactShareCountIsExact() throws {
        // $10,000 / 14 = $714.2857… buys 0.78132… shares at $914.20: neither is exact in decimal.
        let start = Dictionary(uniqueKeysWithValues: symbols.map { ($0, dec("914.20")) })

        // Unchanged prices give back exactly the starting balance, not $9,999.99.
        let flat = try XCTUnwrap(EqualWeightCalculator.reference(startingCash: 10_000, startPrices: start, currentPrices: start))
        XCTAssertEqual(flat.value, dec("10000.00"))

        // At $1,000 each: 10,000 × 1,000 / 914.20 = 10,938.5254… → $10,938.53.
        let up = start.mapValues { _ in Decimal(1_000) }
        let moved = try XCTUnwrap(EqualWeightCalculator.reference(startingCash: 10_000, startPrices: start, currentPrices: up))
        XCTAssertEqual(moved.value, dec("10938.53"))
        XCTAssertEqual(moved.value, moved.value.rounded(scale: 2), "Rounded to cents")
    }

    func testSymbolsWithoutAUsableStartOrCurrentPriceAreLeftOutOfTheSplit() throws {
        var start = Dictionary(uniqueKeysWithValues: symbols.map { ($0, Decimal(100)) })
        var current = start
        start["KO"] = .zero          // a zero start price can't buy shares
        current["DIS"] = nil         // no current quote
        current["COST"] = .zero      // a zero quote is treated as missing
        current["ZZZZ"] = 999        // a current price with no start price is ignored

        // 11 usable stocks share the $11,000, so each gets $1,000 (10 shares at $100). AAPL
        // doubles to $200, so the value is 10 × 200 + 10 × 10 × 100 = $12,000.00.
        current["AAPL"] = 200
        let reference = try XCTUnwrap(EqualWeightCalculator.reference(startingCash: 11_000, startPrices: start, currentPrices: current))
        XCTAssertEqual(reference, EqualWeightReference(value: dec("12000.00"), symbolCount: 11))
    }

    func testNothingUsableReturnsNil() {
        XCTAssertNil(EqualWeightCalculator.reference(startingCash: 10_000, startPrices: [:], currentPrices: ["AAPL": 100]))
        XCTAssertNil(EqualWeightCalculator.reference(startingCash: 10_000, startPrices: ["AAPL": 100], currentPrices: [:]))
        XCTAssertNil(EqualWeightCalculator.reference(startingCash: 10_000, startPrices: ["AAPL": 0], currentPrices: ["AAPL": 100]))
        XCTAssertNil(EqualWeightCalculator.reference(startingCash: 0, startPrices: ["AAPL": 100], currentPrices: ["AAPL": 100]))
    }

    func testAResetStartsTheSplitOverFromTheNewBalanceAndPrices() throws {
        // Before: $10,000 at $100, now $150 → $15,000. After a reset to $1,000 at today's $150,
        // the same $150 is worth exactly the new $1,000.
        let before = try XCTUnwrap(EqualWeightCalculator.reference(startingCash: 10_000, startPrices: ["AAPL": 100], currentPrices: ["AAPL": 150]))
        XCTAssertEqual(before.value, 15_000)
        let after = try XCTUnwrap(EqualWeightCalculator.reference(startingCash: 1_000, startPrices: ["AAPL": 150], currentPrices: ["AAPL": 150]))
        XCTAssertEqual(after.value, 1_000)
    }
}
