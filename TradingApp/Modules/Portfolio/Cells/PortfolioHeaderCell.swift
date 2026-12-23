import UIKit

final class PortfolioHeaderCell: UICollectionViewCell {

    static let reuseIdentifier = "PortfolioHeaderCell"

    private let panel = AppPanelView()
    private let captionLabel = UILabel()
    private let totalValueLabel = UILabel()
    private let pnlTag = AppTagView()
    private let chartView = PortfolioLineChartView()
    private let cashValueLabel = UILabel()
    private let buyingPowerValueLabel = UILabel()
    private let portfolioValueInfo = AppInfoButton(key: .portfolioValue)
    private let totalReturnInfo = AppInfoButton(key: .totalReturn)
    private let buyingPowerInfo = AppInfoButton(key: .cashAndBuyingPower)
    private let realizedLabel = UILabel()
    private let realizedInfo = AppInfoButton(key: .realizedVsUnrealized)
    /// "Today ↗ Up $12.34 (+0.52%)". Internal (not private) so tests can read the line.
    let todayLabel = PortfolioToneLabel()
    private let todayInfo = AppInfoButton(key: .todaysChange)
    private var todayRow: UIStackView!
    private let totalReturnCaption = UILabel()
    private let totalReturnGroup = UIStackView()

    /// Called with the tapped term's key; the view controller forwards it to the presenter.
    var onInfoTap: ((GlossaryKey) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        contentView.addSubview(panel)
        panel.pinEdges(to: contentView)

        captionLabel.font = Theme.Font.label
        captionLabel.textColor = Theme.Color.textSecondary
        captionLabel.adjustsFontForContentSizeCategory = true
        captionLabel.attributedText = NSAttributedString(
            string: "TOTAL PORTFOLIO VALUE",
            attributes: [.kern: 0.7, .font: Theme.Font.label, .foregroundColor: Theme.Color.textSecondary]
        )

        totalValueLabel.font = Theme.Font.priceHero
        totalValueLabel.textColor = Theme.Color.textPrimary
        totalValueLabel.adjustsFontForContentSizeCategory = true
        totalValueLabel.accessibilityIdentifier = "portfolio_total_value"

        chartView.translatesAutoresizingMaskIntoConstraints = false
        chartView.heightAnchor.constraint(equalToConstant: 120).isActive = true

        let divider = UIView()
        divider.backgroundColor = Theme.Color.borderSubtle
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.heightAnchor.constraint(equalToConstant: Theme.Border.hairline).isActive = true

        let cashRow = makeBalanceRow(title: "Cash", valueLabel: cashValueLabel)
        // One explainer covers both rows, since "why are there two?" is the question.
        let bpRow = makeBalanceRow(title: "Buying Power", valueLabel: buyingPowerValueLabel, info: buyingPowerInfo)

        realizedLabel.font = Theme.Font.dataStrong
        realizedLabel.textColor = Theme.Color.textSecondary
        realizedLabel.adjustsFontForContentSizeCategory = true
        realizedLabel.numberOfLines = 0
        realizedLabel.accessibilityIdentifier = "portfolio_realized_total"

        todayLabel.accessibilityIdentifier = "portfolio_today_change"
        // Moves with every tick, so VoiceOver re-reads it while focused.
        todayLabel.accessibilityTraits.insert(.updatesFrequently)

        // Labelled so the all-time figure can't be mistaken for today's move just above it.
        totalReturnCaption.font = Theme.Font.small
        totalReturnCaption.textColor = Theme.Color.textSecondary
        totalReturnCaption.adjustsFontForContentSizeCategory = true
        totalReturnCaption.text = "Total return"
        totalReturnGroup.addArrangedSubview(totalReturnCaption)
        totalReturnGroup.addArrangedSubview(pnlTag)
        totalReturnGroup.spacing = Theme.Space.s2
        // One VoiceOver element that says the label and the change in words.
        totalReturnGroup.isAccessibilityElement = true
        updateTotalReturnAxis()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: PortfolioHeaderCell, _) in
            self.updateTotalReturnAxis()
        }

        for button in [portfolioValueInfo, totalReturnInfo, buyingPowerInfo, realizedInfo, todayInfo] {
            button.addTarget(self, action: #selector(didTapInfo(_:)), for: .touchUpInside)
        }

        let captionRow = AppInfoButton.captionRow(captionLabel, button: portfolioValueInfo, fillsWidth: true)
        todayRow = AppInfoButton.captionRow(todayLabel, button: todayInfo, fillsWidth: true)
        let tagRow = AppInfoButton.captionRow(totalReturnGroup, button: totalReturnInfo, fillsWidth: true)
        tagRow.spacing = Theme.Space.s1
        let realizedRow = AppInfoButton.captionRow(realizedLabel, button: realizedInfo, fillsWidth: true)

        let stack = UIStackView(arrangedSubviews: [
            captionRow,
            totalValueLabel,
            todayRow,
            tagRow,
            realizedRow,
            chartView,
            divider,
            cashRow,
            bpRow
        ])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = Theme.Space.s2
        // The caption row's 44pt info target already adds vertical room.
        stack.setCustomSpacing(0, after: captionRow)
        stack.setCustomSpacing(0, after: totalValueLabel)
        stack.setCustomSpacing(0, after: todayRow)
        stack.setCustomSpacing(0, after: tagRow)

        panel.addSubview(stack)
        stack.pinEdges(
            to: panel,
            insets: UIEdgeInsets(top: Theme.Space.s4, left: Theme.Space.s4, bottom: Theme.Space.s4, right: Theme.Space.s4)
        )
    }

    private func makeBalanceRow(title: String, valueLabel: UILabel, info: AppInfoButton? = nil) -> UIStackView {
        let key = UILabel()
        key.font = Theme.Font.small
        key.textColor = Theme.Color.textSecondary
        key.adjustsFontForContentSizeCategory = true
        key.text = title

        valueLabel.font = Theme.Font.dataStrong
        valueLabel.textColor = Theme.Color.textPrimary
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textAlignment = .right

        let caption: UIView = info.map { AppInfoButton.captionRow(key, button: $0) } ?? key
        let row = UIStackView(arrangedSubviews: [caption, valueLabel])
        row.axis = .horizontal
        row.alignment = .center
        row.distribution = .equalSpacing
        return row
    }

    /// Side by side normally; stacked at accessibility text sizes so neither part is squeezed.
    private func updateTotalReturnAxis() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        totalReturnGroup.axis = stacked ? .vertical : .horizontal
        totalReturnGroup.alignment = stacked ? .leading : .center
    }

    @objc private func didTapInfo(_ sender: AppInfoButton) {
        onInfoTap?(sender.key)
    }

    func configure(with vm: PortfolioSummaryViewModel) {
        totalValueLabel.text = vm.totalValueText
        totalValueLabel.accessibilityLabel = vm.accessibilitySummary
        pnlTag.configure(
            text: vm.totalPnLText,
            intent: vm.isPositive ? .marketUp : .marketDown
        )
        chartView.configure(points: vm.equitySeries, isPositive: vm.isPositive)
        cashValueLabel.text = vm.cashText
        buyingPowerValueLabel.text = vm.buyingPowerText
        realizedLabel.text = vm.realizedText
        realizedLabel.accessibilityLabel = vm.realizedAccessibilityLabel
        totalReturnGroup.accessibilityLabel = vm.totalReturnAccessibilityLabel
        todayLabel.configure(lead: "Today", text: vm.todayText, tone: vm.todayTone)
        todayLabel.accessibilityLabel = vm.todayAccessibilityLabel
        todayRow.isHidden = vm.todayText == nil
    }
}
