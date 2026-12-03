import UIKit

final class PortfolioAlertCell: UICollectionViewCell {

    static let reuseIdentifier = "PortfolioAlertCell"

    private let panel = MeridianPanelView()
    private let symbolLabel = UILabel()
    private let statusTag = MeridianTagView()
    private let targetLabel = UILabel()
    private let deleteButton = MeridianButton(title: "Remove", variant: .minimal)
    private var onDelete: (() -> Void)?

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

        let topLeft = UIStackView(arrangedSubviews: [symbolLabel, statusTag])
        topLeft.axis = .horizontal
        topLeft.alignment = .center
        topLeft.spacing = Theme.Space.s2

        targetLabel.font = Theme.Font.small
        targetLabel.textColor = Theme.Color.textSecondary
        targetLabel.adjustsFontForContentSizeCategory = true

        let leftStack = UIStackView(arrangedSubviews: [topLeft, targetLabel])
        leftStack.axis = .vertical
        leftStack.alignment = .leading
        leftStack.spacing = Theme.Space.s1

        deleteButton.addTarget(self, action: #selector(didTapDelete), for: .touchUpInside)
        deleteButton.setContentHuggingPriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [leftStack, deleteButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = Theme.Space.s2

        panel.addSubview(row)
        row.pinEdges(
            to: panel,
            insets: UIEdgeInsets(top: Theme.Space.s2, left: Theme.Space.s3, bottom: Theme.Space.s2, right: Theme.Space.s3)
        )
    }

    func configure(with vm: PortfolioAlertViewModel, onDelete: @escaping () -> Void) {
        symbolLabel.text = vm.symbol
        statusTag.configure(
            text: vm.statusText,
            intent: vm.isActive ? .accent : .success,
            showDot: true
        )
        targetLabel.text = "\(vm.directionText) \(vm.targetPriceText)"
        self.onDelete = onDelete
        accessibilityIdentifier = "portfolio_alert_\(vm.symbol)"
    }

    @objc private func didTapDelete() {
        onDelete?()
    }
}
