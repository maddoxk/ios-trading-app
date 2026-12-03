import Foundation
import RxCocoa
import RxSwift

enum KeypadInput: Equatable {
    case digit(String)
    case decimalPoint
    case backspace
}

enum TradeInputField: Equatable {
    case shares
    case limitPrice
}

struct TradeViewModel: Equatable {
    let symbol: String
    let companyName: String
    let side: TradeSide
    let orderType: OrderType
    let activeField: TradeInputField
    let orderTypeText: String
    let livePriceText: String
    let quantityText: String
    let limitPriceText: String
    let estimatedTotalText: String
    let balanceLabelText: String
    let validationMessage: String?
    let canSubmit: Bool
    let confirmTitle: String
}

struct TradeFillSummary: Equatable {
    let title: String
    let detail: String
    let totalText: String
}

protocol TradeViewProtocol: AnyObject {}

protocol TradeInteractorProtocol: AnyObject {
    var quote: Observable<Quote> { get }
    var account: Observable<AccountSummary> { get }
    var position: Observable<PositionRecord?> { get }
    func submitOrder(side: TradeSide, shares: Decimal, price: Decimal) -> Single<OrderRecord>
    func submitLimitOrder(side: TradeSide, shares: Decimal, limitPrice: Decimal) -> Single<LimitOrderRecord>
}

protocol TradePresenterProtocol: AnyObject {
    var viewModelDriver: Driver<TradeViewModel> { get }
    var fillSummaryDriver: Driver<TradeFillSummary?> { get }
    var submissionErrorDriver: Driver<String?> { get }
    var isSubmittingDriver: Driver<Bool> { get }

    func selectOrderType(_ type: OrderType)
    func selectInputField(_ field: TradeInputField)
    func handleKeypad(_ input: KeypadInput)
    func confirmOrder()
    func dismiss()
}

protocol TradeRouterProtocol: AnyObject {
    func dismiss()
}
