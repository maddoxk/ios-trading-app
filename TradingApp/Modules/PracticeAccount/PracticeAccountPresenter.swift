import Foundation
import RxCocoa
import RxRelay
import RxSwift

/// All user-facing copy for the sheet, in one place so tests can pin it.
enum PracticeAccountCopy {
    static let title = "Practice Account"
    static let currentBalanceCaption = "Starting balance"
    static let startedCaption = "Started"
    static let pickerCaption = "New starting balance"
    static let pickerHint = "Pick an amount close to what you'd really invest, so your trades feel real."
    static let explanationTitle = "What starting over does"
    static let reassurance = "This is practice money, and starting over is a normal part of learning."
    static let holdTitle = "Hold to Start Over"
    static let resettingTitle = "Starting Over…"
    static let accessibleTitle = "Start Over"
    static let cancelTitle = "Cancel"
    static let errorTitle = "Couldn't start over"
    static let errorMessage = "Your account wasn't changed. Please try again."
    static let alertConfirmTitle = "Start Over"

    static let erasedAndKept = "This erases your positions, order history, open limit orders and portfolio chart. Your watchlist and price alerts stay. You can't undo this."

    static func explanation(amount: Decimal?) -> String {
        guard let amount else {
            return "Choose a starting balance above. \(erasedAndKept)"
        }
        return "Starting over gives you a fresh practice account with \(PracticeAccountPresenter.wholeDollars(amount)). \(erasedAndKept)"
    }

    static func startOverHint(amount: Decimal?) -> String {
        guard let amount else { return "Choose a starting balance first." }
        return "Asks you to confirm before starting over with \(PracticeAccountPresenter.wholeDollars(amount))."
    }

    static func alertTitle(amount: Decimal) -> String {
        "Start over with \(PracticeAccountPresenter.wholeDollars(amount))?"
    }

    static let toastTitle = "Fresh Start"

    static func toastMessage(amount: Decimal) -> String {
        "Your \(PracticeAccountPresenter.wholeDollars(amount)) practice account is ready."
    }

    static func announcement(amount: Decimal) -> String {
        "\(toastTitle). \(toastMessage(amount: amount))"
    }
}

final class PracticeAccountPresenter: PracticeAccountPresenterProtocol {

    /// The balances a user can start over with.
    static let presets: [Decimal] = [500, 1_000, 10_000, 100_000]

    weak var view: PracticeAccountViewProtocol?
    private let interactor: PracticeAccountInteractorProtocol
    private let router: PracticeAccountRouterProtocol
    private let disposeBag = DisposeBag()

    /// The user's pick. Nil until they tap one, so the current balance stays preselected.
    private let pickedAmountRelay = BehaviorRelay<Decimal?>(value: nil)
    private let isResettingRelay = BehaviorRelay<Bool>(value: false)
    private let didFailRelay = BehaviorRelay<Bool>(value: false)
    /// Last state the view drew. Written only from the Driver, so only on main.
    private var latestState: PracticeAccountViewState?

    init(interactor: PracticeAccountInteractorProtocol, router: PracticeAccountRouterProtocol) {
        self.interactor = interactor
        self.router = router
    }

    lazy var viewState: Driver<PracticeAccountViewState> = {
        Driver.combineLatest(
            interactor.account.asDriver(onErrorDriveWith: .empty()),
            pickedAmountRelay.asDriver(),
            isResettingRelay.asDriver(),
            didFailRelay.asDriver()
        )
        .map { account, picked, isResetting, didFail in
            Self.makeState(account: account, picked: picked, isResetting: isResetting, didFail: didFail)
        }
        .distinctUntilChanged()
        .do(onNext: { [weak self] in self?.latestState = $0 })
    }()

    static func makeState(
        account: AccountSummary,
        picked: Decimal?,
        isResetting: Bool,
        didFail: Bool
    ) -> PracticeAccountViewState {
        // Preselect the current balance only when it's one of the presets (old data may not be).
        let selected = picked ?? (presets.contains(account.startingCash) ? account.startingCash : nil)
        let options = presets.map { amount in
            PracticeAccountOptionViewModel(
                amount: amount,
                title: wholeDollars(amount),
                accessibilityLabel: spokenDollars(amount),
                accessibilityIdentifier: "practice_account_option_\(NSDecimalNumber(decimal: amount).intValue)",
                isSelected: amount == selected
            )
        }
        return PracticeAccountViewState(
            currentStartingCash: account.startingCash,
            currentBalanceText: Formatters.currency(account.startingCash),
            startedText: startedDateFormatter.string(from: account.createdAt),
            options: options,
            selectedAmount: selected,
            explanationText: PracticeAccountCopy.explanation(amount: selected),
            isStartOverEnabled: selected != nil && !isResetting,
            isResetting: isResetting,
            errorTitle: didFail ? PracticeAccountCopy.errorTitle : nil,
            errorMessage: didFail ? PracticeAccountCopy.errorMessage : nil,
            startOverAccessibilityHint: PracticeAccountCopy.startOverHint(amount: selected)
        )
    }

    func didSelect(amount: Decimal) {
        guard !isResettingRelay.value, Self.presets.contains(amount) else { return }
        pickedAmountRelay.accept(amount)
        didFailRelay.accept(false)
    }

    func didConfirmHold() {
        startOver()
    }

    func didRequestAccessibleConfirmation() {
        guard let state = latestState, state.isStartOverEnabled, let amount = state.selectedAmount else { return }
        router.presentConfirmation(
            title: PracticeAccountCopy.alertTitle(amount: amount),
            message: PracticeAccountCopy.erasedAndKept,
            confirmTitle: PracticeAccountCopy.alertConfirmTitle
        ) { [weak self] in
            self?.startOver()
        }
    }

    func didTapCancel() {
        guard !isResettingRelay.value else { return }
        router.dismiss()
    }

    func didTapInfo(_ key: GlossaryKey) {
        router.presentGlossary(key, context: GlossaryExampleContext(startingCash: latestState?.currentStartingCash))
    }

    private func startOver() {
        guard !isResettingRelay.value,
              let state = latestState, state.isStartOverEnabled, let amount = state.selectedAmount else { return }
        isResettingRelay.accept(true)
        didFailRelay.accept(false)

        // The repository can fail on its writer queue; the Driver brings every result back to main.
        interactor.resetAccount(startingCash: amount)
            .map { _ in true }
            .asDriver(onErrorJustReturn: false)
            .drive(onNext: { [weak self] succeeded in
                guard let self else { return }
                if succeeded {
                    // Stay "resetting" while the sheet slides away, so "Hold to Start Over" can't flash
                    // back on (or be pressed again) during the dismissal. The sheet is gone afterwards.
                    self.router.finishReset(
                        toastTitle: PracticeAccountCopy.toastTitle,
                        toastMessage: PracticeAccountCopy.toastMessage(amount: amount),
                        announcement: PracticeAccountCopy.announcement(amount: amount)
                    )
                } else {
                    self.isResettingRelay.accept(false)
                    self.didFailRelay.accept(true)
                }
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Formatting

    private static let wholeDollarFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.currencySymbol = "$"
        f.maximumFractionDigits = 0
        f.locale = Locale(identifier: "en_US")
        return f
    }()

    private static let groupedFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        f.locale = Locale(identifier: "en_US")
        return f
    }()

    private static let startedDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, yyyy"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    /// "$1,000". Presets are whole dollars, so cents would only add noise.
    static func wholeDollars(_ amount: Decimal) -> String {
        wholeDollarFormatter.string(from: amount as NSDecimalNumber) ?? Formatters.currency(amount)
    }

    /// "1,000 dollars", so VoiceOver doesn't read the symbol awkwardly.
    static func spokenDollars(_ amount: Decimal) -> String {
        "\(groupedFormatter.string(from: amount as NSDecimalNumber) ?? "\(amount)") dollars"
    }
}
