import XCTest
import RxSwift
import RxBlocking
@testable import TradingApp

final class MarketSimulatorTests: XCTestCase {

    func testSameSeedProducesIdenticalPricesAcrossTicks() {
        let refDate = Date(timeIntervalSince1970: 1_700_000_000)
        let simA = MarketSimulator(seed: 777, referenceDate: refDate)
        let simB = MarketSimulator(seed: 777, referenceDate: refDate)

        for i in 1...25 {
            let t = refDate.addingTimeInterval(Double(i) * 0.5)
            simA.step(at: t)
            simB.step(at: t)
        }

        for ticker in simA.allTickers {
            XCTAssertEqual(
                simA.currentQuote(for: ticker.symbol)?.price,
                simB.currentQuote(for: ticker.symbol)?.price
            )
        }
    }

    func testPricesRemainStrictlyPositiveAndCandlesSatisfyOHLCInvariants() throws {
        let refDate = Date(timeIntervalSince1970: 1_700_000_000)
        let simulator = MarketSimulator(seed: 12_345, referenceDate: refDate)

        for i in 1...40 {
            simulator.step(at: refDate.addingTimeInterval(Double(i) * 0.5))
        }

        for ticker in simulator.allTickers {
            let quote = try XCTUnwrap(simulator.currentQuote(for: ticker.symbol))
            XCTAssertGreaterThan(quote.price, Decimal.zero)

            for range in ChartRange.allCases {
                let candles = try simulator.candles(for: ticker, range: range).toBlocking().first() ?? []
                XCTAssertFalse(candles.isEmpty, "Expected historical candles for \(ticker.symbol) \(range.rawValue)")
                for candle in candles {
                    XCTAssertGreaterThan(candle.low, Decimal.zero)
                    XCTAssertLessThanOrEqual(candle.low, candle.open)
                    XCTAssertLessThanOrEqual(candle.low, candle.close)
                    XCTAssertGreaterThanOrEqual(candle.high, candle.open)
                    XCTAssertGreaterThanOrEqual(candle.high, candle.close)
                }
            }
        }
    }

    func testQuoteStreamEmitsUpdates() throws {
        let refDate = Date(timeIntervalSince1970: 1_700_000_000)
        let simulator = MarketSimulator(seed: 999, referenceDate: refDate)
        let apple = try XCTUnwrap(simulator.ticker(for: "AAPL"))

        let disposeBag = DisposeBag()
        var received: [Quote] = []
        simulator.quote(for: apple)
            .subscribe(onNext: { received.append($0) })
            .disposed(by: disposeBag)

        simulator.step(at: refDate.addingTimeInterval(0.5))
        simulator.step(at: refDate.addingTimeInterval(1.0))

        XCTAssertGreaterThanOrEqual(received.count, 1)
    }

    func testResetDayAlignsOpenPriceToCurrentPrice() {
        let refDate = Date(timeIntervalSince1970: 1_700_000_000)
        let simulator = MarketSimulator(seed: 555, referenceDate: refDate)
        simulator.step(at: refDate.addingTimeInterval(0.5))
        simulator.resetDay()

        let expectation = expectation(description: "Reset day")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1.0)

        for ticker in simulator.allTickers {
            if let quote = simulator.currentQuote(for: ticker.symbol) {
                XCTAssertEqual(quote.openPrice, quote.price)
                XCTAssertEqual(quote.change, Decimal.zero)
            }
        }
    }

    // MARK: - Trading day

    func testDayStartsAtTheReferenceDateAndTicksKeepIt() throws {
        let refDate = Date(timeIntervalSince1970: 1_700_000_000)
        let simulator = MarketSimulator(seed: 555, referenceDate: refDate)
        XCTAssertEqual(simulator.dayStartedAt, refDate)

        simulator.step(at: refDate.addingTimeInterval(0.5))
        let day = try XCTUnwrap(simulator.marketDay.toBlocking().first())
        XCTAssertEqual(day.startedAt, refDate, "A tick doesn't start a new day")
        XCTAssertEqual(simulator.dayStartedAt, refDate)
        for ticker in simulator.allTickers {
            XCTAssertEqual(day.quotes[ticker], simulator.currentQuote(for: ticker.symbol), "Same quotes as `prices`")
        }
    }

    func testResetDayStartsANewDayInTheSameEmissionAsTheNewOpens() throws {
        let refDate = Date(timeIntervalSince1970: 1_700_000_000)
        let resetDate = refDate.addingTimeInterval(3_600)
        let simulator = MarketSimulator(seed: 555, referenceDate: refDate, now: { resetDate })
        simulator.step(at: refDate.addingTimeInterval(0.5))

        let disposeBag = DisposeBag()
        var days: [MarketDay] = []
        let reset = expectation(description: "New day emitted")
        reset.assertForOverFulfill = false
        simulator.marketDay
            .subscribe(onNext: { day in
                days.append(day)
                if day.startedAt == resetDate { reset.fulfill() }
            })
            .disposed(by: disposeBag)

        simulator.resetDay()
        wait(for: [reset], timeout: 1.0)
        // Later ticks keep the new day.
        simulator.step(at: resetDate.addingTimeInterval(0.5))

        XCTAssertEqual(simulator.dayStartedAt, resetDate)
        for day in days {
            let opensAreReset = simulator.allTickers.allSatisfy { ticker in
                day.quotes[ticker].map { $0.openPrice == $0.price } ?? false
            }
            if day.startedAt == refDate {
                XCTAssertFalse(opensAreReset, "An old day never carries the new opens")
            }
        }
        let resetEmission = try XCTUnwrap(days.first { $0.startedAt == resetDate })
        for ticker in simulator.allTickers {
            let quote = try XCTUnwrap(resetEmission.quotes[ticker])
            XCTAssertEqual(quote.openPrice, quote.price, "The new day's opens arrive with its start")
        }
        XCTAssertEqual(days.last?.startedAt, resetDate)
    }
}
