import RxCocoa
import RxRelay
import RxSwift
import UIKit

/// Sheet for creating a price alert (`Above` or `Below` target) backed by RxSwift + Core Data.
final class PriceAlertSheetViewController: UIViewController {

    private let symbol: String
    private let marketSimulator: MarketSimulatorProtocol
    private let repository: PortfolioRepositoryProtocol
    private let notificationDeliverer: AlertNotificationDelivering
    private let disposeBag = DisposeBag()

    private let directionControl = UISegmentedControl(items: AlertDirection.allCases.map(\.label))
    private let currentPriceLabel = UILabel()
    private let targetPriceLabel = UILabel()
    private let errorCallout = MeridianCalloutView()
    private let keypadView = KeypadView()
    private let saveButton = MeridianButton(title: "Set Price Alert", variant: .primary)

    private let targetInputRelay = BehaviorRelay<String>(value: "")
    private let directionRelay = BehaviorRelay<AlertDirection>(value: .above)

    init(
        symbol: String,
        marketSimulator: MarketSimulatorProtocol,
        repository: PortfolioRepositoryProtocol,
        notificationDeliverer: AlertNotificationDelivering
    ) {
        self.symbol = symbol
        self.marketSimulator = marketSimulator
        self.repository = repository
        self.notificationDeliverer = notificationDeliverer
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
        title = "\(symbol) Price Alert"
        view.backgroundColor = Theme.Color.surfaceGround

        let close = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(didTapCancel))
        close.accessibilityIdentifier = "alert_cancel_button"
        navigationItem.leftBarButtonItem = close

        if let initialPrice = marketSimulator.currentQuote(for: symbol)?.price {
            let suggested = (initialPrice * Decimal(string: "1.02")!).rounded(scale: 2)
            targetInputRelay.accept(String(format: "%.2f", suggested.doubleValue))
        } else {
            targetInputRelay.accept("0")
        }

        directionControl.selectedSegmentIndex = 0
        directionControl.backgroundColor = Theme.Color.surfaceRaised
        directionControl.selectedSegmentTintColor = Theme.Color.actionPrimary
        directionControl.setTitleTextAttributes([
            .foregroundColor: Theme.Color.textSecondary,
            .font: Theme.Font.dataStrong
        ], for: .normal)
        directionControl.setTitleTextAttributes([
            .foregroundColor: Theme.Color.textOnAction,
            .font: Theme.Font.dataStrong
        ], for: .selected)
        directionControl.accessibilityIdentifier = "alert_direction_picker"

        let summaryPanel = MeridianPanelView()
        let currentCaption = UILabel()
        currentCaption.font = Theme.Font.small
        currentCaption.textColor = Theme.Color.textSecondary
        currentCaption.adjustsFontForContentSizeCategory = true
        currentCaption.text = "Current Price"

        currentPriceLabel.font = Theme.Font.dataStrong
        currentPriceLabel.textColor = Theme.Color.textPrimary
        currentPriceLabel.adjustsFontForContentSizeCategory = true

        let currentRow = UIStackView(arrangedSubviews: [currentCaption, currentPriceLabel])
        currentRow.axis = .horizontal
        currentRow.distribution = .equalSpacing

        let targetCaption = UILabel()
        targetCaption.font = Theme.Font.small
        targetCaption.textColor = Theme.Color.textSecondary
        targetCaption.adjustsFontForContentSizeCategory = true
        targetCaption.text = "Target Price ($)"

        targetPriceLabel.font = Theme.Font.heading
        targetPriceLabel.textColor = Theme.Color.textPrimary
        targetPriceLabel.adjustsFontForContentSizeCategory = true
        targetPriceLabel.accessibilityIdentifier = "alert_target_price_label"

        let targetRow = UIStackView(arrangedSubviews: [targetCaption, targetPriceLabel])
        targetRow.axis = .horizontal
        targetRow.alignment = .center
        targetRow.distribution = .equalSpacing

        let panelStack = UIStackView(arrangedSubviews: [currentRow, targetRow])
        panelStack.axis = .vertical
        panelStack.spacing = Theme.Space.s2
        summaryPanel.addSubview(panelStack)
        panelStack.pinEdges(
            to: summaryPanel,
            insets: UIEdgeInsets(top: Theme.Space.s3, left: Theme.Space.s3, bottom: Theme.Space.s3, right: Theme.Space.s3)
        )

        errorCallout.isHidden = true

        keypadView.onKeyTap = { [weak self] input in
            self?.handleKeypad(input)
        }

        saveButton.accessibilityIdentifier = "alert_save_button"

        let mainStack = UIStackView(arrangedSubviews: [
            directionControl,
            summaryPanel,
            errorCallout,
            keypadView,
            saveButton
        ])
        mainStack.axis = .vertical
        mainStack.spacing = Theme.Space.s2
        view.addSubview(mainStack)
        mainStack.pinToSafeArea(
            of: view,
            insets: UIEdgeInsets(top: Theme.Space.s2, left: Theme.Space.s4, bottom: Theme.Space.s3, right: Theme.Space.s4)
        )
    }

    private func bind() {
        if let ticker = marketSimulator.ticker(for: symbol) {
            marketSimulator.quote(for: ticker)
                .map { Formatters.currency($0.price) }
                .asDriver(onErrorJustReturn: "—")
                .drive(currentPriceLabel.rx.text)
                .disposed(by: disposeBag)
        }

        directionControl.rx.controlEvent(.touchDown)
            .subscribe(onNext: { TactileFeedback.prepareSelection() })
            .disposed(by: disposeBag)

        directionControl.rx.selectedSegmentIndex
            .skip(1)
            .subscribe(onNext: { [weak self] idx in
                let dirs = AlertDirection.allCases
                guard dirs.indices.contains(idx) else { return }
                TactileFeedback.selection()
                self?.directionRelay.accept(dirs[idx])
            })
            .disposed(by: disposeBag)

        targetInputRelay.asDriver()
            .drive(onNext: { [weak self] raw in
                let display = raw.isEmpty ? "0" : raw
                self?.targetPriceLabel.text = "$\(display)"
                let value = Decimal(string: raw) ?? .zero
                self?.saveButton.isEnabled = value > .zero
            })
            .disposed(by: disposeBag)

        saveButton.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.saveAlert()
            })
            .disposed(by: disposeBag)
    }

    private func handleKeypad(_ input: KeypadInput) {
        errorCallout.isHidden = true
        var current = targetInputRelay.value.isEmpty ? "0" : targetInputRelay.value
        switch input {
        case .digit(let d):
            if current == "0" {
                current = d
            } else {
                if let dotIdx = current.firstIndex(of: ".") {
                    let decimals = current.distance(from: dotIdx, to: current.endIndex) - 1
                    guard decimals < 2 else { return }
                }
                guard current.count < 8 else { return }
                current.append(d)
            }
        case .decimalPoint:
            guard !current.contains(".") else { return }
            current.append(".")
        case .backspace:
            current = current.count <= 1 ? "0" : String(current.dropLast())
        }
        targetInputRelay.accept(current)
    }

    private func saveAlert() {
        guard let price = Decimal(string: targetInputRelay.value), price > .zero else {
            errorCallout.configure(
                severity: .danger,
                title: "Invalid target price",
                message: TradeError.invalidPrice.localizedDescription
            )
            errorCallout.isHidden = false
            TactileFeedback.notify(.error)
            errorCallout.animateTactileErrorShake()
            return
        }

        notificationDeliverer.requestAuthorizationIfNeeded()
        saveButton.displayState = .loading
        repository.createPriceAlert(symbol: symbol, targetPrice: price, direction: directionRelay.value)
            .observe(on: MainScheduler.instance)
            .subscribe(
                onSuccess: { [weak self] _ in
                    TactileFeedback.notify(.success)
                    self?.dismiss(animated: true)
                },
                onFailure: { [weak self] error in
                    self?.saveButton.displayState = .normal
                    self?.errorCallout.configure(
                        severity: .danger,
                        title: "Could not save alert",
                        message: error.localizedDescription
                    )
                    self?.errorCallout.isHidden = false
                    TactileFeedback.notify(.error)
                }
            )
            .disposed(by: disposeBag)
    }

    @objc private func didTapCancel() {
        dismiss(animated: true)
    }
}
