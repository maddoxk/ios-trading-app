import UIKit

final class PortfolioPositionCell: UICollectionViewCell {

    static let reuseIdentifier = "PortfolioPositionCell"

    private let panel = AppPanelView()
    private let symbolLabel = UILabel()
    private let sharesLabel = UILabel()
    private let marketValueLabel = UILabel()
    private let pnlTag = AppTagView()
    /// Internal (not private) so tests can read the rows.
    let todayLabel = PortfolioToneLabel()
    private var todayRow: UIStackView!
    private var rows: [UIStackView] = []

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
        sharesLabel.numberOfLines = 0

        let leftStack = UIStackView(arrangedSubviews: [symbolLabel, sharesLabel])
        leftStack.axis = .vertical
        leftStack.alignment = .leading
        leftStack.spacing = 2

        marketValueLabel.font = Theme.Font.dataStrong
        marketValueLabel.textColor = Theme.Color.textPrimary
        marketValueLabel.adjustsFontForContentSizeCategory = true

        // Two labelled figures under the value, so today's move and the gain or loss since
        // buying can't be mistaken for each other.
        todayRow = Self.row(caption: "Today", value: todayLabel)
        let sinceRow = Self.row(caption: "Since you bought", value: pnlTag)
        rows = [Self.row(leading: leftStack, trailing: marketValueLabel), todayRow, sinceRow]

        let content = UIStackView(arrangedSubviews: rows)
        content.axis = .vertical
        content.alignment = .fill
        content.spacing = Theme.Space.s2

        panel.addSubview(content)
        content.pinEdges(
            to: panel,
            insets: UIEdgeInsets(top: Theme.Space.s3, left: Theme.Space.s3, bottom: Theme.Space.s3, right: Theme.Space.s3)
        )

        isAccessibilityElement = true
        // Value and today's move change with every tick.
        accessibilityTraits.insert(.updatesFrequently)
        updateRowAxis()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: PortfolioPositionCell, _) in
            self.updateRowAxis()
        }
    }

    private static func row(caption: String, value: UIView) -> UIStackView {
        let label = UILabel()
        label.font = Theme.Font.small
        label.textColor = Theme.Color.textSecondary
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.text = caption
        return row(leading: label, trailing: value)
    }

    private static func row(leading: UIView, trailing: UIView) -> UIStackView {
        let row = UIStackView(arrangedSubviews: [leading, trailing])
        row.spacing = Theme.Space.s2
        // The caption gives way first; the figure keeps its full width.
        leading.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        trailing.setContentHuggingPriority(.required, for: .horizontal)
        return row
    }

    /// Caption and figure side by side normally; stacked at accessibility text sizes so the
    /// figures wrap instead of truncating.
    private func updateRowAxis() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        for row in rows {
            row.axis = stacked ? .vertical : .horizontal
            row.alignment = stacked ? .leading : .center
        }
        marketValueLabel.textAlignment = stacked ? .natural : .right
        todayLabel.textAlignment = stacked ? .natural : .right
    }

    func configure(with vm: PortfolioPositionViewModel) {
        symbolLabel.text = vm.symbol
        sharesLabel.text = vm.sharesAndCostText
        marketValueLabel.text = vm.marketValueText
        pnlTag.configure(
            text: vm.pnlText,
            intent: vm.isPositive ? .marketUp : .marketDown
        )
        todayLabel.configure(text: vm.todayText, tone: vm.todayTone)
        todayRow.isHidden = vm.todayText == nil
        accessibilityLabel = vm.accessibilityLabel
        accessibilityIdentifier = "portfolio_position_\(vm.symbol)"
    }
}
