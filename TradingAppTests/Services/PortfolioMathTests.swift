import XCTest
@testable import TradingApp

final class PortfolioMathTests: XCTestCase {

    func testWeightedAverageCostAcrossMultipleBuys() {
        // 2 shares @ $100 + 3 shares @ $150 => $650 / 5 = $130
        let avg = PortfolioMath.weightedAverageCost(
            existingShares: Decimal(2),
            existingAvgCost: Decimal(100),
            addedShares: Decimal(3),
            fillPrice: Decimal(150)
        )
        XCTAssertEqual(avg, Decimal(130))
    }

    func testValidateTradeChecksCashAndShares() {
        let buyReq = TradeRequest(symbol: "AAPL", side: .buy, shares: Decimal(60), price: Decimal(200))
        let buyErr = PortfolioMath.validateTrade(
            request: buyReq,
            availableCash: Decimal(10_000),
            ownedShares: Decimal.zero
        )
        XCTAssertEqual(
            buyErr,
            .insufficientBuyingPower(required: Decimal(12_000), available: Decimal(10_000))
        )

        let sellReq = TradeRequest(symbol: "AAPL", side: .sell, shares: Decimal(5), price: Decimal(200))
        let sellErr = PortfolioMath.validateTrade(
            request: sellReq,
            availableCash: Decimal(10_000),
            ownedShares: Decimal(3)
        )
        XCTAssertEqual(
            sellErr,
            .insufficientShares(requested: Decimal(5), available: Decimal(3))
        )

        let zeroReq = TradeRequest(symbol: "AAPL", side: .buy, shares: Decimal.zero, price: Decimal(200))
        XCTAssertEqual(
            PortfolioMath.validateTrade(request: zeroReq, availableCash: Decimal(10_000), ownedShares: .zero),
            .invalidShareQuantity
        )
    }

    func testTotalEquityAndUnrealizedPnLWithDecimal() {
        let tickerA = Ticker(symbol: "AAPL", name: "Apple", sector: "Tech", initialPrice: 100, annualDrift: 0.1, annualVolatility: 0.2)
        let tickerB = Ticker(symbol: "MSFT", name: "Microsoft", sector: "Tech", initialPrice: 200, annualDrift: 0.1, annualVolatility: 0.2)
        let now = Date()
        let quotes = [
            "AAPL": Quote(ticker: tickerA, price: Decimal(string: "110.10")!, openPrice: 100, highPrice: 111, lowPrice: 99, volume: 100, timestamp: now),
            "MSFT": Quote(ticker: tickerB, price: Decimal(string: "190.20")!, openPrice: 200, highPrice: 201, lowPrice: 190, volume: 100, timestamp: now)
        ]
        let positions = [
            PositionRecord(symbol: "AAPL", shares: Decimal(2), avgCost: Decimal(string: "100.00")!),
            PositionRecord(symbol: "MSFT", shares: Decimal(1), avgCost: Decimal(string: "200.00")!)
        ]

        let equity = PortfolioMath.totalEquity(
            cash: Decimal(string: "5000.50")!,
            positions: positions,
            quotesBySymbol: quotes
        )
        // 5000.50 + 220.20 + 190.20 = 5410.90
        XCTAssertEqual(equity, Decimal(string: "5410.90")!)

        let pnl = PortfolioMath.totalUnrealizedPnL(positions: positions, quotesBySymbol: quotes)
        // +20.20 - 9.80 = +10.40
        XCTAssertEqual(pnl, Decimal(string: "10.40")!)
    }
}

/// `sharesForAmount`: dollars to shares, rounded down to 4 decimal places, all in `Decimal`.
final class SharesForAmountTests: XCTestCase {

    private func d(_ string: String) -> Decimal { Decimal(string: string)! }

    func testExactDivision() {
        XCTAssertEqual(PortfolioMath.sharesForAmount(50, price: 200), d("0.25"))
        XCTAssertEqual(PortfolioMath.sharesForAmount(100, price: 25), 4)
        XCTAssertEqual(PortfolioMath.sharesForAmount(d("914.22"), price: d("914.22")), 1)
    }

    func testRepeatingDivisionRoundsDownAtFourPlaces() {
        // Rounding to nearest would give 0.0547, 0.6667 and 0.0012.
        XCTAssertEqual(PortfolioMath.sharesForAmount(50, price: d("914.22")), d("0.0546"))
        XCTAssertEqual(PortfolioMath.sharesForAmount(2, price: 3), d("0.6666"))
        XCTAssertEqual(PortfolioMath.sharesForAmount(d("1.00"), price: d("865.40")), d("0.0011"))
        XCTAssertEqual(PortfolioMath.sharesForAmount(10, price: 3), d("3.3333"))
    }

    func testCostNeverExceedsTheAmount() {
        let amounts = ["0.99", "1.00", "1.01", "9.99", "50.00", "123.45", "333.33", "999.99", "1000.00"].map(d)
        // COST, NFLX and META ranges, plus cheap, odd and sub-dollar prices.
        let prices = ["914.22", "914.20", "865.40", "586.10", "173.81", "99.99", "3.33", "1.00", "0.335", "0.01"].map(d)
        for amount in amounts {
            for price in prices {
                let shares = PortfolioMath.sharesForAmount(amount, price: price)
                let cost = PortfolioMath.estimatedOrderTotal(shares: shares, price: price)
                XCTAssertLessThanOrEqual(cost, amount, "\(amount) at \(price)")
                XCTAssertEqual(shares, shares.rounded(scale: 4), "at most 4 dp: \(amount) at \(price)")
                // Rounding down only drops less than one ten-thousandth of a share (plus cents).
                let nextShares = shares + d("0.0001")
                XCTAssertGreaterThan(nextShares * price, amount, "not rounded down too far: \(amount) at \(price)")
            }
        }
    }

    func testZeroOrNegativeInputsGiveZeroShares() {
        XCTAssertEqual(PortfolioMath.sharesForAmount(50, price: 0), 0)
        XCTAssertEqual(PortfolioMath.sharesForAmount(50, price: -10), 0)
        XCTAssertEqual(PortfolioMath.sharesForAmount(0, price: 100), 0)
        XCTAssertEqual(PortfolioMath.sharesForAmount(-5, price: 100), 0)
    }
}
