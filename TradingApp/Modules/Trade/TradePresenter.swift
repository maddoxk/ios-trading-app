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
    private let entryModeRelay = BehaviorRelay<TradeEntryMode>(value: .shares)
    private let quantityStringRelay = BehaviorRelay<String>(value: "0")
    /// Dollars typed in Amount mode. Kept apart from the share buffer so switching modes can
    /// never read dollars as shares.
    private let amountStringRelay = BehaviorRelay<String>(value: "0")
    private let limitPriceStringRelay = BehaviorRelay<String>(value: "")
    private let fillSummaryRelay = BehaviorRelay<TradeFillSummary?>(value: nil)
    private let submissionErrorRelay = BehaviorRelay<String?>(value: nil)
    private let isSubmittingRelay = BehaviorRelay<Bool>(value: false)

    private var latestQuote: Quote?
    private var latestCash: Decimal?
    private var latestOwnedShares: Decimal = .zero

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

    /// Everything the user has entered on the form.
    private struct FormInput {
        let orderType: OrderType
        let activeField: TradeInputField
        let entryMode: TradeEntryMode
        let rawQty: String
        let rawAmount: String
        let rawLimit: String

        var isAmountOrder: Bool { orderType == .market && entryMode == .amount }
    }

    private var formInput: Observable<FormInput> {
        Observable.combineLatest(
            orderTypeRelay.asObservable(),
            activeFieldRelay.asObservable(),
            entryModeRelay.asObservable(),
            quantityStringRelay.asObservable(),
            amountStringRelay.asObservable(),
            limitPriceStringRelay.asObservable()
        ) { FormInput(orderType: $0, activeField: $1, entryMode: $2, rawQty: $3, rawAmount: $4, rawLimit: $5) }
    }

    lazy var viewModelDriver: Driver<TradeViewModel> = {
        Observable.combineLatest(
            interactor.quote,
            interactor.account,
            interactor.position,
            formInput
        )
        // Market ticks arrive on the simulator's queue. Convert to a Driver first, which delivers
        // on main via `SharingScheduler`, then cache: taps (confirm, order type, info, sell all)
        // read these caches on main. The view model mapping below also runs on the Driver, so the
        // live amount estimate rides on the same quote stream with no extra timer.
        .asDriver(onErrorDriveWith: .empty())
        .do(onNext: { [weak self] quote, account, position, _ in
            self?.latestQuote = quote
            self?.latestCash = account.cash
            self?.latestOwnedShares = position?.shares ?? .zero
        })
        .compactMap { [weak self] quote, account, position, form -> TradeViewModel? in
            self?.makeViewModel(quote: quote, account: account, position: position, form: form)
        }
        // Ticks that don't change anything on screen (or repeated field taps) skip a redraw.
        .distinctUntilChanged()
    }()

    private func makeViewModel(
        quote: Quote,
        account: AccountSummary,
        position: PositionRecord?,
        form: FormInput
    ) -> TradeViewModel {
        let owned = position?.shares ?? .zero
        let limitDecimal = Decimal(string: form.rawLimit) ?? .zero
        let effectivePrice = form.orderType == .market ? quote.price : limitDecimal

        let estimated: Decimal
        let validationError: String?
        let canSubmit: Bool
        var amountOrder: TradeAmountOrder?

        if form.isAmountOrder {
            let order = TradeAmountOrder.evaluate(
                amount: Decimal(string: form.rawAmount) ?? .zero,
                price: quote.price,
                side: side,
                availableCash: account.cash,
                ownedShares: owned
            )
            amountOrder = order
            estimated = order.total
            validationError = order.issue.map { TradeAmountOrder.message(for: $0, symbol: symbol, side: side) }
            canSubmit = order.canSubmit
        } else {
            let shares = Decimal(string: form.rawQty) ?? .zero
            estimated = PortfolioMath.estimatedOrderTotal(shares: shares, price: effectivePrice)
            if form.orderType == .limit && !form.rawLimit.isEmpty && limitDecimal <= .zero {
                validationError = TradeError.invalidPrice.localizedDescription
            } else if shares == .zero {
                validationError = nil
            } else if form.orderType == .limit && limitDecimal <= .zero {
                validationError = TradeError.invalidPrice.localizedDescription
            } else {
                let request = TradeRequest(symbol: symbol, side: side, shares: shares, price: effectivePrice)
                validationError = PortfolioMath.validateTrade(
                    request: request,
                    availableCash: account.cash,
                    ownedShares: owned
                )?.localizedDescription
            }
            canSubmit = shares > .zero && effectivePrice > .zero && validationError == nil
        }

        let balanceText: String
        switch side {
        case .buy:
            balanceText = "Buying power \(Formatters.currency(account.cash))"
        case .sell where form.isAmountOrder:
            let value = PortfolioMath.positionMarketValue(shares: owned, currentPrice: quote.price)
            balanceText = "Your \(symbol) is worth \(Formatters.currency(value))"
        case .sell:
            balanceText = "Owned \(Formatters.sharesLabel(owned))"
        }

        let verb = side == .buy ? "Buy" : "Sell"
        let confirmTitle = form.orderType == .market
            ? "Hold to \(verb) \(symbol)"
            : "Hold to Place Limit \(verb)"
        let showsSellAll = side == .sell && form.orderType == .market && owned > .zero

        return TradeViewModel(
            symbol: symbol,
            companyName: quote.ticker.name,
            side: side,
            orderType: form.orderType,
            activeField: form.activeField,
            entryMode: form.entryMode,
            showsEntryModeControl: form.orderType == .market,
            entryModeNote: form.orderType == .limit ? "Limit orders use shares." : nil,
            orderTypeText: form.orderType == .market ? "Market Order" : "Limit Order",
            livePriceText: Formatters.currency(quote.price),
            quantityCaption: form.isAmountOrder ? "Amount" : "Shares",
            quantityText: form.isAmountOrder ? "$\(form.rawAmount)" : form.rawQty,
            quantityAccessibilityLabel: amountOrder.map { Formatters.spokenCurrency($0.amount) },
            estimateText: amountOrder.map { "≈ \(Formatters.sharesLabel($0.shares)) at \(Formatters.currency($0.price))" },
            estimateAccessibilityLabel: amountOrder.map {
                "About \(Formatters.sharesLabel($0.shares)) at \(Formatters.spokenCurrency($0.price))"
            },
            estimateNote: amountOrder.map { _ in
                let bound = side == .buy ? "spend" : "sell"
                return "Rounded down so you never \(bound) more than your amount. The final count uses the price when you confirm."
            },
            showsSellAll: showsSellAll,
            sellAllAccessibilityHint: showsSellAll ? "Fills in all \(Formatters.sharesLabel(owned)) you own." : nil,
            limitPriceText: form.rawLimit.isEmpty ? "0" : form.rawLimit,
            estimatedTotalText: Formatters.currency(estimated),
            balanceLabelText: balanceText,
            validationMessage: validationError,
            canSubmit: canSubmit,
            confirmTitle: confirmTitle
        )
    }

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
        } else {
            // Limit orders are share-only: leave Amount mode before prefilling the limit price.
            setEntryMode(.shares)
            if limitPriceStringRelay.value.isEmpty, let price = latestQuote?.price {
                limitPriceStringRelay.accept(String(format: "%.2f", price.doubleValue))
            }
        }
    }

    func selectInputField(_ field: TradeInputField) {
        guard orderTypeRelay.value == .limit || field == .shares else { return }
        activeFieldRelay.accept(field)
        // Tapping a field selects its contents: the next digit replaces, backspace edits.
        replaceOnNextEntry = true
    }

    func selectEntryMode(_ mode: TradeEntryMode) {
        guard orderTypeRelay.value == .market else { return }
        submissionErrorRelay.accept(nil)
        setEntryMode(mode)
    }

    func sellAll() {
        guard side == .sell, orderTypeRelay.value == .market, latestOwnedShares > .zero else { return }
        submissionErrorRelay.accept(nil)
        setEntryMode(.shares)
        quantityStringRelay.accept("\(latestOwnedShares)")
        // Like a prefilled field: typing starts a fresh count, backspace edits this one.
        replaceOnNextEntry = true
    }

    /// Changing mode clears both buffers, so a value typed as dollars is never read as shares
    /// (or the other way round). Selecting the current mode keeps what's typed.
    private func setEntryMode(_ mode: TradeEntryMode) {
        guard entryModeRelay.value != mode else { return }
        replaceOnNextEntry = false
        // Clear the incoming buffer before switching and the outgoing one after, so no
        // intermediate view model shows a stale value in the new mode.
        let (incoming, outgoing) = mode == .amount
            ? (amountStringRelay, quantityStringRelay)
            : (quantityStringRelay, amountStringRelay)
        incoming.accept("0")
        entryModeRelay.accept(mode)
        outgoing.accept("0")
    }

    /// Set when a field is focused or prefilled so the next keystroke starts a fresh value.
    private var replaceOnNextEntry = false

    func handleKeypad(_ input: KeypadInput) {
        submissionErrorRelay.accept(nil)
        let isLimit = orderTypeRelay.value == .limit
        let editingLimit = isLimit && activeFieldRelay.value == .limitPrice
        let editingAmount = !isLimit && entryModeRelay.value == .amount
        let targetRelay = editingLimit ? limitPriceStringRelay : (editingAmount ? amountStringRelay : quantityStringRelay)

        var buffer = KeypadEntryBuffer(
            text: targetRelay.value,
            // Dollars (limit price, amount) take cents; shares go to 4 decimal places.
            maxDecimals: editingLimit || editingAmount ? 2 : 4,
            maxLength: 9,
            replacesOnNextEntry: replaceOnNextEntry
        )
        replaceOnNextEntry = false
        guard buffer.apply(input) else { return }
        targetRelay.accept(buffer.text)
    }

    func confirmOrder() {
        guard !isSubmittingRelay.value, let quote = latestQuote else { return }

        let shares: Decimal
        var requestedAmount: Decimal?
        if orderTypeRelay.value == .market && entryModeRelay.value == .amount {
            // Work the shares out again at the latest quote, the same price the order fills at,
            // so the cost can't go over the amount even if the price moved since the last redraw.
            let amount = Decimal(string: amountStringRelay.value) ?? .zero
            let order = TradeAmountOrder.evaluate(
                amount: amount,
                price: quote.price,
                side: side,
                availableCash: latestCash ?? .zero,
                ownedShares: latestOwnedShares
            )
            if let issue = order.issue {
                submissionErrorRelay.accept(TradeAmountOrder.message(for: issue, symbol: symbol, side: side))
                return
            }
            guard order.canSubmit else { return }
            shares = order.shares
            requestedAmount = amount
        } else {
            guard let typed = Decimal(string: quantityStringRelay.value), typed > .zero else { return }
            shares = typed
        }

        isSubmittingRelay.accept(true)
        submissionErrorRelay.accept(nil)

        switch orderTypeRelay.value {
        case .market:
            interactor.submitOrder(side: side, shares: shares, price: quote.price)
                // Main in the app; the mocked test scheduler under `SharingScheduler.mock`.
                .observe(on: SharingScheduler.make())
                .subscribe(
                    onSuccess: { [weak self] order in
                        guard let self else { return }
                        self.isSubmittingRelay.accept(false)
                        let actionVerb = order.side == .buy ? "Bought" : "Sold"
                        let total = PortfolioMath.estimatedOrderTotal(shares: order.shares, price: order.price)
                        self.fillSummaryRelay.accept(TradeFillSummary(
                            title: "Order Filled",
                            detail: "\(actionVerb) \(Formatters.sharesLabel(order.shares)) of \(order.symbol) at \(Formatters.currency(order.price))",
                            totalText: "Total \(Formatters.currency(total))",
                            note: requestedAmount.flatMap { Self.amountNote(requested: $0, total: total, side: order.side) }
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
                .observe(on: SharingScheduler.make())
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

    /// Explains why an amount order's real total differs from what was typed.
    private static func amountNote(requested: Decimal, total: Decimal, side: TradeSide) -> String? {
        guard total != requested else { return nil }
        let asked = Formatters.currency(requested)
        switch side {
        case .buy:
            return "You asked for \(asked); the leftover \(Formatters.currency(requested - total)) stays in your cash."
        case .sell:
            return "You asked for \(asked); shares round down, so you got \(Formatters.currency(total))."
        }
    }

    func didTapInfo(_ key: GlossaryKey) {
        router.presentGlossary(key, context: glossaryContext())
    }

    /// Live numbers for the explainer examples. The limit price is only included for limit
    /// orders so a market-order example never quotes a stale limit.
    private func glossaryContext() -> GlossaryExampleContext {
        let limit = Decimal(string: limitPriceStringRelay.value) ?? .zero
        let isLimit = orderTypeRelay.value == .limit
        let amount = Decimal(string: amountStringRelay.value) ?? .zero
        let isAmount = !isLimit && entryModeRelay.value == .amount
        // In Amount mode the share count is the rounded-down estimate at the latest quote.
        let shares = isAmount
            ? PortfolioMath.sharesForAmount(amount, price: latestQuote?.price ?? .zero)
            : Decimal(string: quantityStringRelay.value) ?? .zero
        return GlossaryExampleContext(
            symbol: symbol,
            side: side,
            cash: latestCash,
            shares: shares > .zero ? shares : nil,
            lastPrice: latestQuote?.price,
            limitPrice: isLimit && limit > .zero ? limit : nil,
            amount: isAmount && amount > .zero ? amount : nil
        )
    }

    func dismiss() {
        router.dismiss()
    }
}
