import Foundation
import RxCocoa
import RxSwift

enum KeypadInput: Equatable {
    case digit(String)
    case decimalPoint
    case backspace
}

struct TradeViewModel: Equatable {
    let symbol: String
    let companyName: String
    let side: TradeSide
    let orderTypeText: String
    let livePriceText: String
    let quantityText: String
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
}

protocol TradePresenterProtocol: AnyObject {
    var viewModelDriver: Driver<TradeViewModel> { get }
    var fillSummaryDriver: Driver<TradeFillSummary?> { get }
    var submissionErrorDriver: Driver<String?> { get }
    var isSubmittingDriver: Driver<Bool> { get }

    func handleKeypad(_ input: KeypadInput)
    func confirmOrder()
    func dismiss()
}

protocol TradeRouterProtocol: AnyObject {
    func dismiss()
}
