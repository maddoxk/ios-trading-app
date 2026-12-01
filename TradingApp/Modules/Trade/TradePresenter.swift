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

    private let quantityStringRelay = BehaviorRelay<String>(value: "0")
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
            quantityStringRelay.asObservable()
        )
        .map { [weak self] quote, account, position, rawQty -> TradeViewModel in
            guard let self else {
                return TradeViewModel(
                    symbol: "",
                    companyName: "",
                    side: .buy,
                    orderTypeText: "Market Order",
                    livePriceText: "$0.00",
                    quantityText: "0",
                    estimatedTotalText: "$0.00",
                    balanceLabelText: "",
                    validationMessage: nil,
                    canSubmit: false,
                    confirmTitle: ""
                )
            }
            self.latestQuote = quote
            let shares = Decimal(string: rawQty) ?? .zero
            let estimated = PortfolioMath.estimatedOrderTotal(shares: shares, price: quote.price)
            let owned = position?.shares ?? .zero

            let validationError: String?
            if shares == .zero {
                validationError = nil
            } else {
                let request = TradeRequest(
                    symbol: self.symbol,
                    side: self.side,
                    shares: shares,
                    price: quote.price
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
            return TradeViewModel(
                symbol: self.symbol,
                companyName: quote.ticker.name,
                side: self.side,
                orderTypeText: "Market Order",
                livePriceText: Formatters.currency(quote.price),
                quantityText: rawQty,
                estimatedTotalText: Formatters.currency(estimated),
                balanceLabelText: balanceText,
                validationMessage: validationError,
                canSubmit: shares > .zero && validationError == nil,
                confirmTitle: "Hold to \(verb) \(self.symbol)"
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

    func handleKeypad(_ input: KeypadInput) {
        submissionErrorRelay.accept(nil)
        var current = quantityStringRelay.value

        switch input {
        case .digit(let digit):
            if current == "0" {
                current = digit
            } else {
                if let dotIndex = current.firstIndex(of: ".") {
                    let decimals = current.distance(from: dotIndex, to: current.endIndex) - 1
                    guard decimals < 4 else { return }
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

        quantityStringRelay.accept(current)
    }

    func confirmOrder() {
        guard !isSubmittingRelay.value,
              let quote = latestQuote,
              let shares = Decimal(string: quantityStringRelay.value),
              shares > .zero else { return }

        isSubmittingRelay.accept(true)
        submissionErrorRelay.accept(nil)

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
    }

    func dismiss() {
        router.dismiss()
    }
}
