import Foundation
import RxCocoa
import RxSwift

enum KeypadInput: Equatable {
    case digit(String)
    case decimalPoint
    case backspace
}

/// Text-entry rules shared by every screen driven by `KeypadView`.
///
/// When `replacesOnNextEntry` is set (a prefilled value, or a field that was just focused),
/// the next digit or decimal point starts a fresh value instead of appending — otherwise a
/// prefilled price such as "173.81" already sits at its decimal limit and silently ignores
/// every keystroke. Backspace still edits the existing value in place.
struct KeypadEntryBuffer: Equatable {
    private(set) var text: String
    let maxDecimals: Int
    let maxLength: Int
    var replacesOnNextEntry: Bool

    init(text: String, maxDecimals: Int, maxLength: Int, replacesOnNextEntry: Bool = false) {
        self.text = text.isEmpty ? "0" : text
        self.maxDecimals = maxDecimals
        self.maxLength = maxLength
        self.replacesOnNextEntry = replacesOnNextEntry
    }

    /// Applies one keypad press. Returns `false` when the input was rejected (limit reached).
    @discardableResult
    mutating func apply(_ input: KeypadInput) -> Bool {
        let shouldReplace = replacesOnNextEntry
        replacesOnNextEntry = false

        switch input {
        case .digit(let digit):
            if shouldReplace || text == "0" {
                text = digit
                return true
            }
            if let dot = text.firstIndex(of: ".") {
                guard text.distance(from: dot, to: text.endIndex) - 1 < maxDecimals else { return false }
            }
            guard text.count < maxLength else { return false }
            text.append(digit)
            return true

        case .decimalPoint:
            if shouldReplace {
                text = "0."
                return true
            }
            guard maxDecimals > 0, !text.contains(".") else { return false }
            text.append(".")
            return true

        case .backspace:
            text = text.count <= 1 ? "0" : String(text.dropLast())
            return true
        }
    }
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
    func didTapInfo(_ key: GlossaryKey)
    func dismiss()
}

protocol TradeRouterProtocol: AnyObject {
    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext)
    func dismiss()
}
