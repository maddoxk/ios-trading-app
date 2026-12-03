import UIKit

final class PortfolioPendingOrderCell: UICollectionViewCell {

    static let reuseIdentifier = "PortfolioPendingOrderCell"

    private let panel = MeridianPanelView()
    private let sideTag = MeridianTagView()
    private let symbolLabel = UILabel()
    private let detailLabel = UILabel()
    private let cancelButton = MeridianButton(title: "Cancel", variant: .secondary)
    private var onCancel: (() -> Void)?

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

        cancelButton.addTarget(self, action: #selector(didTapCancel), for: .touchUpInside)
        cancelButton.setContentHuggingPriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [leftStack, cancelButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = Theme.Space.s2

        panel.addSubview(row)
        row.pinEdges(
            to: panel,
            insets: UIEdgeInsets(top: Theme.Space.s2, left: Theme.Space.s3, bottom: Theme.Space.s2, right: Theme.Space.s3)
        )
    }

    func configure(with vm: PortfolioPendingOrderViewModel, onCancel: @escaping () -> Void) {
        sideTag.configure(text: vm.sideBadgeText, intent: .accent)
        symbolLabel.text = vm.symbol
        detailLabel.text = "\(vm.detailText) · \(vm.limitPriceText)"
        self.onCancel = onCancel
        cancelButton.accessibilityIdentifier = "portfolio_cancel_limit_\(vm.symbol)"
    }

    @objc private func didTapCancel() {
        onCancel?()
    }
}
