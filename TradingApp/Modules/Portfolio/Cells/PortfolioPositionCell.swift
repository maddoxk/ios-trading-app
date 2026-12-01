import UIKit

final class PortfolioPositionCell: UICollectionViewCell {

    static let reuseIdentifier = "PortfolioPositionCell"

    private let panel = MeridianPanelView()
    private let symbolLabel = UILabel()
    private let sharesLabel = UILabel()
    private let marketValueLabel = UILabel()
    private let pnlTag = MeridianTagView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            if isHighlighted {
                TactileFeedback.prepareSelection()
            }
            panel.animateTactilePress(isPressed: isHighlighted, pressedScale: 0.975, pressedAlpha: 0.94)
        }
    }

    private func setup() {
        contentView.addSubview(panel)
        panel.pinEdges(to: contentView)

        symbolLabel.font = Theme.Font.title
        symbolLabel.textColor = Theme.Color.textPrimary
        symbolLabel.adjustsFontForContentSizeCategory = true

        sharesLabel.font = Theme.Font.small
        sharesLabel.textColor = Theme.Color.textSecondary
        sharesLabel.adjustsFontForContentSizeCategory = true

        let leftStack = UIStackView(arrangedSubviews: [symbolLabel, sharesLabel])
        leftStack.axis = .vertical
        leftStack.alignment = .leading
        leftStack.spacing = 2

        marketValueLabel.font = Theme.Font.dataStrong
        marketValueLabel.textColor = Theme.Color.textPrimary
        marketValueLabel.textAlignment = .right
        marketValueLabel.adjustsFontForContentSizeCategory = true

        let rightStack = UIStackView(arrangedSubviews: [marketValueLabel, pnlTag])
        rightStack.axis = .vertical
        rightStack.alignment = .trailing
        rightStack.spacing = Theme.Space.s1

        let row = UIStackView(arrangedSubviews: [leftStack, rightStack])
        row.axis = .horizontal
        row.alignment = .center
        row.distribution = .equalSpacing

        panel.addSubview(row)
        row.pinEdges(
            to: panel,
            insets: UIEdgeInsets(top: Theme.Space.s3, left: Theme.Space.s3, bottom: Theme.Space.s3, right: Theme.Space.s3)
        )

        isAccessibilityElement = true
    }

    func configure(with vm: PortfolioPositionViewModel) {
        symbolLabel.text = vm.symbol
        sharesLabel.text = vm.sharesAndCostText
        marketValueLabel.text = vm.marketValueText
        pnlTag.configure(
            text: vm.pnlText,
            intent: vm.isPositive ? .marketUp : .marketDown
        )
        accessibilityLabel = vm.accessibilityLabel
        accessibilityIdentifier = "portfolio_position_\(vm.symbol)"
    }
}
