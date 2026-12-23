import Foundation
import RxCocoa
import RxSwift

/// One selectable starting balance, e.g. "$1,000".
struct PracticeAccountOptionViewModel: Equatable {
    let amount: Decimal
    /// Whole dollars, e.g. "$1,000".
    let title: String
    /// Spoken amount, e.g. "1,000 dollars". VoiceOver adds "selected" from the row's trait.
    let accessibilityLabel: String
    let accessibilityIdentifier: String
    let isSelected: Bool
}

struct PracticeAccountViewState: Equatable {
    let currentStartingCash: Decimal
    /// e.g. "$10,000.00".
    let currentBalanceText: String
    /// e.g. "Dec 23, 2026".
    let startedText: String
    let options: [PracticeAccountOptionViewModel]
    /// The amount "Start over" would use, or nil when nothing is picked yet.
    let selectedAmount: Decimal?
    /// What starting over erases and keeps, using the picked amount when there is one.
    let explanationText: String
    let isStartOverEnabled: Bool
    let isResetting: Bool
    /// Inline error after a failed reset. Nil otherwise.
    let errorTitle: String?
    let errorMessage: String?
    let startOverAccessibilityHint: String
}

protocol PracticeAccountViewProtocol: AnyObject {}

protocol PracticeAccountInteractorProtocol: AnyObject {
    var account: Observable<AccountSummary> { get }
    func resetAccount(startingCash: Decimal) -> Single<AccountSummary>
}

protocol PracticeAccountPresenterProtocol: AnyObject {
    var viewState: Driver<PracticeAccountViewState> { get }

    func didSelect(amount: Decimal)
    /// The hold-to-confirm finished. Starts over right away.
    func didConfirmHold()
    /// VoiceOver or Switch Control activated "Start over": confirm with an alert first.
    func didRequestAccessibleConfirmation()
    func didTapCancel()
    func didTapInfo(_ key: GlossaryKey)
}

protocol PracticeAccountRouterProtocol: AnyObject {
    /// Standard destructive alert with Cancel as the default action.
    func presentConfirmation(title: String, message: String, confirmTitle: String, onConfirm: @escaping () -> Void)
    /// Dismisses the sheet, then shows the success toast (with its success haptic) and announces it.
    func finishReset(toastTitle: String, toastMessage: String, announcement: String)
    func dismiss()
    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext)
}
