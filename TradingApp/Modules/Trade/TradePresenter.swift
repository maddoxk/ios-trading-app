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
            self.latestQuote = quote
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
    }

    func handleKeypad(_ input: KeypadInput) {
        submissionErrorRelay.accept(nil)
        let targetRelay: BehaviorRelay<String> = (orderTypeRelay.value == .limit && activeFieldRelay.value == .limitPrice)
            ? limitPriceStringRelay
            : quantityStringRelay

        let maxDecimals = (targetRelay === limitPriceStringRelay) ? 2 : 4
        var current = targetRelay.value.isEmpty ? "0" : targetRelay.value

        switch input {
        case .digit(let digit):
            if current == "0" {
                current = digit
            } else {
                if let dotIndex = current.firstIndex(of: ".") {
                    let decimals = current.distance(from: dotIndex, to: current.endIndex) - 1
                    guard decimals < maxDecimals else { return }
                }
                guard current.count < 9 else { return }
                current.append(digit)
            }

        case .decimalPoint:
            guard !current.contains(".") else { return }
            current.append(".")

        case .backspace:
            if current.count <= 1 {
                current = "0"
            } else {
                current.removeLast()
            }
        }

        targetRelay.accept(current)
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

    func dismiss() {
        router.dismiss()
    }
}
