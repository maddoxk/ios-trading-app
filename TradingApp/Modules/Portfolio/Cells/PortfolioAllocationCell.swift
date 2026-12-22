import UIKit

/// Diversification card: the sector bar, one legend row per slice, and a plain-language insight.
/// `configure(with:)` updates everything in place, so live ticks never rebuild the cell.
final class PortfolioAllocationCell: UICollectionViewCell {

    static let reuseIdentifier = "PortfolioAllocationCell"

    private let panel = AppPanelView()
    private let barView = PortfolioAllocationBarView()
    private let legendStack = UIStackView()
    private let insightLabel = UILabel()
    private var legendRows: [AllocationLegendRow] = []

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

        legendStack.axis = .vertical
        legendStack.spacing = Theme.Space.s2

        insightLabel.font = Theme.Font.small
        insightLabel.textColor = Theme.Color.textSecondary
        insightLabel.numberOfLines = 0
        insightLabel.adjustsFontForContentSizeCategory = true
        insightLabel.accessibilityIdentifier = "portfolio_allocation_insight"

        let divider = UIView()
        divider.backgroundColor = Theme.Color.borderSubtle
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.heightAnchor.constraint(equalToConstant: Theme.Border.hairline).isActive = true

        let stack = UIStackView(arrangedSubviews: [barView, legendStack, divider, insightLabel])
        stack.axis = .vertical
        stack.spacing = Theme.Space.s3
        stack.setCustomSpacing(Theme.Space.s4, after: barView)
        panel.addSubview(stack)
        stack.pinEdges(
            to: panel,
            insets: UIEdgeInsets(top: Theme.Space.s4, left: Theme.Space.s4, bottom: Theme.Space.s4, right: Theme.Space.s4)
        )

        // Bar, rows and insight are each read by VoiceOver; the cell itself is just a container.
        isAccessibilityElement = false
        accessibilityIdentifier = "portfolio_allocation"
    }

    func configure(with vm: PortfolioAllocationViewModel) {
        barView.configure(slices: vm.slices, accessibilityValue: vm.barAccessibilityValue)

        // Reuse rows; only add or remove when the number of slices changes.
        while legendRows.count < vm.slices.count {
            let row = AllocationLegendRow()
            legendRows.append(row)
            legendStack.addArrangedSubview(row)
        }
        while legendRows.count > vm.slices.count {
            legendRows.removeLast().removeFromSuperview()
        }
        for (row, slice) in zip(legendRows, vm.slices) {
            row.configure(with: slice)
        }

        if insightLabel.text != vm.insightText {
            insightLabel.text = vm.insightText
        }
    }
}

/// Swatch, name, dollar value and percent. Stacks onto two lines at accessibility text sizes.
private final class AllocationLegendRow: UIView {

    private static let swatchSide: CGFloat = 10
    private static let basePercentWidth: CGFloat = 40

    private let swatch = UIView()
    private let nameLabel = UILabel()
    private let valueLabel = UILabel()
    private let percentLabel = UILabel()
    private let outerStack = UIStackView()
    private let detailStack = UIStackView()
    private var percentWidth: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        swatch.layer.cornerRadius = 3
        swatch.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            swatch.widthAnchor.constraint(equalToConstant: Self.swatchSide),
            swatch.heightAnchor.constraint(equalToConstant: Self.swatchSide)
        ])

        nameLabel.font = Theme.Font.body
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.numberOfLines = 0
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        valueLabel.font = Theme.Font.data
        valueLabel.textColor = Theme.Color.textSecondary
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textAlignment = .right
        valueLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        percentLabel.font = Theme.Font.dataStrong
        percentLabel.textColor = Theme.Color.textPrimary
        percentLabel.adjustsFontForContentSizeCategory = true
        percentLabel.textAlignment = .right
        percentLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        // A shared minimum width keeps the percent column aligned across rows.
        let width = percentLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.basePercentWidth)
        width.isActive = true
        percentWidth = width

        let nameStack = UIStackView(arrangedSubviews: [swatch, nameLabel])
        nameStack.axis = .horizontal
        nameStack.alignment = .center
        nameStack.spacing = Theme.Space.s2

        detailStack.addArrangedSubview(valueLabel)
        detailStack.addArrangedSubview(percentLabel)
        detailStack.axis = .horizontal
        detailStack.alignment = .firstBaseline
        detailStack.spacing = Theme.Space.s3

        outerStack.addArrangedSubview(nameStack)
        outerStack.addArrangedSubview(detailStack)
        outerStack.spacing = Theme.Space.s2
        addSubview(outerStack)
        outerStack.pinEdges(to: self)

        isAccessibilityElement = true
        updateForContentSize()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: AllocationLegendRow, _) in
            self.updateForContentSize()
        }
    }

    private func updateForContentSize() {
        let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        outerStack.axis = isAccessibilitySize ? .vertical : .horizontal
        outerStack.alignment = isAccessibilitySize ? .leading : .center
        // At accessibility sizes the details sit under the name, indented past the swatch.
        detailStack.isLayoutMarginsRelativeArrangement = isAccessibilitySize
        detailStack.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: 0,
            leading: isAccessibilitySize ? Self.swatchSide + Theme.Space.s2 : 0,
            bottom: 0,
            trailing: 0
        )
        percentWidth?.constant = isAccessibilitySize
            ? 0
            : UIFontMetrics(forTextStyle: .callout).scaledValue(for: Self.basePercentWidth, compatibleWith: traitCollection)
    }

    func configure(with slice: PortfolioAllocationSliceViewModel) {
        // Dynamic theme colors resolve on their own when the appearance changes.
        swatch.backgroundColor = slice.swatch.color
        if nameLabel.text != slice.name { nameLabel.text = slice.name }
        if valueLabel.text != slice.valueText { valueLabel.text = slice.valueText }
        if percentLabel.text != slice.percentText { percentLabel.text = slice.percentText }
        accessibilityLabel = slice.accessibilityLabel
        accessibilityIdentifier = "portfolio_allocation_row_\(slice.name)"
    }
}
