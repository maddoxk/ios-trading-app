import UIKit

final class PortfolioHeaderCell: UICollectionViewCell {

    static let reuseIdentifier = "PortfolioHeaderCell"

    private let panel = MeridianPanelView()
    private let captionLabel = UILabel()
    private let totalValueLabel = UILabel()
    private let pnlTag = MeridianTagView()
    private let chartView = PortfolioLineChartView()
    private let cashValueLabel = UILabel()
    private let buyingPowerValueLabel = UILabel()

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
        let bpRow = makeBalanceRow(title: "Buying Power", valueLabel: buyingPowerValueLabel)

        let stack = UIStackView(arrangedSubviews: [
            captionLabel,
            totalValueLabel,
            pnlTag,
            chartView,
            divider,
            cashRow,
            bpRow
        ])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = Theme.Space.s2
        stack.setCustomSpacing(Theme.Space.s1, after: captionLabel)

        let tagWrapper = UIStackView(arrangedSubviews: [pnlTag, UIView()])
        tagWrapper.axis = .horizontal
        stack.insertArrangedSubview(tagWrapper, at: 2)

        panel.addSubview(stack)
        stack.pinEdges(
            to: panel,
            insets: UIEdgeInsets(top: Theme.Space.s4, left: Theme.Space.s4, bottom: Theme.Space.s4, right: Theme.Space.s4)
        )
    }

    private func makeBalanceRow(title: String, valueLabel: UILabel) -> UIStackView {
        let key = UILabel()
        key.font = Theme.Font.small
        key.textColor = Theme.Color.textSecondary
        key.adjustsFontForContentSizeCategory = true
        key.text = title

        valueLabel.font = Theme.Font.dataStrong
        valueLabel.textColor = Theme.Color.textPrimary
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textAlignment = .right

        let row = UIStackView(arrangedSubviews: [key, valueLabel])
        row.axis = .horizontal
        row.distribution = .equalSpacing
        return row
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
    }
}
