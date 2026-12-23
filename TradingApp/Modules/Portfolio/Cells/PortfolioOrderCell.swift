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
    private let realizedLabel = UILabel()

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

        realizedLabel.font = Theme.Font.dataStrong
        realizedLabel.textColor = Theme.Color.textPrimary
        realizedLabel.adjustsFontForContentSizeCategory = true
        realizedLabel.numberOfLines = 0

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

        realizedLabel.isHidden = vm.realizedText == nil
        realizedLabel.attributedText = vm.realizedText.map { Self.realizedLine($0, tone: vm.realizedTone ?? .even) }
    }

    /// The glyph is a template SF Symbol inside the text, so it sits on the first line's baseline,
    /// scales with the label's font and wraps with it. It takes the market color (`marketUpText` /
    /// `marketDownText` are at least 3:1 on the panel in both appearances, enough for a graphic).
    /// The words stay in primary text, because the loss color is under 4.5:1 for small text on the
    /// light panel. Dynamic colors resolve when the label draws, so appearance changes need no update.
    private static func realizedLine(_ text: String, tone: RealizedTone) -> NSAttributedString {
        let font = Theme.Font.dataStrong
        let (symbol, color): (String, UIColor) = switch tone {
        case .gain: ("arrow.up.right", Theme.Color.marketUpText)
        case .loss: ("arrow.down.right", Theme.Color.marketDownText)
        case .even: ("equal", Theme.Color.textSecondary)
        }
        let configuration = UIImage.SymbolConfiguration(font: font, scale: .small)
        let line = NSMutableAttributedString()
        if let image = UIImage(systemName: symbol, withConfiguration: configuration)?.withRenderingMode(.alwaysTemplate) {
            line.append(NSAttributedString(
                attachment: NSTextAttachment(image: image)
            ))
            line.addAttribute(.foregroundColor, value: color, range: NSRange(location: 0, length: line.length))
            line.append(NSAttributedString(string: " "))
        }
        line.append(NSAttributedString(string: text, attributes: [.foregroundColor: Theme.Color.textPrimary]))
        line.addAttribute(.font, value: font, range: NSRange(location: 0, length: line.length))
        return line
    }
}
