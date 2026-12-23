import UIKit

final class PortfolioOrderCell: UICollectionViewCell {

    static let reuseIdentifier = "PortfolioOrderCell"

    private let panel = AppPanelView()
    private let sideTag = AppTagView()
    private let symbolLabel = UILabel()
    private let detailLabel = UILabel()
    private let totalLabel = UILabel()
    private let timestampLabel = UILabel()
    /// Sells only: a direction glyph plus "Made $X (+Y%)" / "Lost $X (-Y%)" / "Broke even".
    /// Internal (not private) so tests can read the rebuilt line.
    let realizedLabel = PortfolioToneLabel()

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

        symbolLabel.font = Theme.Font.title
        symbolLabel.textColor = Theme.Color.textPrimary
        symbolLabel.adjustsFontForContentSizeCategory = true

        let topLeft = UIStackView(arrangedSubviews: [sideTag, symbolLabel])
        topLeft.axis = .horizontal
        topLeft.alignment = .center
        topLeft.spacing = Theme.Space.s2

        detailLabel.font = Theme.Font.small
        detailLabel.textColor = Theme.Color.textSecondary
        detailLabel.adjustsFontForContentSizeCategory = true

        let leftStack = UIStackView(arrangedSubviews: [topLeft, detailLabel])
        leftStack.axis = .vertical
        leftStack.alignment = .leading
        leftStack.spacing = Theme.Space.s1

        totalLabel.font = Theme.Font.dataStrong
        totalLabel.textColor = Theme.Color.textPrimary
        totalLabel.textAlignment = .right
        totalLabel.adjustsFontForContentSizeCategory = true

        timestampLabel.font = Theme.Font.data
        timestampLabel.textColor = Theme.Color.textSecondary
        timestampLabel.textAlignment = .right
        timestampLabel.adjustsFontForContentSizeCategory = true

        let rightStack = UIStackView(arrangedSubviews: [totalLabel, timestampLabel])
        rightStack.axis = .vertical
        rightStack.alignment = .trailing
        rightStack.spacing = Theme.Space.s1

        let row = UIStackView(arrangedSubviews: [leftStack, rightStack])
        row.axis = .horizontal
        row.alignment = .center
        row.distribution = .equalSpacing

        // Full width under the row, so the result wraps instead of truncating at large text sizes.
        let content = UIStackView(arrangedSubviews: [row, realizedLabel])
        content.axis = .vertical
        content.alignment = .fill
        content.spacing = Theme.Space.s2

        isAccessibilityElement = true

        panel.addSubview(content)
        content.pinEdges(
            to: panel,
            insets: UIEdgeInsets(top: Theme.Space.s3, left: Theme.Space.s3, bottom: Theme.Space.s3, right: Theme.Space.s3)
        )
    }

    func configure(with vm: PortfolioOrderViewModel) {
        sideTag.configure(
            text: vm.sideBadgeText,
            intent: vm.side == .buy ? .marketUp : .marketDown
        )
        symbolLabel.text = vm.symbol
        detailLabel.text = vm.detailText
        totalLabel.text = vm.totalText
        timestampLabel.text = vm.timestampText
        accessibilityLabel = vm.accessibilityLabel
        accessibilityIdentifier = "portfolio_order_\(vm.symbol)"

        realizedLabel.configure(text: vm.realizedText, tone: vm.realizedTone ?? .even)
        realizedLabel.isHidden = vm.realizedText == nil
    }
}
