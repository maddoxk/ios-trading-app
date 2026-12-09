import RxCocoa
import RxSwift
import UIKit

final class TradeViewController: UIViewController, TradeViewProtocol {

    private let presenter: TradePresenterProtocol
    private let disposeBag = DisposeBag()

    private let orderFormContainer = UIView()
    private let headerLabel = UILabel()
    private let orderTypeControl = UISegmentedControl(items: OrderType.allCases.map(\.rawValue))
    private let priceLabel = UILabel()

    private let qtyRowButton = UIControl()
    private let qtyCaption = UILabel()
    private let quantityLabel = UILabel()

    private let limitPriceRowButton = UIControl()
    private let limitCaption = UILabel()
    private let limitPriceValueLabel = UILabel()

    private let estRow = UIStackView()
    private let balanceRow = UIStackView()
    private let estimatedTotalLabel = UILabel()
    private let balanceLabel = UILabel()
    private let errorCallout = MeridianCalloutView()
    private let keypadView = KeypadView()
    private let confirmButton = HoldConfirmButton()

    private let successPanel = MeridianPanelView()
    private let successBadge = UIImageView()
    private let successTitleLabel = UILabel()
    private let successDetailLabel = UILabel()
    private let successTotalLabel = UILabel()
    private let doneButton = MeridianButton(title: "Done", variant: .primary)

    private var didShowSuccess = false

    init(presenter: TradePresenterProtocol) {
        self.presenter = presenter
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        bind()
    }

    private func setupUI() {
        view.backgroundColor = Theme.Color.surfaceGround

        let closeItem = UIBarButtonItem(
            title: "Cancel",
            style: .plain,
            target: self,
            action: #selector(didTapClose)
        )
        closeItem.accessibilityIdentifier = "trade_cancel_button"
        navigationItem.leftBarButtonItem = closeItem

        // The form is taller than a medium sheet detent (and grows with Dynamic Type),
        // so host it in a scroll view instead of letting Auto Layout crush the header.
        let formScrollView = UIScrollView()
        formScrollView.alwaysBounceVertical = false
        formScrollView.showsVerticalScrollIndicator = false
        formScrollView.keyboardDismissMode = .interactive
        view.addSubview(formScrollView)
        formScrollView.pinToSafeArea(of: view)

        formScrollView.addSubview(orderFormContainer)
        let formInsets = UIEdgeInsets(top: Theme.Space.s1, left: Theme.Space.s4, bottom: Theme.Space.s2, right: Theme.Space.s4)
        orderFormContainer.pinEdges(to: formScrollView.contentLayoutGuide, insets: formInsets)
        NSLayoutConstraint.activate([
            orderFormContainer.widthAnchor.constraint(
                equalTo: formScrollView.frameLayoutGuide.widthAnchor,
                constant: -(formInsets.left + formInsets.right)
            ),
            // Fill the visible area when there is room; scroll when there is not.
            orderFormContainer.heightAnchor.constraint(
                greaterThanOrEqualTo: formScrollView.frameLayoutGuide.heightAnchor,
                constant: -(formInsets.top + formInsets.bottom)
            )
        ])
        let formFitsFrame = orderFormContainer.heightAnchor.constraint(
            equalTo: formScrollView.frameLayoutGuide.heightAnchor,
            constant: -(formInsets.top + formInsets.bottom)
        )
        // Just below label compression resistance (750): content that doesn't fit makes the
        // form scroll rather than squashing the error callout or summary text.
        formFitsFrame.priority = UILayoutPriority(740)
        formFitsFrame.isActive = true

        headerLabel.font = Theme.Font.heading
        headerLabel.textColor = Theme.Color.textPrimary
        headerLabel.adjustsFontForContentSizeCategory = true
        headerLabel.lineBreakMode = .byTruncatingTail
        headerLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        headerLabel.accessibilityTraits.insert(.header)

        orderTypeControl.selectedSegmentIndex = 0
        orderTypeControl.backgroundColor = Theme.Color.surfaceRaised
        orderTypeControl.selectedSegmentTintColor = Theme.Color.actionPrimary
        orderTypeControl.setTitleTextAttributes([
            .foregroundColor: Theme.Color.textSecondary,
            .font: Theme.Font.dataStrong
        ], for: .normal)
        orderTypeControl.setTitleTextAttributes([
            .foregroundColor: Theme.Color.textOnAction,
            .font: Theme.Font.dataStrong
        ], for: .selected)
        orderTypeControl.accessibilityIdentifier = "trade_order_type_picker"

        // Summary panel
        let summaryPanel = MeridianPanelView()

        qtyCaption.font = Theme.Font.small
        qtyCaption.textColor = Theme.Color.textSecondary
        qtyCaption.adjustsFontForContentSizeCategory = true
        qtyCaption.text = "Shares"

        quantityLabel.font = Theme.Font.heading
        quantityLabel.textColor = Theme.Color.textPrimary
        quantityLabel.adjustsFontForContentSizeCategory = true
        quantityLabel.accessibilityIdentifier = "trade_quantity_label"

        configureInputRow(
            control: qtyRowButton,
            caption: qtyCaption,
            valueLabel: quantityLabel,
            identifier: "trade_shares_field_row"
        )
        qtyRowButton.addTarget(self, action: #selector(didTapSharesRow), for: .touchUpInside)

        limitCaption.font = Theme.Font.small
        limitCaption.textColor = Theme.Color.textSecondary
        limitCaption.adjustsFontForContentSizeCategory = true
        limitCaption.text = "Limit Price ($)"

        limitPriceValueLabel.font = Theme.Font.dataStrong
        limitPriceValueLabel.textColor = Theme.Color.textPrimary
        limitPriceValueLabel.adjustsFontForContentSizeCategory = true
        limitPriceValueLabel.accessibilityIdentifier = "trade_limit_price_label"

        configureInputRow(
            control: limitPriceRowButton,
            caption: limitCaption,
            valueLabel: limitPriceValueLabel,
            identifier: "trade_limit_price_field_row"
        )
        limitPriceRowButton.addTarget(self, action: #selector(didTapLimitPriceRow), for: .touchUpInside)
        limitPriceRowButton.isHidden = true

        let estCaption = UILabel()
        estCaption.font = Theme.Font.small
        estCaption.textColor = Theme.Color.textSecondary
        estCaption.adjustsFontForContentSizeCategory = true
        estCaption.text = "Estimated Total"

        estimatedTotalLabel.font = Theme.Font.dataStrong
        estimatedTotalLabel.textColor = Theme.Color.textPrimary
        estimatedTotalLabel.adjustsFontForContentSizeCategory = true
        estimatedTotalLabel.accessibilityIdentifier = "trade_estimated_total_label"

        estimatedTotalLabel.numberOfLines = 0
        estRow.addArrangedSubview(estCaption)
        estRow.addArrangedSubview(estimatedTotalLabel)
        // Match the inner padding of the tappable Shares / Limit Price rows so values line up.
        estRow.isLayoutMarginsRelativeArrangement = true
        estRow.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: Theme.Space.s2, bottom: 0, trailing: Theme.Space.s2)

        balanceLabel.font = Theme.Font.small
        balanceLabel.textColor = Theme.Color.textSecondary
        balanceLabel.adjustsFontForContentSizeCategory = true

        priceLabel.font = Theme.Font.data
        priceLabel.textColor = Theme.Color.textSecondary
        priceLabel.adjustsFontForContentSizeCategory = true
        priceLabel.textAlignment = .right

        balanceLabel.numberOfLines = 0
        priceLabel.numberOfLines = 0
        balanceRow.addArrangedSubview(balanceLabel)
        balanceRow.addArrangedSubview(priceLabel)
        balanceRow.spacing = Theme.Space.s1
        balanceRow.isLayoutMarginsRelativeArrangement = true
        balanceRow.directionalLayoutMargins = estRow.directionalLayoutMargins
        updateSummaryRowAxes()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: TradeViewController, _) in
            self.updateSummaryRowAxes()
        }

        let summaryStack = UIStackView(arrangedSubviews: [qtyRowButton, limitPriceRowButton, estRow, balanceRow])
        summaryStack.axis = .vertical
        summaryStack.spacing = Theme.Space.s1
        summaryPanel.addSubview(summaryStack)
        summaryStack.pinEdges(
            to: summaryPanel,
            insets: UIEdgeInsets(top: Theme.Space.s2, left: Theme.Space.s2, bottom: Theme.Space.s2, right: Theme.Space.s2)
        )

        errorCallout.isHidden = true

        keypadView.onKeyTap = { [weak self] input in
            self?.presenter.handleKeypad(input)
        }

        confirmButton.onConfirmed = { [weak self] in
            self?.presenter.confirmOrder()
        }

        // Spare vertical space goes to this spacer — never to the header, summary rows or the
        // confirm button — which keeps the keypad and confirm button anchored at the bottom of the
        // sheet, within thumb reach. Its zero-height wish is the weakest constraint in the form.
        confirmButton.heightAnchor.constraint(equalToConstant: 56).isActive = true
        let flexibleSpacer = UIView()
        flexibleSpacer.isUserInteractionEnabled = false
        let spacerCollapses = flexibleSpacer.heightAnchor.constraint(equalToConstant: 0)
        spacerCollapses.priority = UILayoutPriority(1)
        spacerCollapses.isActive = true

        let formStack = UIStackView(arrangedSubviews: [
            headerLabel,
            orderTypeControl,
            summaryPanel,
            errorCallout,
            flexibleSpacer,
            keypadView,
            confirmButton
        ])
        formStack.axis = .vertical
        formStack.spacing = Theme.Space.s2
        orderFormContainer.addSubview(formStack)
        formStack.pinEdges(to: orderFormContainer)

        setupSuccessPanel()
    }

    private func updateSummaryRowAxes() {
        // At accessibility text sizes, caption/value pairs stack instead of truncating.
        let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        for row in [estRow, balanceRow] {
            row.axis = isAccessibilitySize ? .vertical : .horizontal
            row.distribution = isAccessibilitySize ? .fill : .equalSpacing
        }
        priceLabel.textAlignment = isAccessibilitySize ? .natural : .right
    }

    private func configureInputRow(
        control: UIControl,
        caption: UILabel,
        valueLabel: UILabel,
        identifier: String
    ) {
        control.layer.cornerRadius = Theme.Radius.sm
        control.layer.borderWidth = Theme.Border.hairline
        control.accessibilityIdentifier = identifier

        caption.isUserInteractionEnabled = false
        valueLabel.isUserInteractionEnabled = false

        let row = UIStackView(arrangedSubviews: [caption, valueLabel])
        row.axis = .horizontal
        row.alignment = .center
        row.distribution = .equalSpacing
        row.isUserInteractionEnabled = false
        control.addSubview(row)
        row.pinEdges(
            to: control,
            insets: UIEdgeInsets(top: Theme.Space.s1, left: Theme.Space.s2, bottom: Theme.Space.s1, right: Theme.Space.s2)
        )
        // A center-aligned row has no natural height limit; keep it compact so spare height
        // flows to the form's flexible spacer instead of padding this row.
        let compact = control.heightAnchor.constraint(equalToConstant: 0)
        compact.priority = UILayoutPriority(300)
        compact.isActive = true
    }

    private func setupSuccessPanel() {
        successPanel.isHidden = true
        successPanel.alpha = 0
        successPanel.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
        view.addSubview(successPanel)
        successPanel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            successPanel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Theme.Space.s4),
            successPanel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Theme.Space.s4),
            successPanel.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor)
        ])

        let cfg = UIImage.SymbolConfiguration(pointSize: 38, weight: .semibold)
        successBadge.image = UIImage(systemName: "checkmark.circle.fill", withConfiguration: cfg)
        successBadge.tintColor = Theme.Color.statusSuccess
        successBadge.contentMode = .scaleAspectFit

        successTitleLabel.font = Theme.Font.heading
        successTitleLabel.textColor = Theme.Color.textPrimary
        successTitleLabel.adjustsFontForContentSizeCategory = true
        successTitleLabel.textAlignment = .center

        successDetailLabel.font = Theme.Font.body
        successDetailLabel.textColor = Theme.Color.textSecondary
        successDetailLabel.adjustsFontForContentSizeCategory = true
        successDetailLabel.textAlignment = .center
        successDetailLabel.numberOfLines = 0

        successTotalLabel.font = Theme.Font.dataStrong
        successTotalLabel.textColor = Theme.Color.textPrimary
        successTotalLabel.adjustsFontForContentSizeCategory = true
        successTotalLabel.textAlignment = .center

        doneButton.accessibilityIdentifier = "trade_done_button"
        doneButton.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [
            successBadge,
            successTitleLabel,
            successDetailLabel,
            successTotalLabel,
            doneButton
        ])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = Theme.Space.s3

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleSuccessCardPan(_:)))
        successPanel.addGestureRecognizer(pan)

        successPanel.addSubview(stack)
        stack.pinEdges(
            to: successPanel,
            insets: UIEdgeInsets(top: Theme.Space.s6, left: Theme.Space.s4, bottom: Theme.Space.s6, right: Theme.Space.s4)
        )
        doneButton.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    @objc private func didTapSharesRow() {
        TactileFeedback.selection()
        presenter.selectInputField(.shares)
    }

    @objc private func didTapLimitPriceRow() {
        TactileFeedback.selection()
        presenter.selectInputField(.limitPrice)
    }

    @objc private func handleSuccessCardPan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: view)
        let velocity = gesture.velocity(in: view)

        switch gesture.state {
        case .changed:
            let yOffset = translation.y < 0
                ? TactilePhysics.rubberBand(offset: translation.y, limit: 48)
                : translation.y
            successPanel.transform = CGAffineTransform(translationX: 0, y: yOffset)
            let progress = min(max(yOffset / 220, 0), 1)
            successPanel.alpha = 1.0 - progress * 0.35

        case .ended, .cancelled:
            let shouldDismiss = translation.y > 90 || velocity.y > 550
            if shouldDismiss {
                let remaining = max(view.bounds.height - successPanel.frame.minY, 120)
                let normalizedY = min(max(velocity.y / remaining, 0), 12)
                TactileFeedback.impact(.light)
                TactilePhysics.spring(
                    duration: 0.32,
                    dampingRatio: 0.85,
                    initialVelocity: CGVector(dx: 0, dy: normalizedY),
                    animations: {
                        self.successPanel.transform = CGAffineTransform(translationX: 0, y: remaining)
                        self.successPanel.alpha = 0
                    },
                    completion: { _ in
                        self.presenter.dismiss()
                    }
                )
            } else {
                let dist = max(abs(translation.y), 1)
                let normalizedY = min(max(-velocity.y / dist, -6), 6)
                TactilePhysics.spring(
                    duration: 0.35,
                    dampingRatio: 0.82,
                    initialVelocity: CGVector(dx: 0, dy: normalizedY),
                    animations: {
                        self.successPanel.transform = .identity
                        self.successPanel.alpha = 1
                    }
                )
            }

        default:
            break
        }
    }

    private func bind() {
        orderTypeControl.rx.controlEvent(.touchDown)
            .subscribe(onNext: {
                TactileFeedback.prepareSelection()
            })
            .disposed(by: disposeBag)

        orderTypeControl.rx.selectedSegmentIndex
            .skip(1)
            .subscribe(onNext: { [weak self] idx in
                let types = OrderType.allCases
                guard types.indices.contains(idx) else { return }
                TactileFeedback.selection()
                self?.presenter.selectOrderType(types[idx])
            })
            .disposed(by: disposeBag)

        Driver.combineLatest(
            presenter.viewModelDriver,
            presenter.submissionErrorDriver,
            presenter.isSubmittingDriver
        )
        .drive(onNext: { [weak self] vm, submissionError, isSubmitting in
            guard let self else { return }
            let verb = vm.side == .buy ? "Buy" : "Sell"
            // The header names the action; repeating it as the nav title was redundant.
            self.headerLabel.text = "\(verb) \(vm.symbol)"
            self.priceLabel.text = "Mkt \(vm.livePriceText)"
            self.quantityLabel.text = vm.quantityText
            self.limitPriceValueLabel.text = vm.limitPriceText
            self.estimatedTotalLabel.text = vm.estimatedTotalText
            self.balanceLabel.text = vm.balanceLabelText

            let isLimit = vm.orderType == .limit
            self.limitPriceRowButton.isHidden = !isLimit
            self.updateFieldHighlight(isLimit: isLimit, activeField: vm.activeField)

            let activeError = submissionError ?? vm.validationMessage
            if let activeError {
                let wasHidden = self.errorCallout.isHidden
                self.errorCallout.configure(
                    severity: .danger,
                    title: "Cannot place order",
                    message: activeError
                )
                self.errorCallout.isHidden = false
                if wasHidden || submissionError != nil {
                    TactileFeedback.notify(.error)
                    self.errorCallout.animateTactileErrorShake()
                }
            } else {
                self.errorCallout.isHidden = true
            }

            self.confirmButton.side = vm.side
            self.confirmButton.setTitle(isSubmitting ? "Submitting..." : vm.confirmTitle)
            self.confirmButton.isEnabled = vm.canSubmit && !isSubmitting
        })
        .disposed(by: disposeBag)

        presenter.fillSummaryDriver
            .compactMap { $0 }
            .drive(onNext: { [weak self] summary in
                self?.animateToSuccessState(summary: summary)
            })
            .disposed(by: disposeBag)
    }

    private func updateFieldHighlight(isLimit: Bool, activeField: TradeInputField) {
        let activeBorder = Theme.Color.focusRing.resolvedColor(with: traitCollection).cgColor
        let subtleBorder = Theme.Color.borderSubtle.resolvedColor(with: traitCollection).cgColor
        if !isLimit {
            qtyRowButton.layer.borderColor = UIColor.clear.cgColor
            qtyRowButton.backgroundColor = .clear
            return
        }
        qtyRowButton.layer.borderColor = activeField == .shares ? activeBorder : subtleBorder
        qtyRowButton.backgroundColor = activeField == .shares ? Theme.Color.surfaceRaised : .clear
        limitPriceRowButton.layer.borderColor = activeField == .limitPrice ? activeBorder : subtleBorder
        limitPriceRowButton.backgroundColor = activeField == .limitPrice ? Theme.Color.surfaceRaised : .clear
    }

    private func animateToSuccessState(summary: TradeFillSummary) {
        guard !didShowSuccess else { return }
        didShowSuccess = true

        successTitleLabel.text = summary.title
        successDetailLabel.text = summary.detail
        successTotalLabel.text = summary.totalText
        successPanel.isHidden = false
        navigationItem.leftBarButtonItem?.isEnabled = false

        TactilePhysics.spring(
            duration: 0.42,
            dampingRatio: 0.82,
            animations: {
                self.orderFormContainer.alpha = 0
                self.successPanel.alpha = 1
                self.successPanel.transform = .identity
            },
            completion: { _ in
                self.orderFormContainer.isHidden = true
            }
        )
    }

    @objc private func didTapClose() {
        presenter.dismiss()
    }
}
