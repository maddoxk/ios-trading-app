import Foundation
import RxRelay
import RxSwift

protocol LimitOrderMatcherProtocol: AnyObject {
    var filledOrders: Observable<OrderRecord> { get }
    func start()
    func stop()
}

/// RxSwift reactive order matcher that watches `MarketSimulator.prices` and pending `LimitOrder`s,
/// atomically filling orders when market price crosses the user's limit price.
final class LimitOrderMatcherService: LimitOrderMatcherProtocol {

    private let marketSimulator: MarketSimulatorProtocol
    private let repository: PortfolioRepositoryProtocol
    private let notificationDeliverer: AlertNotificationDelivering

    private let filledOrdersRelay = PublishRelay<OrderRecord>()
    private var disposeBag: DisposeBag?
    private let lock = NSLock()
    private var inFlightOrderIds: Set<UUID> = []

    var filledOrders: Observable<OrderRecord> {
        filledOrdersRelay.asObservable()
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

        Observable.combineLatest(marketSimulator.prices, repository.limitOrders)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] quotesMap, limitOrders in
                self?.evaluate(quotesMap: quotesMap, limitOrders: limitOrders, bag: bag)
            })
            .disposed(by: bag)
    }

    func stop() {
        disposeBag = nil
        lock.lock()
        inFlightOrderIds.removeAll()
        lock.unlock()
    }

    static func shouldFill(order: LimitOrderRecord, marketPrice: Decimal) -> Bool {
        guard order.status == .pending else { return false }
        switch order.side {
        case .buy:
            return marketPrice <= order.limitPrice
        case .sell:
            return marketPrice >= order.limitPrice
        }
    }

    private func evaluate(
        quotesMap: [Ticker: Quote],
        limitOrders: [LimitOrderRecord],
        bag: DisposeBag
    ) {
        var quotesBySymbol: [String: Quote] = [:]
        for (ticker, quote) in quotesMap {
            quotesBySymbol[ticker.symbol] = quote
        }

        for order in limitOrders where order.status == .pending {
            guard let quote = quotesBySymbol[order.symbol],
                  Self.shouldFill(order: order, marketPrice: quote.price) else {
                continue
            }

            lock.lock()
            let inserted = inFlightOrderIds.insert(order.id).inserted
            lock.unlock()
            guard inserted else { continue }

            repository.fillLimitOrder(id: order.id, fillPrice: quote.price)
                .observe(on: MainScheduler.instance)
                .subscribe(
                    onSuccess: { [weak self] filledOrder in
                        guard let self else { return }
                        self.lock.lock()
                        self.inFlightOrderIds.remove(order.id)
                        self.lock.unlock()

                        self.filledOrdersRelay.accept(filledOrder)
                        let verb = filledOrder.side == .buy ? "Bought" : "Sold"
                        self.notificationDeliverer.deliverNotification(
                            title: "Limit Order Filled",
                            body: "\(verb) \(Formatters.sharesLabel(filledOrder.shares)) of \(filledOrder.symbol) at \(Formatters.currency(filledOrder.price)).",
                            identifier: "limit-fill-\(filledOrder.id.uuidString)"
                        )
                    },
                    onFailure: { [weak self] error in
                        guard let self else { return }
                        self.lock.lock()
                        self.inFlightOrderIds.remove(order.id)
                        self.lock.unlock()

                        if case TradeError.insufficientBuyingPower = error {
                            _ = self.repository.cancelLimitOrder(id: order.id).subscribe()
                        } else if case TradeError.insufficientShares = error {
                            _ = self.repository.cancelLimitOrder(id: order.id).subscribe()
                        }
                    }
                )
                .disposed(by: bag)
        }
    }
}
