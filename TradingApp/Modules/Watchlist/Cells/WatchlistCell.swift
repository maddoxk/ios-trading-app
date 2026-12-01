import UIKit

/// Custom UITableViewCell displaying ticker, company name, Core Graphics sparkline,
/// live price with 0.6s CABasicAnimation flash, and MeridianTagView % change pill.
final class WatchlistCell: UITableViewCell {

    static let reuseIdentifier = "WatchlistCell"

    private let symbolLabel = UILabel()
    private let nameLabel = UILabel()
    private let sparklineView = SparklineView()
    private let priceBadgeView = UIView()
    private let priceLabel = UILabel()
    private let changePill = MeridianTagView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        priceBadgeView.layer.removeAnimation(forKey: "priceFlash")
        priceBadgeView.backgroundColor = .clear
        contentView.transform = .identity
        contentView.alpha = 1.0
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)
        if highlighted {
            TactileFeedback.prepareSelection()
        }
        contentView.animateTactilePress(isPressed: highlighted, pressedScale: 0.98, pressedAlpha: 0.94)
    }

    private func setup() {
        backgroundColor = Theme.Color.surfacePanel
        contentView.backgroundColor = Theme.Color.surfacePanel

        let selectedBg = UIView()
        selectedBg.backgroundColor = Theme.Color.selectionBg
        selectedBackgroundView = selectedBg

        symbolLabel.font = Theme.Font.title
        symbolLabel.textColor = Theme.Color.textPrimary
        symbolLabel.adjustsFontForContentSizeCategory = true

        nameLabel.font = Theme.Font.small
        nameLabel.textColor = Theme.Color.textSecondary
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.lineBreakMode = .byTruncatingTail

        let titleStack = UIStackView(arrangedSubviews: [symbolLabel, nameLabel])
        titleStack.axis = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 2
        titleStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        sparklineView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            sparklineView.widthAnchor.constraint(equalToConstant: 72),
            sparklineView.heightAnchor.constraint(equalToConstant: 30)
        ])

        priceBadgeView.layer.cornerRadius = Theme.Radius.sm
        priceBadgeView.clipsToBounds = true

        priceLabel.font = Theme.Font.dataStrong
        priceLabel.textColor = Theme.Color.textPrimary
        priceLabel.textAlignment = .right
        priceLabel.adjustsFontForContentSizeCategory = true
        priceLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        priceLabel.setContentHuggingPriority(.required, for: .horizontal)

        priceBadgeView.addSubview(priceLabel)
        priceLabel.pinEdges(
            to: priceBadgeView,
            insets: UIEdgeInsets(top: 2, left: Theme.Space.s1, bottom: 2, right: Theme.Space.s1)
        )

        let quoteStack = UIStackView(arrangedSubviews: [priceBadgeView, changePill])
        quoteStack.axis = .vertical
        quoteStack.alignment = .trailing
        quoteStack.spacing = Theme.Space.s1
        quoteStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        quoteStack.setContentHuggingPriority(.required, for: .horizontal)

        let rowStack = UIStackView(arrangedSubviews: [titleStack, sparklineView, quoteStack])
        rowStack.axis = .horizontal
        rowStack.alignment = .center
        rowStack.spacing = Theme.Space.s3

        contentView.addSubview(rowStack)
        rowStack.pinEdges(
            to: contentView,
            insets: UIEdgeInsets(
                top: Theme.Space.s2 + 2,
                left: Theme.Space.s4,
                bottom: Theme.Space.s2 + 2,
                right: Theme.Space.s4
            )
        )

        isAccessibilityElement = true
    }

    func configure(with viewModel: WatchlistRowViewModel, animateFlash: Bool) {
        symbolLabel.text = viewModel.symbol
        nameLabel.text = viewModel.name
        priceLabel.text = viewModel.priceText
        changePill.configure(
            text: viewModel.changePercentText,
            intent: viewModel.isPositive ? .marketUp : .marketDown
        )
        sparklineView.configure(points: viewModel.sparklinePoints, isPositive: viewModel.isPositive)

        accessibilityLabel = viewModel.accessibilityLabel
        accessibilityIdentifier = "watchlist_cell_\(viewModel.symbol)"

        if animateFlash {
            triggerPriceFlash(direction: viewModel.priceDirection)
        }
    }

    private func triggerPriceFlash(direction: PriceDirection) {
        guard direction != .unchanged else { return }
        let flashColor = (direction == .up ? Theme.Color.marketUpFlash : Theme.Color.marketDownFlash)
            .resolvedColor(with: traitCollection)
            .cgColor
        let clearColor = UIColor.clear.cgColor

        priceBadgeView.layer.removeAnimation(forKey: "priceFlash")
        let anim = CABasicAnimation(keyPath: "backgroundColor")
        anim.fromValue = flashColor
        anim.toValue = clearColor
        anim.duration = Theme.Motion.priceFlash
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        priceBadgeView.layer.backgroundColor = clearColor
        priceBadgeView.layer.add(anim, forKey: "priceFlash")
    }
}
