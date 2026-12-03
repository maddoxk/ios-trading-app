import RxCocoa
import RxSwift
import UIKit

final class StockDetailViewController: UIViewController, StockDetailViewProtocol {

    private let presenter: StockDetailPresenterProtocol
    private let symbol: String
    private let disposeBag = DisposeBag()

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    private let companyLabel = UILabel()
    private let sectorTag = MeridianTagView()
    private let statusTag = MeridianTagView()
    private let rollingPriceLabel = RollingPriceLabel()
    private let deltaTag = MeridianTagView()

    private let chartView = CandlestickChartView()
    private let rangeControl = UISegmentedControl(items: ChartRange.allCases.map(\.rawValue))

    private let positionPanel = MeridianPanelView()
    private let positionSharesValue = UILabel()
    private let positionAvgCostValue = UILabel()
    private let positionMarketValue = UILabel()
    private let positionPnLValue = UILabel()

    private let alertsPanel = MeridianPanelView()
    private let alertsListStack = UIStackView()

    private let actionBar = UIView()
    private lazy var buyButton = MeridianButton(title: "Buy \(symbol)", variant: .primary)
    private lazy var sellButton = MeridianButton(title: "Sell \(symbol)", variant: .danger)
    private let sellHintLabel = UILabel()

    init(symbol: String, presenter: StockDetailPresenterProtocol) {
        self.symbol = symbol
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
        title = symbol
        view.backgroundColor = Theme.Color.surfaceGround

        let alertButton = UIBarButtonItem(
            image: UIImage(systemName: "bell.badge"),
            style: .plain,
            target: nil,
            action: nil
        )
        alertButton.accessibilityLabel = "Create price alert for \(symbol)"
        alertButton.accessibilityIdentifier = "stock_detail_alert_button"
        navigationItem.rightBarButtonItem = alertButton

        alertButton.rx.tap
            .subscribe(onNext: { [weak self] in
                TactileFeedback.impact(.light)
                self?.presenter.didTapAlertButton()
            })
            .disposed(by: disposeBag)

        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)

        actionBar.backgroundColor = Theme.Color.surfacePanel
        let topRule = UIView()
        topRule.backgroundColor = Theme.Color.borderDefault
        topRule.translatesAutoresizingMaskIntoConstraints = false
        actionBar.addSubview(topRule)
        view.addSubview(actionBar)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        actionBar.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: actionBar.topAnchor),

            actionBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            actionBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            actionBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            topRule.topAnchor.constraint(equalTo: actionBar.topAnchor),
            topRule.leadingAnchor.constraint(equalTo: actionBar.leadingAnchor),
            topRule.trailingAnchor.constraint(equalTo: actionBar.trailingAnchor),
            topRule.heightAnchor.constraint(equalToConstant: Theme.Border.hairline)
        ])

        contentStack.axis = .vertical
        contentStack.spacing = Theme.Space.s3
        scrollView.addSubview(contentStack)
        contentStack.pinEdges(
            to: scrollView.contentLayoutGuide,
            insets: UIEdgeInsets(top: Theme.Space.s4, left: Theme.Space.s4, bottom: Theme.Space.s4, right: Theme.Space.s4)
        )
        contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -(Theme.Space.s4 * 2)).isActive = true

        // Header card
        let headerPanel = MeridianPanelView()
        let headerStack = UIStackView()
        headerStack.axis = .vertical
        headerStack.alignment = .leading
        headerStack.spacing = Theme.Space.s2

        companyLabel.font = Theme.Font.heading
        companyLabel.textColor = Theme.Color.textPrimary
        companyLabel.adjustsFontForContentSizeCategory = true
        companyLabel.numberOfLines = 0

        let badgeRow = UIStackView(arrangedSubviews: [sectorTag, statusTag])
        badgeRow.axis = .horizontal
        badgeRow.spacing = Theme.Space.s2

        rollingPriceLabel.accessibilityIdentifier = "stock_detail_price_label"

        headerStack.addArrangedSubview(companyLabel)
        headerStack.addArrangedSubview(badgeRow)
        headerStack.addArrangedSubview(rollingPriceLabel)
        headerStack.addArrangedSubview(deltaTag)

        headerPanel.addSubview(headerStack)
        headerStack.pinEdges(
            to: headerPanel,
            insets: UIEdgeInsets(top: Theme.Space.s4, left: Theme.Space.s4, bottom: Theme.Space.s4, right: Theme.Space.s4)
        )
        contentStack.addArrangedSubview(headerPanel)

        // Candlestick Chart
        chartView.translatesAutoresizingMaskIntoConstraints = false
        chartView.heightAnchor.constraint(equalToConstant: 260).isActive = true
        chartView.onScrubChanged = { [weak self] candle in
            self?.presenter.scrub(candle: candle)
        }
        contentStack.addArrangedSubview(chartView)

        // Range Picker
        rangeControl.selectedSegmentIndex = 0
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
        contentStack.addArrangedSubview(rangeControl)

        // Position Summary Panel
        setupPositionPanel()
        positionPanel.isHidden = true
        contentStack.addArrangedSubview(positionPanel)

        // Active Price Alerts Panel
        setupAlertsPanel()
        alertsPanel.isHidden = true
        contentStack.addArrangedSubview(alertsPanel)

        // Action Bar
        buyButton.accessibilityIdentifier = "stock_detail_buy_button"
        sellButton.accessibilityIdentifier = "stock_detail_sell_button"

        sellHintLabel.font = Theme.Font.small
        sellHintLabel.textColor = Theme.Color.textSecondary
        sellHintLabel.adjustsFontForContentSizeCategory = true
        sellHintLabel.numberOfLines = 0
        sellHintLabel.textAlignment = .center

        let buttonsRow = UIStackView(arrangedSubviews: [sellButton, buyButton])
        buttonsRow.axis = .horizontal
        buttonsRow.distribution = .fillEqually
        buttonsRow.spacing = Theme.Space.s3

        let barStack = UIStackView(arrangedSubviews: [buttonsRow, sellHintLabel])
        barStack.axis = .vertical
        barStack.spacing = Theme.Space.s1
        actionBar.addSubview(barStack)
        barStack.pinEdges(
            to: actionBar,
            insets: UIEdgeInsets(top: Theme.Space.s3, left: Theme.Space.s4, bottom: Theme.Space.s3, right: Theme.Space.s4)
        )
    }

    private func setupPositionPanel() {
        let header = MeridianSectionHeaderView()
        header.configure(title: "Your Position")

        let sharesRow = makeStatRow(title: "Shares", valueLabel: positionSharesValue)
        let avgCostRow = makeStatRow(title: "Average Cost", valueLabel: positionAvgCostValue)
        let marketValRow = makeStatRow(title: "Market Value", valueLabel: positionMarketValue)
        let pnlRow = makeStatRow(title: "Total P&L", valueLabel: positionPnLValue)

        let stack = UIStackView(arrangedSubviews: [header, sharesRow, avgCostRow, marketValRow, pnlRow])
        stack.axis = .vertical
        stack.spacing = Theme.Space.s2
        positionPanel.addSubview(stack)
        stack.pinEdges(
            to: positionPanel,
            insets: UIEdgeInsets(top: Theme.Space.s2, left: Theme.Space.s3, bottom: Theme.Space.s3, right: Theme.Space.s3)
        )
    }

    private func setupAlertsPanel() {
        let header = MeridianSectionHeaderView()
        header.configure(title: "Active Price Alerts")

        alertsListStack.axis = .vertical
        alertsListStack.spacing = Theme.Space.s2

        let containerStack = UIStackView(arrangedSubviews: [header, alertsListStack])
        containerStack.axis = .vertical
        containerStack.spacing = Theme.Space.s2
        alertsPanel.addSubview(containerStack)
        containerStack.pinEdges(
            to: alertsPanel,
            insets: UIEdgeInsets(top: Theme.Space.s2, left: Theme.Space.s3, bottom: Theme.Space.s3, right: Theme.Space.s3)
        )
    }

    private func renderAlerts(_ alerts: [PriceAlertRecord]) {
        alertsListStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        alertsPanel.isHidden = alerts.isEmpty
        for alert in alerts {
            let tag = MeridianTagView()
            tag.configure(
                text: "\(alert.direction.label.uppercased()) \(Formatters.currency(alert.targetPrice))",
                intent: .accent,
                showDot: true
            )
            let deleteBtn = MeridianButton(title: "Remove", variant: .minimal)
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

    private func makeStatRow(title: String, valueLabel: UILabel) -> UIStackView {
        let keyLabel = UILabel()
        keyLabel.font = Theme.Font.small
        keyLabel.textColor = Theme.Color.textSecondary
        keyLabel.adjustsFontForContentSizeCategory = true
        keyLabel.text = title

        valueLabel.font = Theme.Font.dataStrong
        valueLabel.textColor = Theme.Color.textPrimary
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textAlignment = .right

        let row = UIStackView(arrangedSubviews: [keyLabel, valueLabel])
        row.axis = .horizontal
        row.distribution = .equalSpacing
        return row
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

        buyButton.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.presenter.didTapBuy()
            })
            .disposed(by: disposeBag)

        sellButton.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.presenter.didTapSell()
            })
            .disposed(by: disposeBag)
    }
}
