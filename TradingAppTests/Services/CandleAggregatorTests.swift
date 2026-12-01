import XCTest
@testable import TradingApp

final class CandleAggregatorTests: XCTestCase {

    func testTicksWithinSameBucketUpdateOHLCAndVolume() {
        let aggregator = CandleAggregator(bucketDuration: 5)
        let t0 = Date(timeIntervalSince1970: 1_000)

        aggregator.appendTick(price: Decimal(string: "100.00")!, timestamp: t0, volume: 10)
        aggregator.appendTick(price: Decimal(string: "103.50")!, timestamp: t0.addingTimeInterval(1.5), volume: 20)
        aggregator.appendTick(price: Decimal(string: "98.25")!, timestamp: t0.addingTimeInterval(3.0), volume: 15)
        let candles = aggregator.appendTick(price: Decimal(string: "101.00")!, timestamp: t0.addingTimeInterval(4.9), volume: 5)

        XCTAssertEqual(candles.count, 1)
        let candle = try! XCTUnwrap(candles.first)
        XCTAssertEqual(candle.timestamp, Date(timeIntervalSince1970: 1_000))
        XCTAssertEqual(candle.open, Decimal(string: "100.00")!)
        XCTAssertEqual(candle.high, Decimal(string: "103.50")!)
        XCTAssertEqual(candle.low, Decimal(string: "98.25")!)
        XCTAssertEqual(candle.close, Decimal(string: "101.00")!)
        XCTAssertEqual(candle.volume, 50)
    }

    func testBucketEdgeStartsNewCandle() {
        let aggregator = CandleAggregator(bucketDuration: 5)
        let t0 = Date(timeIntervalSince1970: 1_000)

        aggregator.appendTick(price: Decimal(string: "50.00")!, timestamp: t0.addingTimeInterval(4.5), volume: 10)
        let candles = aggregator.appendTick(price: Decimal(string: "51.00")!, timestamp: t0.addingTimeInterval(5.0), volume: 12)

        XCTAssertEqual(candles.count, 2)
        XCTAssertEqual(candles[0].timestamp, Date(timeIntervalSince1970: 1_000))
        XCTAssertEqual(candles[1].timestamp, Date(timeIntervalSince1970: 1_005))
        XCTAssertEqual(candles[1].open, Decimal(string: "51.00")!)
    }

    func testOutOfOrderStaleTickIsIgnored() {
        let aggregator = CandleAggregator(bucketDuration: 5)
        let t1 = Date(timeIntervalSince1970: 1_010)
        aggregator.appendTick(price: Decimal(string: "75.00")!, timestamp: t1, volume: 10)

        let stale = Date(timeIntervalSince1970: 1_002)
        let candles = aggregator.appendTick(price: Decimal(string: "99.00")!, timestamp: stale, volume: 100)

        XCTAssertEqual(candles.count, 1)
        XCTAssertEqual(candles[0].close, Decimal(string: "75.00")!)
    }

    func testMaxCandlesCapsHistoryWindow() {
        let aggregator = CandleAggregator(bucketDuration: 5, maxCandles: 3)
        for i in 0..<5 {
            let date = Date(timeIntervalSince1970: Double(1_000 + i * 5))
            aggregator.appendTick(price: Decimal(100 + i), timestamp: date, volume: 10)
        }
        XCTAssertEqual(aggregator.candles.count, 3)
        XCTAssertEqual(aggregator.candles.first?.open, Decimal(102))
        XCTAssertEqual(aggregator.candles.last?.close, Decimal(104))
    }
}
