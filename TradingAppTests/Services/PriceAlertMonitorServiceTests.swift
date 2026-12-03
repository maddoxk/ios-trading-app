import XCTest
import RxSwift
@testable import TradingApp

private final class SpyAlertNotifier: AlertNotificationDelivering {
    var delivered: [(title: String, body: String)] = []
    func requestAuthorizationIfNeeded() {}
    func deliverNotification(title: String, body: String, identifier: String) {
        delivered.append((title, body))
    }
}

final class PriceAlertMonitorServiceTests: XCTestCase {

    func testPriceAlertTriggersOnceWhenPriceCrossesTarget() {
        let simulator = FakeMarketSimulator()
        let alert = PriceAlertRecord(
            id: UUID(),
            symbol: "AAPL",
            targetPrice: Decimal(185),
            direction: .above,
            isActive: true,
            createdAt: Date(),
            triggeredAt: nil
        )
        let repository = FakePortfolioRepository(priceAlerts: [alert])
        let notifier = SpyAlertNotifier()
        let monitor = PriceAlertMonitorService(
            marketSimulator: simulator,
            repository: repository,
            notificationDeliverer: notifier
        )

        let triggerExp = expectation(description: "Price alert triggered")
        let disposeBag = DisposeBag()
        var triggered: TriggeredPriceAlert?
        monitor.triggeredAlerts
            .subscribe(onNext: { event in
                triggered = event
                triggerExp.fulfill()
            })
            .disposed(by: disposeBag)

        monitor.start()

        // Below target (180 < 185) -> does not trigger
        simulator.emitQuote(symbol: "AAPL", price: Decimal(182))
        XCTAssertTrue(repository.triggeredAlertIds.isEmpty)

        // Crosses target (186 >= 185) -> triggers once
        simulator.emitQuote(symbol: "AAPL", price: Decimal(186))
        wait(for: [triggerExp], timeout: 2.0)

        XCTAssertEqual(triggered?.alert.id, alert.id)
        XCTAssertEqual(triggered?.triggeredPrice, Decimal(186))
        XCTAssertEqual(repository.triggeredAlertIds, [alert.id])
        XCTAssertEqual(notifier.delivered.count, 1)

        // Subsequent price tick must not retrigger deactivated alert
        simulator.emitQuote(symbol: "AAPL", price: Decimal(190))
        XCTAssertEqual(repository.triggeredAlertIds.count, 1)
        monitor.stop()
    }

    func testBelowDirectionPredicate() {
        let alert = PriceAlertRecord(
            id: UUID(),
            symbol: "MSFT",
            targetPrice: Decimal(390),
            direction: .below,
            isActive: true,
            createdAt: Date(),
            triggeredAt: nil
        )
        XCTAssertFalse(PriceAlertMonitorService.shouldTrigger(alert: alert, marketPrice: Decimal(391)))
        XCTAssertTrue(PriceAlertMonitorService.shouldTrigger(alert: alert, marketPrice: Decimal(390)))
        XCTAssertTrue(PriceAlertMonitorService.shouldTrigger(alert: alert, marketPrice: Decimal(385)))
    }
}
