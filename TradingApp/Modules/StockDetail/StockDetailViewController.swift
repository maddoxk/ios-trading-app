import RxCocoa
import RxSwift
import UIKit

final class StockDetailViewController: UIViewController, StockDetailViewProtocol {

    private let presenter: StockDetailPresenterProtocol
    private let symbol: String
    private let disposeBag = DisposeBag()

    @IBOutlet private var companyLabel: UILabel!
    @IBOutlet private var sectorTag: AppTagView!
    @IBOutlet private var statusTag: AppTagView!
    @IBOutlet private var rollingPriceLabel: RollingPriceLabel!
    @IBOutlet private var deltaTag: AppTagView!

    @IBOutlet private var chartView: CandlestickChartView!
    @IBOutlet private var rangeControl: UISegmentedControl!

    @IBOutlet private var positionPanel: AppPanelView!
    @IBOutlet private var positionHeader: AppSectionHeaderView!
    @IBOutlet private var positionSharesValue: UILabel!
    @IBOutlet private var positionAvgCostValue: UILabel!
    @IBOutlet private var positionMarketValue: UILabel!
    @IBOutlet private var positionPnLValue: UILabel!
    @IBOutlet private var statKeyLabels: [UILabel]!
    @IBOutlet private var statValueLabels: [UILabel]!

    @IBOutlet private var alertsPanel: AppPanelView!
    @IBOutlet private var alertsHeader: AppSectionHeaderView!
    @IBOutlet private var alertsListStack: UIStackView!

    @IBOutlet private var actionBar: UIView!
    @IBOutlet private var topRule: UIView!
    @IBOutlet private var buyButton: AppButton!
    @IBOutlet private var sellButton: AppButton!
    @IBOutlet private var sellHintLabel: UILabel!

    private let candlestickInfoButton = AppInfoButton(key: .candlestick)
    private let averageCostInfoButton = AppInfoButton(key: .averageCost)
    private let aboutCard = StockAboutCardView()

    init?(coder: NSCoder, symbol: String, presenter: StockDetailPresenterProtocol) {
        self.symbol = symbol
        self.presenter = presenter
        super.init(coder: coder)
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(coder:symbol:presenter:)")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        bind()
    }

    private func setupUI() {
        title = symbol
        view.backgroundColor = Theme.Color.surfaceGround

        let alertButton = navigationItem.rightBarButtonItem
        alertButton?.accessibilityLabel = "Create price alert for \(symbol)"
        alertButton?.accessibilityIdentifier = "stock_detail_alert_button"

        actionBar.backgroundColor = Theme.Color.surfacePanel
        topRule.backgroundColor = Theme.Color.borderDefault

        companyLabel.font = Theme.Font.heading
        companyLabel.textColor = Theme.Color.textPrimary
        companyLabel.adjustsFontForContentSizeCategory = true
        companyLabel.text = nil

        rollingPriceLabel.accessibilityIdentifier = "stock_detail_price_label"

        chartView.onScrubChanged = { [weak self] candle in
            self?.presenter.scrub(candle: candle)
        }

        rangeControl.backgroundColor = Theme.Color.surfaceRaised
        rangeControl.selectedSegmentTintColor = Theme.Color.actionPrimary
        rangeControl.setTitleTextAttributes([
            .foregroundColor: Theme.Color.textSecondary,
            .font: Theme.Font.dataStrong
        ], for: .normal)
        rangeControl.setTitleTextAttributes([
            .foregroundColor: Theme.Color.textOnAction,
            .font: Theme.Font.dataStrong
        ], for: .selected)
        rangeControl.accessibilityIdentifier = "stock_detail_range_picker"

        positionHeader.configure(title: "Your Position")
        for label in statKeyLabels {
            label.font = Theme.Font.small
            label.textColor = Theme.Color.textSecondary
            label.adjustsFontForContentSizeCategory = true
        }
        for label in statValueLabels {
            label.font = Theme.Font.dataStrong
            label.textColor = Theme.Color.textPrimary
            label.adjustsFontForContentSizeCategory = true
            label.text = nil
        }

        alertsHeader.configure(title: "Active Price Alerts")
        installInfoButtons()
        installAboutCard()

        buyButton.variant = .primary
        buyButton.setTitle("Buy \(symbol)", for: .normal)
        buyButton.accessibilityIdentifier = "stock_detail_buy_button"
        sellButton.variant = .danger
        sellButton.setTitle("Sell \(symbol)", for: .normal)
        sellButton.accessibilityIdentifier = "stock_detail_sell_button"

        sellHintLabel.font = Theme.Font.small
        sellHintLabel.textColor = Theme.Color.textSecondary
        sellHintLabel.adjustsFontForContentSizeCategory = true
        sellHintLabel.text = nil
    }

    /// Inserted in code, matching the Trade sheet: the chart explainer sits beside the range
    /// picker and the average cost explainer beside its caption.
    private func installInfoButtons() {
        if let contentStack = rangeControl.superview as? UIStackView,
           let index = contentStack.arrangedSubviews.firstIndex(of: rangeControl) {
            contentStack.removeArrangedSubview(rangeControl)
            let pickerRow = UIStackView(arrangedSubviews: [rangeControl, candlestickInfoButton])
            pickerRow.axis = .horizontal
            pickerRow.alignment = .center
            pickerRow.spacing = Theme.Space.s1
            contentStack.insertArrangedSubview(pickerRow, at: index)
        }

        if let avgRow = positionAvgCostValue.superview as? UIStackView,
           let caption = avgRow.arrangedSubviews.first,
           caption !== positionAvgCostValue {
            avgRow.removeArrangedSubview(caption)
            avgRow.insertArrangedSubview(AppInfoButton.captionRow(caption, button: averageCostInfoButton), at: 0)
            avgRow.alignment = .center
        }

        for button in [candlestickInfoButton, averageCostInfoButton] {
            button.addTarget(self, action: #selector(didTapInfo(_:)), for: .touchUpInside)
        }
    }

    /// Appended in code after the position and alerts cards, so the price, chart and trade
    /// buttons stay where they are. Hidden until the presenter sends a profile.
    private func installAboutCard() {
        guard let contentStack = alertsPanel.superview as? UIStackView else {
            assertionFailure("The alerts panel must sit in Stock Detail's content stack to anchor the About card")
            return
        }
        aboutCard.isHidden = true
        contentStack.addArrangedSubview(aboutCard)
        aboutCard.infoButton.addTarget(self, action: #selector(didTapInfo(_:)), for: .touchUpInside)
    }

    @objc private func didTapInfo(_ sender: AppInfoButton) {
        presenter.didTapInfo(sender.key)
    }

    @IBAction private func didTapAlert(_ sender: UIBarButtonItem) {
        TactileFeedback.impact(.light)
        presenter.didTapAlertButton()
    }

    @IBAction private func didTapBuy(_ sender: AppButton) {
        presenter.didTapBuy()
    }

    @IBAction private func didTapSell(_ sender: AppButton) {
        presenter.didTapSell()
    }

    private func renderAlerts(_ alerts: [PriceAlertRecord]) {
        alertsListStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        alertsPanel.isHidden = alerts.isEmpty
        for alert in alerts {
            let tag = AppTagView()
            tag.configure(
                text: "\(alert.direction.label.uppercased()) \(Formatters.currency(alert.targetPrice))",
                intent: .accent,
                showDot: true
            )
            let deleteBtn = AppButton(title: "Remove", variant: .minimal)
            deleteBtn.rx.tap
                .take(1)
                .subscribe(onNext: { [weak self] in
                    TactileFeedback.impact(.light)
                    self?.presenter.deleteAlert(id: alert.id)
                })
                .disposed(by: disposeBag)

            let row = UIStackView(arrangedSubviews: [tag, UIView(), deleteBtn])
            row.axis = .horizontal
            row.alignment = .center
            alertsListStack.addArrangedSubview(row)
        }
    }

    private func bind() {
        presenter.headerDriver
            .drive(onNext: { [weak self] vm in
                guard let self else { return }
                self.companyLabel.text = vm.companyName
                self.sectorTag.configure(text: vm.sector, intent: .neutral)
                let isScrub = vm.statusBadgeText.hasPrefix("Scrub")
                self.statusTag.configure(
                    text: vm.statusBadgeText,
                    intent: isScrub ? .accent : .success,
                    showDot: true
                )
                self.rollingPriceLabel.setPrice(text: vm.priceText, numericValue: vm.priceDecimal)
                self.rollingPriceLabel.accessibilityLabel = vm.accessibilityPriceLabel
                self.deltaTag.configure(
                    text: vm.deltaText,
                    intent: vm.isPositive ? .marketUp : .marketDown
                )
            })
            .disposed(by: disposeBag)

        presenter.candlesDriver
            .drive(onNext: { [weak self] candles in
                self?.chartView.update(candles: candles)
            })
            .disposed(by: disposeBag)

        presenter.positionSummaryDriver
            .drive(onNext: { [weak self] summary in
                guard let self else { return }
                guard let summary else {
                    self.positionPanel.isHidden = true
                    return
                }
                self.positionPanel.isHidden = false
                self.positionSharesValue.text = summary.sharesText
                self.positionAvgCostValue.text = summary.avgCostText
                self.positionMarketValue.text = summary.marketValueText
                self.positionPnLValue.text = summary.totalPnLText
                self.positionPnLValue.textColor = summary.isPositive
                    ? Theme.Color.marketUpText
                    : Theme.Color.marketDownText
            })
            .disposed(by: disposeBag)

        presenter.canSellDriver
            .drive(sellButton.rx.isEnabled)
            .disposed(by: disposeBag)

        presenter.activeAlertsDriver
            .drive(onNext: { [weak self] alerts in
                self?.renderAlerts(alerts)
            })
            .disposed(by: disposeBag)

        presenter.aboutDriver
            .drive(onNext: { [weak self] about in
                guard let self else { return }
                if let about { self.aboutCard.configure(with: about) }
                self.aboutCard.isHidden = (about == nil)
            })
            .disposed(by: disposeBag)

        presenter.sellHintDriver
            .drive(onNext: { [weak self] hint in
                self?.sellHintLabel.text = hint
                self?.sellHintLabel.isHidden = (hint == nil)
            })
            .disposed(by: disposeBag)

        rangeControl.rx.controlEvent(.touchDown)
            .subscribe(onNext: {
                TactileFeedback.prepareSelection()
            })
            .disposed(by: disposeBag)

        rangeControl.rx.selectedSegmentIndex
            .skip(1)
            .subscribe(onNext: { [weak self] index in
                let ranges = ChartRange.allCases
                guard ranges.indices.contains(index) else { return }
                TactileFeedback.selection()
                self?.presenter.selectRange(ranges[index])
            })
            .disposed(by: disposeBag)
    }
}
