import RxCocoa
import RxSwift
import UIKit

final class TradeViewController: UIViewController, TradeViewProtocol, SheetFittingHeightProviding {

    private let presenter: TradePresenterProtocol
    private let disposeBag = DisposeBag()

    @IBOutlet private var orderFormContainer: UIView!
    @IBOutlet private var formStack: UIStackView!
    @IBOutlet private var headerLabel: UILabel!
    @IBOutlet private var orderTypeControl: UISegmentedControl!
    @IBOutlet private var entryRow: UIStackView!
    @IBOutlet private var entryModeControl: UISegmentedControl!
    @IBOutlet private var entryModeNoteLabel: UILabel!
    @IBOutlet private var sellAllButton: AppButton!
    @IBOutlet private var summaryPanel: AppPanelView!
    @IBOutlet private var priceLabel: UILabel!

    @IBOutlet private var qtyRowButton: UIControl!
    @IBOutlet private var qtyCaption: UILabel!
    @IBOutlet private var quantityLabel: UILabel!

    @IBOutlet private var estimateStack: UIStackView!
    @IBOutlet private var estimateLabel: UILabel!
    @IBOutlet private var estimateNoteLabel: UILabel!

    @IBOutlet private var limitPriceRowButton: UIControl!
    @IBOutlet private var limitCaption: UILabel!
    @IBOutlet private var limitPriceValueLabel: UILabel!

    @IBOutlet private var estRow: UIStackView!
    @IBOutlet private var estCaption: UILabel!
    @IBOutlet private var balanceRow: UIStackView!
    @IBOutlet private var estimatedTotalLabel: UILabel!
    @IBOutlet private var balanceLabel: UILabel!
    @IBOutlet private var errorCallout: AppCalloutView!
    @IBOutlet private var keypadView: KeypadView!
    @IBOutlet private var confirmButton: HoldConfirmButton!

    @IBOutlet private var successPanel: AppPanelView!
    @IBOutlet private var successBadge: UIImageView!
    @IBOutlet private var successTitleLabel: UILabel!
    @IBOutlet private var successDetailLabel: UILabel!
    @IBOutlet private var successTotalLabel: UILabel!
    @IBOutlet private var successNoteLabel: UILabel!
    @IBOutlet private var doneButton: AppButton!

    private var didShowSuccess = false
    /// Last view model drawn, so trait changes can re-resolve layer colors without a new emission.
    private var lastViewModel: TradeViewModel?
    /// Last height reported to the sheet detent, so layout passes only invalidate it on real changes.
    private var lastFittingHeight: CGFloat = 0

    /// Space above and below the form inside the scroll view (`Trade.storyboard` c-23 / c-26).
    private static let formVerticalInsets: CGFloat = 4 + 8
    /// Leading + trailing inset of the form inside the scroll view (c-24 / c-25).
    private static let formHorizontalInsets: CGFloat = 16 + 16

    private let orderTypeInfoButton = AppInfoButton(key: .orderType)
    private let estimatedTotalInfoButton = AppInfoButton(key: .estimatedTotal)
    private let buyingPowerInfoButton = AppInfoButton(key: .buyingPower)
    private let fractionalSharesInfoButton = AppInfoButton(key: .fractionalShares)

    init?(coder: NSCoder, presenter: TradePresenterProtocol) {
        self.presenter = presenter
        super.init(coder: coder)
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(coder:presenter:)")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        bind()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Re-fit the sheet when the form's height changes: Amount mode's estimate, an error,
        // Sell All, the limit row, or Dynamic Type. Keeps the confirm button on screen.
        let height = fittingSheetHeight()
        guard abs(height - lastFittingHeight) > 0.5 else { return }
        lastFittingHeight = height
        guard let sheet = navigationController?.sheetPresentationController ?? sheetPresentationController else { return }
        if UIAccessibility.isReduceMotionEnabled || viewIfLoaded?.window == nil {
            sheet.invalidateDetents()
        } else {
            sheet.animateChanges { sheet.invalidateDetents() }
        }
    }

    /// Height the whole order form needs, confirm button included, at the current width and text
    /// size, plus the navigation bar. The sheet detent excludes the bottom safe area, so it isn't added.
    func fittingSheetHeight() -> CGFloat {
        loadViewIfNeeded()
        let viewWidth = view.bounds.width > 0 ? view.bounds.width : (view.window?.bounds.width ?? 390)
        let form = formStack.systemLayoutSizeFitting(
            CGSize(width: max(viewWidth - Self.formHorizontalInsets, 1), height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        // Before the first layout the safe area is zero; the nav bar's own height stands in.
        let navBarHeight = navigationController?.navigationBar.frame.height ?? 0
        let topChrome = max(view.safeAreaInsets.top, navBarHeight, 44)
        return ceil(form.height + Self.formVerticalInsets + topChrome)
    }

    private func setupUI() {
        view.backgroundColor = Theme.Color.surfaceGround
        orderFormContainer.superview?.accessibilityIdentifier = "trade_form_scroll"
        navigationItem.leftBarButtonItem?.accessibilityIdentifier = "trade_cancel_button"

        headerLabel.font = Theme.Font.heading
        headerLabel.textColor = Theme.Color.textPrimary
        headerLabel.adjustsFontForContentSizeCategory = true
        headerLabel.accessibilityTraits.insert(.header)
        headerLabel.text = nil

        style(segmentedControl: orderTypeControl)
        orderTypeControl.accessibilityIdentifier = "trade_order_type_picker"

        style(segmentedControl: entryModeControl)
        entryModeControl.accessibilityIdentifier = "trade_entry_mode_control"
        entryModeControl.accessibilityLabel = "Enter shares or a dollar amount"
        entryModeControl.setContentHuggingPriority(.defaultLow, for: .horizontal)
        style(caption: entryModeNoteLabel)
        entryModeNoteLabel.numberOfLines = 0
        entryModeNoteLabel.accessibilityIdentifier = "trade_entry_mode_note"

        sellAllButton.variant = .secondary
        sellAllButton.accessibilityIdentifier = "trade_sell_all_button"
        sellAllButton.accessibilityLabel = "Sell All"
        sellAllButton.setContentHuggingPriority(.required, for: .horizontal)
        sellAllButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        estimateLabel.font = Theme.Font.dataStrong
        estimateLabel.textColor = Theme.Color.textPrimary
        estimateLabel.adjustsFontForContentSizeCategory = true
        estimateLabel.numberOfLines = 0
        estimateLabel.accessibilityIdentifier = "trade_amount_estimate_label"
        style(caption: estimateNoteLabel)
        estimateNoteLabel.numberOfLines = 0
        estimateNoteLabel.accessibilityIdentifier = "trade_amount_estimate_note"
        estimateStack.isLayoutMarginsRelativeArrangement = true
        estimateStack.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: 0, leading: Theme.Space.s2, bottom: Theme.Space.s1, trailing: Theme.Space.s2
        )

        style(caption: qtyCaption)
        style(value: quantityLabel, font: Theme.Font.heading, identifier: "trade_quantity_label")
        style(inputRow: qtyRowButton, identifier: "trade_shares_field_row")

        style(caption: limitCaption)
        style(value: limitPriceValueLabel, font: Theme.Font.dataStrong, identifier: "trade_limit_price_label")
        style(inputRow: limitPriceRowButton, identifier: "trade_limit_price_field_row")

        style(caption: estCaption)
        style(value: estimatedTotalLabel, font: Theme.Font.dataStrong, identifier: "trade_estimated_total_label")
        // Match the inner padding of the tappable Shares / Limit Price rows so values line up.
        for row in [estRow!, balanceRow!] {
            row.isLayoutMarginsRelativeArrangement = true
            row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: Theme.Space.s2, bottom: 0, trailing: Theme.Space.s2)
        }

        style(caption: balanceLabel)
        balanceLabel.text = nil
        priceLabel.font = Theme.Font.data
        priceLabel.textColor = Theme.Color.textSecondary
        priceLabel.adjustsFontForContentSizeCategory = true
        priceLabel.text = nil

        installInfoButtons()
        updateSummaryRowAxes()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: TradeViewController, _) in
            self.updateSummaryRowAxes()
            self.view.setNeedsLayout()
        }
        // Layer border colors are resolved CGColors: re-resolve them on light/dark changes, since
        // the view model (deduplicated) may not emit again.
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: TradeViewController, _) in
            guard let vm = self.lastViewModel else { return }
            self.updateFieldHighlight(isLimit: vm.orderType == .limit, activeField: vm.activeField)
        }

        keypadView.onKeyTap = { [weak self] input in
            self?.presenter.handleKeypad(input)
        }

        confirmButton.onConfirmed = { [weak self] in
            self?.presenter.confirmOrder()
        }

        setupSuccessPanel()
    }

    /// Info buttons are inserted in code (rather than the storyboard) so the 44pt targets and
    /// caption rows are built the same way on every screen.
    private func installInfoButtons() {
        if let formStack = orderTypeControl.superview as? UIStackView,
           let index = formStack.arrangedSubviews.firstIndex(of: orderTypeControl) {
            formStack.removeArrangedSubview(orderTypeControl)
            let pickerRow = UIStackView(arrangedSubviews: [orderTypeControl, orderTypeInfoButton])
            pickerRow.axis = .horizontal
            pickerRow.alignment = .center
            pickerRow.spacing = Theme.Space.s1
            formStack.insertArrangedSubview(pickerRow, at: index)
        }

        estCaption.numberOfLines = 0
        wrap(caption: estCaption, in: estRow, with: estimatedTotalInfoButton)
        wrap(caption: balanceLabel, in: balanceRow, with: buyingPowerInfoButton)
        wrap(caption: estimateLabel, in: estimateStack, with: fractionalSharesInfoButton)
        // The 44pt info targets already pad these rows, so drop the extra gap between them.
        (estRow.superview as? UIStackView)?.setCustomSpacing(0, after: estRow)

        for button in [orderTypeInfoButton, estimatedTotalInfoButton, buyingPowerInfoButton, fractionalSharesInfoButton] {
            button.addTarget(self, action: #selector(didTapInfo(_:)), for: .touchUpInside)
        }
    }

    private func wrap(caption: UILabel, in row: UIStackView, with button: AppInfoButton) {
        guard let index = row.arrangedSubviews.firstIndex(of: caption) else { return }
        row.removeArrangedSubview(caption)
        row.insertArrangedSubview(AppInfoButton.captionRow(caption, button: button), at: index)
    }

    @objc private func didTapInfo(_ sender: AppInfoButton) {
        presenter.didTapInfo(sender.key)
    }

    private func style(segmentedControl control: UISegmentedControl) {
        control.backgroundColor = Theme.Color.surfaceRaised
        control.selectedSegmentTintColor = Theme.Color.actionPrimary
        control.setTitleTextAttributes([
            .foregroundColor: Theme.Color.textSecondary,
            .font: Theme.Font.dataStrong
        ], for: .normal)
        control.setTitleTextAttributes([
            .foregroundColor: Theme.Color.textOnAction,
            .font: Theme.Font.dataStrong
        ], for: .selected)
    }

    private func style(caption: UILabel) {
        caption.font = Theme.Font.small
        caption.textColor = Theme.Color.textSecondary
        caption.adjustsFontForContentSizeCategory = true
    }

    private func style(value: UILabel, font: UIFont, identifier: String) {
        value.font = font
        value.textColor = Theme.Color.textPrimary
        value.adjustsFontForContentSizeCategory = true
        value.accessibilityIdentifier = identifier
    }

    private func style(inputRow: UIControl, identifier: String) {
        inputRow.layer.cornerRadius = Theme.Radius.sm
        inputRow.layer.borderWidth = Theme.Border.hairline
        inputRow.accessibilityIdentifier = identifier
    }

    private func updateSummaryRowAxes() {
        // At accessibility text sizes, caption/value pairs stack instead of truncating.
        let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        for row in [estRow!, balanceRow!] {
            row.axis = isAccessibilitySize ? .vertical : .horizontal
            row.distribution = isAccessibilitySize ? .fill : .equalSpacing
            // Leading alignment keeps each info icon next to its caption instead of the far edge.
            row.alignment = isAccessibilitySize ? .leading : .center
        }
        priceLabel.textAlignment = isAccessibilitySize ? .natural : .right
        // The Shares / Amount toggle and Sell All stack so neither truncates at large sizes.
        entryRow.axis = isAccessibilitySize ? .vertical : .horizontal
        entryRow.alignment = isAccessibilitySize ? .fill : .center
    }

    private func setupSuccessPanel() {
        successPanel.alpha = 0
        successPanel.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)

        let cfg = UIImage.SymbolConfiguration(pointSize: 38, weight: .semibold)
        successBadge.image = UIImage(systemName: "checkmark.circle.fill", withConfiguration: cfg)
        successBadge.tintColor = Theme.Color.statusSuccess

        for (label, font, color) in [
            (successTitleLabel, Theme.Font.heading, Theme.Color.textPrimary),
            (successDetailLabel, Theme.Font.body, Theme.Color.textSecondary),
            (successTotalLabel, Theme.Font.dataStrong, Theme.Color.textPrimary),
            (successNoteLabel, Theme.Font.small, Theme.Color.textSecondary)
        ] {
            label?.font = font
            label?.textColor = color
            label?.adjustsFontForContentSizeCategory = true
        }

        doneButton.accessibilityIdentifier = "trade_done_button"

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleSuccessCardPan(_:)))
        successPanel.addGestureRecognizer(pan)
    }

    @IBAction private func didTapSharesRow(_ sender: UIControl) {
        TactileFeedback.selection()
        presenter.selectInputField(.shares)
    }

    @IBAction private func didTapSellAll(_ sender: UIControl) {
        TactileFeedback.selection()
        presenter.sellAll()
    }

    @IBAction private func didTapLimitPriceRow(_ sender: UIControl) {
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

        entryModeControl.rx.controlEvent(.touchDown)
            .subscribe(onNext: {
                TactileFeedback.prepareSelection()
            })
            .disposed(by: disposeBag)

        entryModeControl.rx.selectedSegmentIndex
            .skip(1)
            .subscribe(onNext: { [weak self] idx in
                let modes = TradeEntryMode.allCases
                guard modes.indices.contains(idx) else { return }
                TactileFeedback.selection()
                self?.presenter.selectEntryMode(modes[idx])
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
            self.qtyCaption.text = vm.quantityCaption
            self.quantityLabel.text = vm.quantityText
            self.quantityLabel.accessibilityLabel = vm.quantityAccessibilityLabel
            self.applyEntryMode(vm)
            self.limitPriceValueLabel.text = vm.limitPriceText
            self.estimatedTotalLabel.text = vm.estimatedTotalText
            self.balanceLabel.text = vm.balanceLabelText
            // Sell orders show shares owned here, not buying power.
            self.buyingPowerInfoButton.isHidden = vm.side != .buy

            let isLimit = vm.orderType == .limit
            self.limitPriceRowButton.isHidden = !isLimit
            self.updateFieldHighlight(isLimit: isLimit, activeField: vm.activeField)
            self.lastViewModel = vm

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

    /// Keeps the toggle, estimate and Sell All in step with the presenter. Setting
    /// `selectedSegmentIndex` in code doesn't fire `.valueChanged`, so this never loops back.
    private func applyEntryMode(_ vm: TradeViewModel) {
        let index = TradeEntryMode.allCases.firstIndex(of: vm.entryMode) ?? 0
        if entryModeControl.selectedSegmentIndex != index {
            entryModeControl.selectedSegmentIndex = index
        }
        entryModeControl.isHidden = !vm.showsEntryModeControl
        qtyRowButton.accessibilityIdentifier = vm.entryMode == .amount ? "trade_amount_field_row" : "trade_shares_field_row"
        sellAllButton.isHidden = !vm.showsSellAll
        sellAllButton.accessibilityHint = vm.sellAllAccessibilityHint
        entryRow.isHidden = entryModeControl.isHidden && sellAllButton.isHidden
        entryModeNoteLabel.text = vm.entryModeNote
        entryModeNoteLabel.isHidden = vm.entryModeNote == nil

        estimateStack.isHidden = vm.estimateText == nil
        estimateLabel.text = vm.estimateText
        estimateLabel.accessibilityLabel = vm.estimateAccessibilityLabel
        estimateNoteLabel.text = vm.estimateNote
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
        successNoteLabel.text = summary.note
        successNoteLabel.isHidden = summary.note == nil
        successNoteLabel.accessibilityIdentifier = "trade_fill_note"
        successTotalLabel.accessibilityIdentifier = "trade_fill_total"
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

    @IBAction private func didTapClose(_ sender: Any) {
        presenter.dismiss()
    }
}
