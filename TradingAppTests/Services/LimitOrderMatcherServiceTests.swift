import XCTest
import RxSwift
@testable import TradingApp

private final class SpyNotificationDeliverer: AlertNotificationDelivering {
    var delivered: [(title: String, body: String, identifier: String)] = []
    var didRequestAuth = false

    func requestAuthorizationIfNeeded() {
        didRequestAuth = true
    }

    func deliverNotification(title: String, body: String, identifier: String) {
        delivered.append((title, body, identifier))
    }
}

final class LimitOrderMatcherServiceTests: XCTestCase {

    func testBuyLimitOrderFillsAutomaticallyWhenPriceDropsAtOrBelowLimit() {
        let simulator = FakeMarketSimulator()
        let pendingOrder = LimitOrderRecord(
            id: UUID(),
            symbol: "AAPL",
            side: .buy,
            shares: Decimal(3),
            limitPrice: Decimal(175),
            status: .pending,
            createdAt: Date(),
            filledAt: nil
        )
        let repository = FakePortfolioRepository(limitOrders: [pendingOrder])
        let notifications = SpyNotificationDeliverer()
        let matcher = LimitOrderMatcherService(
            marketSimulator: simulator,
            repository: repository,
            notificationDeliverer: notifications
        )

        let filledExp = expectation(description: "Limit order filled")
        let disposeBag = DisposeBag()
        var filledOrder: OrderRecord?
        matcher.filledOrders
            .subscribe(onNext: { order in
                filledOrder = order
                filledExp.fulfill()
            })
            .disposed(by: disposeBag)

        matcher.start()

        // Price above limit (180 > 175) -> should not fill
        simulator.emitQuote(symbol: "AAPL", price: Decimal(178))
        XCTAssertTrue(repository.filledLimitOrderCalls.isEmpty)

        // Price crosses limit (174 <= 175) -> should fill
        simulator.emitQuote(symbol: "AAPL", price: Decimal(174))
        wait(for: [filledExp], timeout: 2.0)

        XCTAssertEqual(filledOrder?.symbol, "AAPL")
        XCTAssertEqual(filledOrder?.price, Decimal(174))
        XCTAssertEqual(repository.filledLimitOrderCalls.count, 1)
        XCTAssertEqual(notifications.delivered.count, 1)
        matcher.stop()
    }

    func testSellLimitMatchesAtOrAboveLimitPrice() {
        let sellOrder = LimitOrderRecord(
            id: UUID(),
            symbol: "AAPL",
            side: .sell,
            shares: Decimal(2),
            limitPrice: Decimal(190),
            status: .pending,
            createdAt: Date(),
            filledAt: nil
        )
        XCTAssertFalse(LimitOrderMatcherService.shouldFill(order: sellOrder, marketPrice: Decimal(189)))
        XCTAssertTrue(LimitOrderMatcherService.shouldFill(order: sellOrder, marketPrice: Decimal(190)))
        XCTAssertTrue(LimitOrderMatcherService.shouldFill(order: sellOrder, marketPrice: Decimal(195)))
    }
}
