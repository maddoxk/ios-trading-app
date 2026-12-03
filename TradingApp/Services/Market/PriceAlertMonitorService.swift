import Foundation
import RxRelay
import RxSwift
import UserNotifications

protocol AlertNotificationDelivering: AnyObject {
    func requestAuthorizationIfNeeded()
    func deliverNotification(title: String, body: String, identifier: String)
}

final class UserNotificationDeliverer: AlertNotificationDelivering {
    private var didRequestAuth = false

    func requestAuthorizationIfNeeded() {
        guard !didRequestAuth else { return }
        didRequestAuth = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func deliverNotification(title: String, body: String, identifier: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

struct TriggeredPriceAlert: Equatable, Sendable {
    let alert: PriceAlertRecord
    let triggeredPrice: Decimal
}

protocol PriceAlertMonitorProtocol: AnyObject {
    var triggeredAlerts: Observable<TriggeredPriceAlert> { get }
    func start()
    func stop()
}

/// RxSwift reactive monitor that watches `MarketSimulator.prices` against active `PriceAlert`s
/// and triggers local notifications + in-app events when targets are crossed.
final class PriceAlertMonitorService: PriceAlertMonitorProtocol {

    private let marketSimulator: MarketSimulatorProtocol
    private let repository: PortfolioRepositoryProtocol
    private let notificationDeliverer: AlertNotificationDelivering

    private let triggeredAlertsRelay = PublishRelay<TriggeredPriceAlert>()
    private var disposeBag: DisposeBag?
    private let lock = NSLock()
    private var inFlightAlertIds: Set<UUID> = []

    var triggeredAlerts: Observable<TriggeredPriceAlert> {
        triggeredAlertsRelay.asObservable()
    }

    init(
        marketSimulator: MarketSimulatorProtocol,
        repository: PortfolioRepositoryProtocol,
        notificationDeliverer: AlertNotificationDelivering = UserNotificationDeliverer()
    ) {
        self.marketSimulator = marketSimulator
        self.repository = repository
        self.notificationDeliverer = notificationDeliverer
    }

    func start() {
        guard disposeBag == nil else { return }
        let bag = DisposeBag()
        self.disposeBag = bag

        Observable.combineLatest(marketSimulator.prices, repository.priceAlerts)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] quotesMap, alerts in
                self?.evaluate(quotesMap: quotesMap, alerts: alerts)
            })
            .disposed(by: bag)
    }

    func stop() {
        disposeBag = nil
        lock.lock()
        inFlightAlertIds.removeAll()
        lock.unlock()
    }

    static func shouldTrigger(alert: PriceAlertRecord, marketPrice: Decimal) -> Bool {
        guard alert.isActive else { return false }
        switch alert.direction {
        case .above:
            return marketPrice >= alert.targetPrice
        case .below:
            return marketPrice <= alert.targetPrice
        }
    }

    private func evaluate(quotesMap: [Ticker: Quote], alerts: [PriceAlertRecord]) {
        var quotesBySymbol: [String: Quote] = [:]
        for (ticker, quote) in quotesMap {
            quotesBySymbol[ticker.symbol] = quote
        }

        for alert in alerts where alert.isActive {
            guard let quote = quotesBySymbol[alert.symbol],
                  Self.shouldTrigger(alert: alert, marketPrice: quote.price) else {
                continue
            }

            lock.lock()
            let inserted = inFlightAlertIds.insert(alert.id).inserted
            lock.unlock()
            guard inserted else { continue }

            repository.markPriceAlertTriggered(id: alert.id, triggeredAt: quote.timestamp)
            let title = "\(alert.symbol) Price Alert"
            let body = "\(alert.symbol) reached \(Formatters.currency(quote.price)) (\(alert.direction.label.lowercased()) \(Formatters.currency(alert.targetPrice)))."
            notificationDeliverer.deliverNotification(
                title: title,
                body: body,
                identifier: "price-alert-\(alert.id.uuidString)"
            )
            triggeredAlertsRelay.accept(TriggeredPriceAlert(alert: alert, triggeredPrice: quote.price))

            lock.lock()
            inFlightAlertIds.remove(alert.id)
            lock.unlock()
        }
    }
}
