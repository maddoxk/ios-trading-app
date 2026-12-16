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

    @IBOutlet private var directionControl: UISegmentedControl!
    @IBOutlet private var currentCaption: UILabel!
    @IBOutlet private var currentPriceLabel: UILabel!
    @IBOutlet private var targetCaption: UILabel!
    @IBOutlet private var targetPriceLabel: UILabel!
    @IBOutlet private var errorCallout: MeridianCalloutView!
    @IBOutlet private var keypadView: KeypadView!
    @IBOutlet private var saveButton: MeridianButton!

    private let targetInputRelay = BehaviorRelay<String>(value: "")
    /// True while the target still holds the auto-suggested price, so typing replaces it.
    private var targetIsSuggested = false
    private let directionRelay = BehaviorRelay<AlertDirection>(value: .above)

    init?(
        coder: NSCoder,
        symbol: String,
        marketSimulator: MarketSimulatorProtocol,
        repository: PortfolioRepositoryProtocol,
        notificationDeliverer: AlertNotificationDelivering
    ) {
        self.symbol = symbol
        self.marketSimulator = marketSimulator
        self.repository = repository
        self.notificationDeliverer = notificationDeliverer
        super.init(coder: coder)
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(coder:symbol:marketSimulator:repository:notificationDeliverer:)")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        bind()
    }

    private func setupUI() {
        title = "\(symbol) Price Alert"
        view.backgroundColor = Theme.Color.surfaceGround

        navigationItem.leftBarButtonItem?.accessibilityIdentifier = "alert_cancel_button"

        if let initialPrice = marketSimulator.currentQuote(for: symbol)?.price {
            let suggested = (initialPrice * Decimal(string: "1.02")!).rounded(scale: 2)
            targetInputRelay.accept(String(format: "%.2f", suggested.doubleValue))
            targetIsSuggested = true
        } else {
            targetInputRelay.accept("0")
        }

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

        for caption in [currentCaption, targetCaption] {
            caption?.font = Theme.Font.small
            caption?.textColor = Theme.Color.textSecondary
            caption?.adjustsFontForContentSizeCategory = true
        }

        currentPriceLabel.font = Theme.Font.dataStrong
        currentPriceLabel.textColor = Theme.Color.textPrimary
        currentPriceLabel.adjustsFontForContentSizeCategory = true
        currentPriceLabel.text = nil

        targetPriceLabel.font = Theme.Font.heading
        targetPriceLabel.textColor = Theme.Color.textPrimary
        targetPriceLabel.adjustsFontForContentSizeCategory = true
        targetPriceLabel.accessibilityIdentifier = "alert_target_price_label"

        keypadView.onKeyTap = { [weak self] input in
            self?.handleKeypad(input)
        }

        saveButton.accessibilityIdentifier = "alert_save_button"
    }

    @IBAction private func didTapSave(_ sender: MeridianButton) {
        saveAlert()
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

    }

    private func handleKeypad(_ input: KeypadInput) {
        errorCallout.isHidden = true
        var buffer = KeypadEntryBuffer(
            text: targetInputRelay.value,
            maxDecimals: 2,
            maxLength: 8,
            replacesOnNextEntry: targetIsSuggested
        )
        // The suggested target is a starting point: the first digit typed replaces it.
        targetIsSuggested = false
        guard buffer.apply(input) else { return }
        targetInputRelay.accept(buffer.text)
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

    @IBAction private func didTapCancel(_ sender: UIBarButtonItem) {
        dismiss(animated: true)
    }
}
