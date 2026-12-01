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
