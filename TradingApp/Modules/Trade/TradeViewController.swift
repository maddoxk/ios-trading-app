import RxCocoa
import RxSwift
import UIKit

final class TradeViewController: UIViewController, TradeViewProtocol {

    private let presenter: TradePresenterProtocol
    private let disposeBag = DisposeBag()

    private let orderFormContainer = UIView()
    private let headerLabel = UILabel()
    private let orderTypeTag = MeridianTagView()
    private let priceLabel = UILabel()
    private let quantityLabel = UILabel()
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

        // Order entry container
        view.addSubview(orderFormContainer)
        orderFormContainer.pinToSafeArea(
            of: view,
            insets: UIEdgeInsets(top: Theme.Space.s2, left: Theme.Space.s4, bottom: Theme.Space.s3, right: Theme.Space.s4)
        )

        headerLabel.font = Theme.Font.heading
        headerLabel.textColor = Theme.Color.textPrimary
        headerLabel.adjustsFontForContentSizeCategory = true

        priceLabel.font = Theme.Font.data
        priceLabel.textColor = Theme.Color.textSecondary
        priceLabel.adjustsFontForContentSizeCategory = true
        priceLabel.textAlignment = .right

        let topRow = UIStackView(arrangedSubviews: [headerLabel, orderTypeTag])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = Theme.Space.s2

        // Summary panel
        let summaryPanel = MeridianPanelView()
        quantityLabel.font = Theme.Font.display
        quantityLabel.textColor = Theme.Color.textPrimary
        quantityLabel.adjustsFontForContentSizeCategory = true
        quantityLabel.accessibilityIdentifier = "trade_quantity_label"

        let qtyCaption = UILabel()
        qtyCaption.font = Theme.Font.small
        qtyCaption.textColor = Theme.Color.textSecondary
        qtyCaption.adjustsFontForContentSizeCategory = true
        qtyCaption.text = "Shares"

        let qtyRow = UIStackView(arrangedSubviews: [qtyCaption, quantityLabel])
        qtyRow.axis = .horizontal
        qtyRow.alignment = .firstBaseline
        qtyRow.distribution = .equalSpacing

        let estCaption = UILabel()
        estCaption.font = Theme.Font.small
        estCaption.textColor = Theme.Color.textSecondary
        estCaption.adjustsFontForContentSizeCategory = true
        estCaption.text = "Estimated Total"

        estimatedTotalLabel.font = Theme.Font.dataStrong
        estimatedTotalLabel.textColor = Theme.Color.textPrimary
        estimatedTotalLabel.adjustsFontForContentSizeCategory = true
        estimatedTotalLabel.accessibilityIdentifier = "trade_estimated_total_label"

        let estRow = UIStackView(arrangedSubviews: [estCaption, estimatedTotalLabel])
        estRow.axis = .horizontal
        estRow.distribution = .equalSpacing

        balanceLabel.font = Theme.Font.small
        balanceLabel.textColor = Theme.Color.textSecondary
        balanceLabel.adjustsFontForContentSizeCategory = true

        let balanceRow = UIStackView(arrangedSubviews: [balanceLabel, priceLabel])
        balanceRow.axis = .horizontal
        balanceRow.distribution = .equalSpacing

        let summaryStack = UIStackView(arrangedSubviews: [qtyRow, estRow, balanceRow])
        summaryStack.axis = .vertical
        summaryStack.spacing = Theme.Space.s1
        summaryPanel.addSubview(summaryStack)
        summaryStack.pinEdges(
            to: summaryPanel,
            insets: UIEdgeInsets(top: Theme.Space.s2, left: Theme.Space.s3, bottom: Theme.Space.s2, right: Theme.Space.s3)
        )

        errorCallout.isHidden = true

        keypadView.onKeyTap = { [weak self] input in
            self?.presenter.handleKeypad(input)
        }

        confirmButton.onConfirmed = { [weak self] in
            self?.presenter.confirmOrder()
        }

        let formStack = UIStackView(arrangedSubviews: [
            topRow,
            summaryPanel,
            errorCallout,
            keypadView,
            confirmButton
        ])
        formStack.axis = .vertical
        formStack.spacing = Theme.Space.s2
        orderFormContainer.addSubview(formStack)
        formStack.pinEdges(to: orderFormContainer)

        setupSuccessPanel()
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

        successPanel.addSubview(stack)
        stack.pinEdges(
            to: successPanel,
            insets: UIEdgeInsets(top: Theme.Space.s6, left: Theme.Space.s4, bottom: Theme.Space.s6, right: Theme.Space.s4)
        )
        doneButton.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func bind() {
        Driver.combineLatest(
            presenter.viewModelDriver,
            presenter.submissionErrorDriver,
            presenter.isSubmittingDriver
        )
        .drive(onNext: { [weak self] vm, submissionError, isSubmitting in
            guard let self else { return }
            let verb = vm.side == .buy ? "Buy" : "Sell"
            self.title = "\(verb) \(vm.symbol)"
            self.headerLabel.text = "\(verb) \(vm.symbol)"
            self.orderTypeTag.configure(text: vm.orderTypeText, intent: .neutral)
            self.priceLabel.text = "Mkt \(vm.livePriceText)"
            self.quantityLabel.text = vm.quantityText
            self.estimatedTotalLabel.text = vm.estimatedTotalText
            self.balanceLabel.text = vm.balanceLabelText

            let activeError = submissionError ?? vm.validationMessage
            if let activeError {
                self.errorCallout.configure(
                    severity: .danger,
                    title: "Cannot place order",
                    message: activeError
                )
                self.errorCallout.isHidden = false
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

    private func animateToSuccessState(summary: TradeFillSummary) {
        guard !didShowSuccess else { return }
        didShowSuccess = true

        successTitleLabel.text = summary.title
        successDetailLabel.text = summary.detail
        successTotalLabel.text = summary.totalText
        successPanel.isHidden = false
        navigationItem.leftBarButtonItem?.isEnabled = false

        let animator = UIViewPropertyAnimator(duration: 0.45, dampingRatio: 0.78) {
            self.orderFormContainer.alpha = 0
            self.successPanel.alpha = 1
            self.successPanel.transform = .identity
        }
        animator.addCompletion { _ in
            self.orderFormContainer.isHidden = true
        }
        animator.startAnimation()
    }

    @objc private func didTapClose() {
        presenter.dismiss()
    }
}
