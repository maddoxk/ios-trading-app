import Foundation
import RxCocoa
import RxRelay
import RxSwift

final class TradePresenter: TradePresenterProtocol {

    weak var view: TradeViewProtocol?
    private let symbol: String
    private let side: TradeSide
    private let interactor: TradeInteractorProtocol
    private let router: TradeRouterProtocol
    private let disposeBag = DisposeBag()

    private let orderTypeRelay = BehaviorRelay<OrderType>(value: .market)
    private let activeFieldRelay = BehaviorRelay<TradeInputField>(value: .shares)
    private let quantityStringRelay = BehaviorRelay<String>(value: "0")
    private let limitPriceStringRelay = BehaviorRelay<String>(value: "")
    private let fillSummaryRelay = BehaviorRelay<TradeFillSummary?>(value: nil)
    private let submissionErrorRelay = BehaviorRelay<String?>(value: nil)
    private let isSubmittingRelay = BehaviorRelay<Bool>(value: false)

    private var latestQuote: Quote?
    private var latestCash: Decimal?

    init(
        symbol: String,
        side: TradeSide,
        interactor: TradeInteractorProtocol,
        router: TradeRouterProtocol
    ) {
        self.symbol = symbol
        self.side = side
        self.interactor = interactor
        self.router = router
    }

    lazy var viewModelDriver: Driver<TradeViewModel> = {
        Observable.combineLatest(
            interactor.quote,
            interactor.account,
            interactor.position,
            orderTypeRelay.asObservable(),
            activeFieldRelay.asObservable(),
            quantityStringRelay.asObservable(),
            limitPriceStringRelay.asObservable()
        )
        // Market ticks arrive on the simulator's queue. Hop to main before caching, because
        // taps (confirm, order type, info) read these caches on main. `MainScheduler` runs
        // inline when already on main, so this adds no latency for UI-driven emissions.
        .observe(on: MainScheduler.instance)
        .do(onNext: { [weak self] quote, account, _, _, _, _, _ in
            self?.latestQuote = quote
            self?.latestCash = account.cash
        })
        .map { [weak self] quote, account, position, orderType, activeField, rawQty, rawLimit -> TradeViewModel in
            guard let self else {
                return TradeViewModel(
                    symbol: "",
                    companyName: "",
                    side: .buy,
                    orderType: .market,
                    activeField: .shares,
                    orderTypeText: "Market Order",
                    livePriceText: "$0.00",
                    quantityText: "0",
                    limitPriceText: "0",
                    estimatedTotalText: "$0.00",
                    balanceLabelText: "",
                    validationMessage: nil,
                    canSubmit: false,
                    confirmTitle: ""
                )
            }
            let shares = Decimal(string: rawQty) ?? .zero
            let limitDecimal = Decimal(string: rawLimit) ?? .zero
            let effectivePrice = orderType == .market ? quote.price : limitDecimal
            let estimated = PortfolioMath.estimatedOrderTotal(shares: shares, price: effectivePrice)
            let owned = position?.shares ?? .zero

            let validationError: String?
            if orderType == .limit && !rawLimit.isEmpty && limitDecimal <= .zero {
                validationError = TradeError.invalidPrice.localizedDescription
            } else if shares == .zero {
                validationError = nil
            } else if orderType == .limit && limitDecimal <= .zero {
                validationError = TradeError.invalidPrice.localizedDescription
            } else {
                let request = TradeRequest(
                    symbol: self.symbol,
                    side: self.side,
                    shares: shares,
                    price: effectivePrice
                )
                validationError = PortfolioMath.validateTrade(
                    request: request,
                    availableCash: account.cash,
                    ownedShares: owned
                )?.localizedDescription
            }

            let balanceText: String
            switch self.side {
            case .buy:
                balanceText = "Buying power \(Formatters.currency(account.cash))"
            case .sell:
                balanceText = "Owned \(Formatters.sharesLabel(owned))"
            }

            let verb = self.side == .buy ? "Buy" : "Sell"
            let confirmTitle = orderType == .market
                ? "Hold to \(verb) \(self.symbol)"
                : "Hold to Place Limit \(verb)"

            return TradeViewModel(
                symbol: self.symbol,
                companyName: quote.ticker.name,
                side: self.side,
                orderType: orderType,
                activeField: activeField,
                orderTypeText: orderType == .market ? "Market Order" : "Limit Order",
                livePriceText: Formatters.currency(quote.price),
                quantityText: rawQty,
                limitPriceText: rawLimit.isEmpty ? "0" : rawLimit,
                estimatedTotalText: Formatters.currency(estimated),
                balanceLabelText: balanceText,
                validationMessage: validationError,
                canSubmit: shares > .zero && effectivePrice > .zero && validationError == nil,
                confirmTitle: confirmTitle
            )
        }
        .asDriver(onErrorDriveWith: .empty())
    }()

    var fillSummaryDriver: Driver<TradeFillSummary?> {
        fillSummaryRelay.asDriver()
    }

    var submissionErrorDriver: Driver<String?> {
        submissionErrorRelay.asDriver()
    }

    var isSubmittingDriver: Driver<Bool> {
        isSubmittingRelay.asDriver()
    }

    func selectOrderType(_ type: OrderType) {
        orderTypeRelay.accept(type)
        submissionErrorRelay.accept(nil)
        if type == .market {
            activeFieldRelay.accept(.shares)
        } else if limitPriceStringRelay.value.isEmpty, let price = latestQuote?.price {
            limitPriceStringRelay.accept(String(format: "%.2f", price.doubleValue))
        }
    }

    func selectInputField(_ field: TradeInputField) {
        guard orderTypeRelay.value == .limit || field == .shares else { return }
        activeFieldRelay.accept(field)
        // Tapping a field selects its contents: the next digit replaces, backspace edits.
        replaceOnNextEntry = true
    }

    /// Set when a field is focused or prefilled so the next keystroke starts a fresh value.
    private var replaceOnNextEntry = false

    func handleKeypad(_ input: KeypadInput) {
        submissionErrorRelay.accept(nil)
        let editingLimit = orderTypeRelay.value == .limit && activeFieldRelay.value == .limitPrice
        let targetRelay = editingLimit ? limitPriceStringRelay : quantityStringRelay

        var buffer = KeypadEntryBuffer(
            text: targetRelay.value,
            maxDecimals: editingLimit ? 2 : 4,
            maxLength: 9,
            replacesOnNextEntry: replaceOnNextEntry
        )
        replaceOnNextEntry = false
        guard buffer.apply(input) else { return }
        targetRelay.accept(buffer.text)
    }

    func confirmOrder() {
        guard !isSubmittingRelay.value,
              let quote = latestQuote,
              let shares = Decimal(string: quantityStringRelay.value),
              shares > .zero else { return }

        isSubmittingRelay.accept(true)
        submissionErrorRelay.accept(nil)

        switch orderTypeRelay.value {
        case .market:
            interactor.submitOrder(side: side, shares: shares, price: quote.price)
                .observe(on: MainScheduler.instance)
                .subscribe(
                    onSuccess: { [weak self] order in
                        guard let self else { return }
                        self.isSubmittingRelay.accept(false)
                        let actionVerb = order.side == .buy ? "Bought" : "Sold"
                        let total = PortfolioMath.estimatedOrderTotal(shares: order.shares, price: order.price)
                        self.fillSummaryRelay.accept(TradeFillSummary(
                            title: "Order Filled",
                            detail: "\(actionVerb) \(Formatters.sharesLabel(order.shares)) of \(order.symbol) at \(Formatters.currency(order.price))",
                            totalText: "Total \(Formatters.currency(total))"
                        ))
                    },
                    onFailure: { [weak self] error in
                        self?.isSubmittingRelay.accept(false)
                        self?.submissionErrorRelay.accept(error.localizedDescription)
                    }
                )
                .disposed(by: disposeBag)

        case .limit:
            guard let limitPrice = Decimal(string: limitPriceStringRelay.value),
                  limitPrice > .zero else {
                isSubmittingRelay.accept(false)
                submissionErrorRelay.accept(TradeError.invalidPrice.localizedDescription)
                return
            }

            interactor.submitLimitOrder(side: side, shares: shares, limitPrice: limitPrice)
                .observe(on: MainScheduler.instance)
                .subscribe(
                    onSuccess: { [weak self] limitOrder in
                        guard let self else { return }
                        self.isSubmittingRelay.accept(false)
                        let actionVerb = limitOrder.side == .buy ? "Buy" : "Sell"
                        let comparator = limitOrder.side == .buy ? "or lower" : "or higher"
                        let total = PortfolioMath.estimatedOrderTotal(
                            shares: limitOrder.shares,
                            price: limitOrder.limitPrice
                        )
                        self.fillSummaryRelay.accept(TradeFillSummary(
                            title: "Limit Order Placed",
                            detail: "\(actionVerb) \(Formatters.sharesLabel(limitOrder.shares)) of \(limitOrder.symbol) at \(Formatters.currency(limitOrder.limitPrice)) \(comparator)",
                            totalText: "Reserved \(Formatters.currency(total))"
                        ))
                    },
                    onFailure: { [weak self] error in
                        self?.isSubmittingRelay.accept(false)
                        self?.submissionErrorRelay.accept(error.localizedDescription)
                    }
                )
                .disposed(by: disposeBag)
        }
    }

    func didTapInfo(_ key: GlossaryKey) {
        router.presentGlossary(key, context: glossaryContext())
    }

    /// Live numbers for the explainer examples. The limit price is only included for limit
    /// orders so a market-order example never quotes a stale limit.
    private func glossaryContext() -> GlossaryExampleContext {
        let shares = Decimal(string: quantityStringRelay.value) ?? .zero
        let limit = Decimal(string: limitPriceStringRelay.value) ?? .zero
        let isLimit = orderTypeRelay.value == .limit
        return GlossaryExampleContext(
            symbol: symbol,
            side: side,
            cash: latestCash,
            shares: shares > .zero ? shares : nil,
            lastPrice: latestQuote?.price,
            limitPrice: isLimit && limit > .zero ? limit : nil
        )
    }

    func dismiss() {
        router.dismiss()
    }
}
