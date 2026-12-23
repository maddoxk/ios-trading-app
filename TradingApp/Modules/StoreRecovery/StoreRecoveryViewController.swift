import RxCocoa
import RxSwift
import UIKit

/// Full-screen state shown instead of the app when the saved practice account can't be opened.
/// Offers "Try again" and a hold-to-confirm "Start a new practice account".
///
/// Built in code like `PracticeAccountViewController`, so it scrolls and re-flows freely at
/// accessibility text sizes.
final class StoreRecoveryViewController: UIViewController, StoreRecoveryViewProtocol {

    private let presenter: StoreRecoveryPresenterProtocol
    private let disposeBag = DisposeBag()

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let bodyLabel = UILabel()
    private let failureCallout = AppCalloutView()
    private lazy var tryAgainButton = AppButton(title: StoreRecoveryCopy.tryAgainTitle, variant: .primary)
    private let startNewButton = HoldConfirmButton()

    private var lastState: StoreRecoveryViewState?

    init(presenter: StoreRecoveryPresenterProtocol) {
        self.presenter = presenter
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(presenter:)")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        bind()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
    }

    // MARK: - Layout

    private func setupUI() {
        view.backgroundColor = Theme.Color.surfaceGround
        view.accessibilityIdentifier = "store_recovery_screen"

        iconView.image = UIImage(
            systemName: "externaldrive.badge.exclamationmark",
            withConfiguration: UIImage.SymbolConfiguration(textStyle: .largeTitle)
        )
        iconView.tintColor = Theme.Color.statusWarning
        iconView.contentMode = .scaleAspectFit
        iconView.adjustsImageSizeForAccessibilityContentSizeCategory = true
        iconView.isAccessibilityElement = false

        titleLabel.font = Theme.Font.heading
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        titleLabel.text = StoreRecoveryCopy.title
        titleLabel.accessibilityTraits.insert(.header)
        titleLabel.accessibilityIdentifier = "store_recovery_title"

        bodyLabel.font = Theme.Font.body
        bodyLabel.textColor = Theme.Color.textPrimary
        bodyLabel.adjustsFontForContentSizeCategory = true
        bodyLabel.numberOfLines = 0
        bodyLabel.accessibilityIdentifier = "store_recovery_body"

        failureCallout.isHidden = true
        failureCallout.isAccessibilityElement = true
        failureCallout.accessibilityIdentifier = "store_recovery_failure"

        tryAgainButton.titleLabel?.numberOfLines = 0
        tryAgainButton.titleLabel?.textAlignment = .center
        tryAgainButton.accessibilityIdentifier = "store_recovery_try_again_button"
        tryAgainButton.accessibilityHint = StoreRecoveryCopy.tryAgainHint
        tryAgainButton.addTarget(self, action: #selector(didTapTryAgain), for: .touchUpInside)

        startNewButton.tone = .destructive
        startNewButton.titleLineLimit = 0
        startNewButton.setTitle(StoreRecoveryCopy.startNewHoldTitle)
        startNewButton.accessibilityLabel = StoreRecoveryCopy.startNewLabel
        startNewButton.accessibilityHint = StoreRecoveryCopy.startNewHint
        startNewButton.accessibilityIdentifier = "store_recovery_start_new_button"
        // The outcome isn't known until the user confirms and the new store opens.
        startNewButton.confirmationFeedback = { TactileFeedback.impact(.medium) }
        startNewButton.onConfirmed = { [weak self] in
            self?.presenter.didRequestStartNew()
            // The alert takes over from here; empty the ring so a Cancel leaves it ready again.
            self?.startNewButton.resetHold()
        }
        startNewButton.onAccessibleConfirmationRequested = { [weak self] in
            self?.presenter.didRequestStartNew()
        }

        contentStack.accessibilityIdentifier = "store_recovery_content"
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = Theme.Space.s4
        [iconView, titleLabel, bodyLabel, failureCallout, tryAgainButton, startNewButton]
            .forEach(contentStack.addArrangedSubview)
        contentStack.setCustomSpacing(Theme.Space.s3, after: titleLabel)
        contentStack.setCustomSpacing(Theme.Space.s6, after: bodyLabel)
        contentStack.setCustomSpacing(Theme.Space.s6, after: failureCallout)
        contentStack.setCustomSpacing(Theme.Space.s3, after: tryAgainButton)
        iconView.setContentHuggingPriority(.required, for: .vertical)

        // Always inset by the safe area, so the icon clears the status bar and Dynamic Island even
        // when the content fits and doesn't scroll.
        scrollView.contentInsetAdjustmentBehavior = .always
        scrollView.alwaysBounceVertical = false
        scrollView.showsHorizontalScrollIndicator = false
        view.addSubview(scrollView)
        scrollView.pinEdges(to: view)
        scrollView.addSubview(contentStack)
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        let inset = Theme.Space.s4
        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: Theme.Space.s8),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: inset),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -inset),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -inset),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -2 * inset)
        ])
    }

    // MARK: - Binding

    private func bind() {
        presenter.viewState
            .drive(onNext: { [weak self] state in
                self?.render(state)
            })
            .disposed(by: disposeBag)
    }

    private func render(_ state: StoreRecoveryViewState) {
        let previous = lastState
        lastState = state

        bodyLabel.text = state.bodyText
        tryAgainButton.isHidden = !state.showsActions
        startNewButton.isHidden = !state.showsActions

        let isTrying = state.busyAction == .tryAgain
        tryAgainButton.displayState = isTrying ? .loading : .normal
        tryAgainButton.isEnabled = state.busyAction != .startNew
        // The spinner replaces the title, so VoiceOver needs the words.
        tryAgainButton.accessibilityLabel = isTrying ? StoreRecoveryCopy.tryingAgainLabel : StoreRecoveryCopy.tryAgainTitle

        let isStarting = state.busyAction == .startNew
        startNewButton.isEnabled = !state.isBusy
        startNewButton.setTitle(isStarting ? StoreRecoveryCopy.startingNewTitle : StoreRecoveryCopy.startNewHoldTitle)
        startNewButton.accessibilityLabel = isStarting ? StoreRecoveryCopy.startingNewTitle : StoreRecoveryCopy.startNewLabel

        renderFailure(state, previous: previous)
    }

    private func renderFailure(_ state: StoreRecoveryViewState, previous: StoreRecoveryViewState?) {
        let hasFailure = state.failureTitle != nil
        if let title = state.failureTitle {
            let message = state.failureMessage ?? ""
            failureCallout.configure(severity: .warning, title: title, message: message)
            failureCallout.accessibilityLabel = message.isEmpty ? title : "\(title) \(message)"
        }
        guard hasFailure != !failureCallout.isHidden else { return }

        let toggle = { self.failureCallout.isHidden = !hasFailure }
        if UIAccessibility.isReduceMotionEnabled {
            toggle()
        } else {
            TactilePhysics.spring(duration: 0.3, dampingRatio: 0.85, animations: {
                toggle()
                self.contentStack.layoutIfNeeded()
            })
        }

        if hasFailure, previous?.failureTitle == nil {
            TactileFeedback.notify(.error)
            UIAccessibility.post(notification: .layoutChanged, argument: failureCallout)
        }
    }

    // MARK: - Actions

    @objc private func didTapTryAgain() {
        presenter.didTapTryAgain()
    }
}
