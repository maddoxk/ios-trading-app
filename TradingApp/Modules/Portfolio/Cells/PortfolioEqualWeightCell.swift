import UIKit

/// "If you'd spread it evenly": the portfolio's value next to the equal-weight what-if, then a
/// one-line explainer. Neutral by design: both values use the primary text color, with no
/// difference, badge or up/down color. The section header carries the title and info button.
///
/// VoiceOver reads the whole card as one element. `configure(with:)` updates text in place.
final class PortfolioEqualWeightCell: UICollectionViewCell {

    static let reuseIdentifier = "PortfolioEqualWeightCell"

    private let panel = AppPanelView()
    private let actualRow = ValueRow(valueIdentifier: "portfolio_equal_weight_actual")
    private let referenceRow = ValueRow(valueIdentifier: "portfolio_equal_weight_reference")
    private let divider = UIView()
    /// Internal (not private) so tests can read the explainer or empty-state text.
    let messageLabel = UILabel()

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

        actualRow.title = EqualWeightCopy.actualLabel

        divider.backgroundColor = Theme.Color.borderSubtle
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.heightAnchor.constraint(equalToConstant: Theme.Border.hairline).isActive = true

        messageLabel.font = Theme.Font.small
        messageLabel.textColor = Theme.Color.textSecondary
        messageLabel.numberOfLines = 0
        messageLabel.adjustsFontForContentSizeCategory = true

        let stack = UIStackView(arrangedSubviews: [actualRow, referenceRow, divider, messageLabel])
        stack.axis = .vertical
        stack.spacing = Theme.Space.s3
        panel.addSubview(stack)
        stack.pinEdges(
            to: panel,
            insets: UIEdgeInsets(top: Theme.Space.s4, left: Theme.Space.s4, bottom: Theme.Space.s4, right: Theme.Space.s4)
        )

        isAccessibilityElement = true
        // The values move with every price tick.
        accessibilityTraits = [.staticText, .updatesFrequently]
        accessibilityIdentifier = "portfolio_equal_weight_card"
    }

    func configure(with vm: EqualWeightComparisonViewModel) {
        let hasValues = vm.values != nil
        // Toggled only when it changes, so a tick never re-runs stack layout for nothing.
        for view in [actualRow, referenceRow, divider] where view.isHidden == hasValues {
            view.isHidden = !hasValues
        }
        if let values = vm.values {
            actualRow.value = values.actualText
            referenceRow.title = values.referenceLabel
            referenceRow.value = values.referenceText
        }
        if messageLabel.text != vm.message {
            messageLabel.text = vm.message
        }
        accessibilityLabel = vm.accessibilityLabel
    }
}

/// A label and its dollar value side by side, or the value under the label at accessibility
/// text sizes so neither is squeezed or truncated.
private final class ValueRow: UIView {

    private let titleLabel = UILabel()
    private let valueLabel = UILabel()
    private let stack = UIStackView()

    var title: String? {
        get { titleLabel.text }
        set { if titleLabel.text != newValue { titleLabel.text = newValue } }
    }

    var value: String? {
        get { valueLabel.text }
        set { if valueLabel.text != newValue { valueLabel.text = newValue } }
    }

    init(valueIdentifier: String) {
        super.init(frame: .zero)
        titleLabel.font = Theme.Font.body
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        valueLabel.font = Theme.Font.dataStrong
        valueLabel.textColor = Theme.Color.textPrimary
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)
        valueLabel.accessibilityIdentifier = valueIdentifier

        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(valueLabel)
        stack.spacing = Theme.Space.s2
        addSubview(stack)
        stack.pinEdges(to: self)

        updateAxis()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: ValueRow, _) in
            self.updateAxis()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(valueIdentifier:)")
    }

    private func updateAxis() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        stack.axis = stacked ? .vertical : .horizontal
        stack.alignment = stacked ? .leading : .firstBaseline
        valueLabel.textAlignment = stacked ? .natural : .right
    }
}
