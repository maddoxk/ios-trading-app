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

        for button in [portfolioValueInfo, totalReturnInfo, buyingPowerInfo, realizedInfo] {
            button.addTarget(self, action: #selector(didTapInfo(_:)), for: .touchUpInside)
        }

        let captionRow = AppInfoButton.captionRow(captionLabel, button: portfolioValueInfo, fillsWidth: true)
        let tagRow = AppInfoButton.captionRow(pnlTag, button: totalReturnInfo, fillsWidth: true)
        tagRow.spacing = Theme.Space.s1
        let realizedRow = AppInfoButton.captionRow(realizedLabel, button: realizedInfo, fillsWidth: true)

        let stack = UIStackView(arrangedSubviews: [
            captionRow,
            totalValueLabel,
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
    }
}
