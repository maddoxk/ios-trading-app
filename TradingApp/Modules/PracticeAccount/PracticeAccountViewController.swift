import RxCocoa
import RxSwift
import UIKit

/// "Practice account" sheet: shows the current starting balance, lets the user pick a new one,
/// explains what starting over erases and keeps, and starts over with a hold-to-confirm.
///
/// Built in code like `GlossarySheetViewController`, so it can scroll and re-flow freely at
/// accessibility text sizes.
final class PracticeAccountViewController: UIViewController, PracticeAccountViewProtocol {

    static let detentIdentifier = UISheetPresentationController.Detent.Identifier("practiceAccount")
    private static let contentInsets = NSDirectionalEdgeInsets(
        top: Theme.Space.s6,
        leading: Theme.Space.s4,
        bottom: Theme.Space.s4,
        trailing: Theme.Space.s4
    )

    private let presenter: PracticeAccountPresenterProtocol
    private let disposeBag = DisposeBag()

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let titleLabel = UILabel()

    private let balancePanel = AppPanelView()
    private let balanceValueLabel = UILabel()
    private let startedValueLabel = UILabel()
    private let startingBalanceInfo = AppInfoButton(key: .startingBalance)
    private var balanceRows: [UIStackView] = []

    private let pickerCaption = UILabel()
    private let pickerHint = UILabel()
    private var optionButtons: [PracticeAccountOptionButton] = []
    private var optionRows: [UIStackView] = []
    private let optionGrid = UIStackView()

    private let explanationCallout = AppCalloutView()
    private let reassuranceLabel = UILabel()
    private let errorCallout = AppCalloutView()
    private let startOverButton = HoldConfirmButton()
    private lazy var cancelButton = AppButton(title: PracticeAccountCopy.cancelTitle, variant: .minimal)

    private var lastState: PracticeAccountViewState?
    /// Last height reported to the detent, so layout passes only invalidate it on a real change.
    private var lastFittingHeight: CGFloat = 0

    init(presenter: PracticeAccountPresenterProtocol) {
        self.presenter = presenter
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(presenter:)")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        applyContentSizeLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: PracticeAccountViewController, _) in
            self.applyContentSizeLayout()
        }
        bind()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Re-fit once real widths are known, and when Dynamic Type or the error callout changes the height.
        let height = fittingHeight()
        guard abs(height - lastFittingHeight) > 0.5 else { return }
        lastFittingHeight = height
        guard let sheet = sheetPresentationController else { return }
        if UIAccessibility.isReduceMotionEnabled || viewIfLoaded?.window == nil {
            sheet.invalidateDetents()
        } else {
            sheet.animateChanges { sheet.invalidateDetents() }
        }
    }

    /// Height the content needs at the current width and text size.
    func fittingHeight() -> CGFloat {
        loadViewIfNeeded()
        let insets = Self.contentInsets
        let fallbackWidth = (view.window?.windowScene ?? presentingViewController?.view.window?.windowScene)?
            .screen.bounds.width ?? 390
        let width = (view.bounds.width > 0 ? view.bounds.width : fallbackWidth) - insets.leading - insets.trailing
        let content = contentStack.systemLayoutSizeFitting(
            CGSize(width: max(width, 1), height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        return ceil(content.height + insets.top + insets.bottom)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
    }

    override func accessibilityPerformEscape() -> Bool {
        presenter.didTapCancel()
        return true
    }

    // MARK: - Layout

    private func setupUI() {
        view.backgroundColor = Theme.Color.surfaceGround
        view.accessibilityIdentifier = "practice_account_sheet"

        titleLabel.font = Theme.Font.heading
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        titleLabel.text = PracticeAccountCopy.title
        titleLabel.accessibilityTraits.insert(.header)
        titleLabel.accessibilityIdentifier = "practice_account_title"

        setupBalancePanel()

        pickerCaption.adjustsFontForContentSizeCategory = true
        pickerCaption.numberOfLines = 0
        pickerCaption.attributedText = NSAttributedString(
            string: PracticeAccountCopy.pickerCaption.uppercased(),
            attributes: [.kern: 0.7, .font: Theme.Font.label, .foregroundColor: Theme.Color.textSecondary]
        )
        pickerCaption.accessibilityLabel = PracticeAccountCopy.pickerCaption
        pickerCaption.accessibilityTraits.insert(.header)

        styleSecondary(pickerHint, text: PracticeAccountCopy.pickerHint)

        // Two by two at regular sizes; one column at accessibility sizes (see applyContentSizeLayout).
        optionGrid.axis = .vertical
        optionGrid.spacing = Theme.Space.s2
        let presets = PracticeAccountPresenter.presets
        for pairStart in stride(from: 0, to: presets.count, by: 2) {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = Theme.Space.s2
            for amount in presets[pairStart..<min(pairStart + 2, presets.count)] {
                let button = PracticeAccountOptionButton(option: PracticeAccountOptionViewModel(
                    amount: amount,
                    title: PracticeAccountPresenter.wholeDollars(amount),
                    accessibilityLabel: PracticeAccountPresenter.spokenDollars(amount),
                    accessibilityIdentifier: "",
                    isSelected: false
                ))
                button.addTarget(self, action: #selector(didTapOption(_:)), for: .touchUpInside)
                optionButtons.append(button)
                row.addArrangedSubview(button)
            }
            optionRows.append(row)
            optionGrid.addArrangedSubview(row)
        }

        explanationCallout.accessibilityIdentifier = "practice_account_explanation"
        explanationCallout.isAccessibilityElement = true

        styleSecondary(reassuranceLabel, text: PracticeAccountCopy.reassurance)
        reassuranceLabel.accessibilityIdentifier = "practice_account_reassurance"

        errorCallout.isHidden = true
        errorCallout.isAccessibilityElement = true
        errorCallout.accessibilityIdentifier = "practice_account_error"

        startOverButton.tone = .destructive
        startOverButton.setTitle(PracticeAccountCopy.holdTitle)
        startOverButton.accessibilityLabel = PracticeAccountCopy.accessibleTitle
        startOverButton.accessibilityIdentifier = "practice_account_start_over_button"
        // Success is only known once the reset saves; that haptic comes with the toast.
        startOverButton.confirmationFeedback = { TactileFeedback.impact(.medium) }
        startOverButton.onConfirmed = { [weak self] in
            self?.presenter.didConfirmHold()
        }
        startOverButton.onAccessibleConfirmationRequested = { [weak self] in
            self?.presenter.didRequestAccessibleConfirmation()
        }

        cancelButton.accessibilityIdentifier = "practice_account_cancel_button"
        cancelButton.addTarget(self, action: #selector(didTapCancel), for: .touchUpInside)

        contentStack.axis = .vertical
        contentStack.spacing = Theme.Space.s3
        [
            titleLabel, balancePanel, pickerCaption, pickerHint, optionGrid,
            explanationCallout, reassuranceLabel, errorCallout, startOverButton, cancelButton
        ].forEach(contentStack.addArrangedSubview)
        contentStack.setCustomSpacing(Theme.Space.s4, after: titleLabel)
        contentStack.setCustomSpacing(Theme.Space.s6, after: balancePanel)
        contentStack.setCustomSpacing(Theme.Space.s1, after: pickerCaption)
        contentStack.setCustomSpacing(Theme.Space.s4, after: optionGrid)
        contentStack.setCustomSpacing(Theme.Space.s2, after: explanationCallout)
        contentStack.setCustomSpacing(Theme.Space.s4, after: reassuranceLabel)

        scrollView.alwaysBounceVertical = false
        scrollView.showsHorizontalScrollIndicator = false
        view.addSubview(scrollView)
        scrollView.pinEdges(to: view)
        scrollView.addSubview(contentStack)
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        let insets = Self.contentInsets
        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: insets.top),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: insets.leading),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -insets.trailing),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -insets.bottom),
            contentStack.widthAnchor.constraint(
                equalTo: scrollView.frameLayoutGuide.widthAnchor,
                constant: -(insets.leading + insets.trailing)
            )
        ])
    }

    private func setupBalancePanel() {
        let balanceCaption = makeCaption(PracticeAccountCopy.currentBalanceCaption)
        let startedCaption = makeCaption(PracticeAccountCopy.startedCaption)
        startingBalanceInfo.addTarget(self, action: #selector(didTapStartingBalanceInfo), for: .touchUpInside)

        for label in [balanceValueLabel, startedValueLabel] {
            label.font = Theme.Font.dataStrong
            label.textColor = Theme.Color.textPrimary
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
            label.textAlignment = .natural
        }
        // VoiceOver reads each caption with its value as one stop ("Started, Dec 23, 2026").
        balanceCaption.isAccessibilityElement = false
        startedCaption.isAccessibilityElement = false
        balanceValueLabel.accessibilityIdentifier = "practice_account_current_balance"
        startedValueLabel.accessibilityIdentifier = "practice_account_started"

        let balanceRow = makeBalanceRow(
            caption: AppInfoButton.captionRow(balanceCaption, button: startingBalanceInfo),
            value: balanceValueLabel
        )
        let startedRow = makeBalanceRow(caption: startedCaption, value: startedValueLabel)
        balanceRows = [balanceRow, startedRow]

        let stack = UIStackView(arrangedSubviews: [balanceRow, startedRow])
        stack.axis = .vertical
        stack.spacing = Theme.Space.s1
        balancePanel.addSubview(stack)
        stack.pinEdges(
            to: balancePanel,
            insets: UIEdgeInsets(top: Theme.Space.s1, left: Theme.Space.s3, bottom: Theme.Space.s2, right: Theme.Space.s3)
        )
    }

    private func makeCaption(_ text: String) -> UILabel {
        let label = UILabel()
        label.font = Theme.Font.body
        label.textColor = Theme.Color.textSecondary
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.text = text
        return label
    }

    private func makeBalanceRow(caption: UIView, value: UILabel) -> UIStackView {
        let spacer = UIView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let row = UIStackView(arrangedSubviews: [caption, spacer, value])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = Theme.Space.s2
        // Keeps a 44 pt row even for the row without an info button.
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return row
    }

    private func styleSecondary(_ label: UILabel, text: String) {
        label.font = Theme.Font.small
        label.textColor = Theme.Color.textSecondary
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.text = text
    }

    /// At accessibility sizes, stack captions over values and show one option per row so
    /// nothing truncates. The detent then caps at full height and the content scrolls.
    private func applyContentSizeLayout() {
        let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        for row in balanceRows {
            row.axis = isAccessibilitySize ? .vertical : .horizontal
            row.alignment = isAccessibilitySize ? .leading : .center
            row.arrangedSubviews[1].isHidden = isAccessibilitySize
        }
        for row in optionRows {
            row.axis = isAccessibilitySize ? .vertical : .horizontal
        }
        view.setNeedsLayout()
    }

    // MARK: - Binding

    private func bind() {
        presenter.viewState
            .drive(onNext: { [weak self] state in
                self?.render(state)
            })
            .disposed(by: disposeBag)
    }

    private func render(_ state: PracticeAccountViewState) {
        let previous = lastState
        lastState = state

        balanceValueLabel.text = state.currentBalanceText
        balanceValueLabel.accessibilityLabel = "\(PracticeAccountCopy.currentBalanceCaption), \(state.currentBalanceText)"
        startedValueLabel.text = state.startedText
        startedValueLabel.accessibilityLabel = "\(PracticeAccountCopy.startedCaption), \(state.startedText)"

        for (button, option) in zip(optionButtons, state.options) {
            button.configure(with: option)
            button.isEnabled = !state.isResetting
        }

        explanationCallout.configure(
            severity: .warning,
            title: PracticeAccountCopy.explanationTitle,
            message: state.explanationText
        )
        explanationCallout.accessibilityLabel = "\(PracticeAccountCopy.explanationTitle). \(state.explanationText)"

        startOverButton.isEnabled = state.isStartOverEnabled
        startOverButton.setTitle(state.isResetting ? PracticeAccountCopy.resettingTitle : PracticeAccountCopy.holdTitle)
        startOverButton.accessibilityLabel = state.isResetting ? PracticeAccountCopy.resettingTitle : PracticeAccountCopy.accessibleTitle
        startOverButton.accessibilityHint = state.startOverAccessibilityHint
        cancelButton.isEnabled = !state.isResetting
        // Don't let a swipe dismiss the sheet halfway through a reset.
        isModalInPresentation = state.isResetting

        // A finished reset leaves the hold ring full; clear it whenever we're idle again.
        if previous?.isResetting == true, !state.isResetting {
            startOverButton.resetHold()
        }

        renderError(state, previous: previous)
    }

    private func renderError(_ state: PracticeAccountViewState, previous: PracticeAccountViewState?) {
        let hasError = state.errorTitle != nil
        if let title = state.errorTitle, let message = state.errorMessage {
            errorCallout.configure(severity: .danger, title: title, message: message)
            errorCallout.accessibilityLabel = "\(title). \(message)"
        }
        guard hasError != !errorCallout.isHidden else { return }

        let toggle = { self.errorCallout.isHidden = !hasError }
        if UIAccessibility.isReduceMotionEnabled {
            toggle()
        } else {
            TactilePhysics.spring(duration: 0.3, dampingRatio: 0.85, animations: {
                toggle()
                self.contentStack.layoutIfNeeded()
            })
        }

        if hasError, previous?.errorTitle == nil {
            TactileFeedback.notify(.error)
            errorCallout.animateTactileErrorShakeIfAllowed()
            UIAccessibility.post(notification: .layoutChanged, argument: errorCallout)
            scrollView.scrollRectToVisible(errorCallout.frame, animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }

    // MARK: - Actions

    @objc private func didTapOption(_ sender: PracticeAccountOptionButton) {
        if !sender.isSelected { TactileFeedback.selection() }
        presenter.didSelect(amount: sender.amount)
    }

    @objc private func didTapStartingBalanceInfo() {
        presenter.didTapInfo(.startingBalance)
    }

    @objc private func didTapCancel() {
        presenter.didTapCancel()
    }
}

private extension UIView {
    func animateTactileErrorShakeIfAllowed() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        animateTactileErrorShake()
    }
}
