import UIKit

/// Meridian Tag chip (`radiusSm`, semantic `-bg` and `-text` pair, tabular mono or small text).
/// Always carries text so color never conveys meaning alone.
final class MeridianTagView: UIView {

    enum Intent {
        case neutral
        case marketUp
        case marketDown
        case success
        case warning
        case danger
        case accent
    }

    private let dotView = UIView()
    private let label = UILabel()
    private var dotWidthConstraint: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        layer.cornerRadius = Theme.Radius.sm
        clipsToBounds = true

        dotView.layer.cornerRadius = 3
        dotView.translatesAutoresizingMaskIntoConstraints = false
        let width = dotView.widthAnchor.constraint(equalToConstant: 0)
        dotWidthConstraint = width
        NSLayoutConstraint.activate([
            width,
            dotView.heightAnchor.constraint(equalToConstant: 6)
        ])

        label.font = Theme.Font.dataStrong
        label.adjustsFontForContentSizeCategory = true
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.setContentHuggingPriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [dotView, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = Theme.Space.s1
        addSubview(stack)
        stack.pinEdges(
            to: self,
            insets: UIEdgeInsets(top: Theme.Space.s1, left: Theme.Space.s2, bottom: Theme.Space.s1, right: Theme.Space.s2)
        )
    }

    func configure(text: String, intent: Intent, showDot: Bool = false) {
        label.text = text
        dotWidthConstraint?.constant = showDot ? 6 : 0
        dotView.isHidden = !showDot

        switch intent {
        case .neutral:
            backgroundColor = Theme.Color.surfacePressed
            label.textColor = Theme.Color.textPrimary
            dotView.backgroundColor = Theme.Color.textSecondary
        case .marketUp:
            backgroundColor = Theme.Color.marketUpBg
            label.textColor = Theme.Color.marketUpText
            dotView.backgroundColor = Theme.Color.marketUp
        case .marketDown:
            backgroundColor = Theme.Color.marketDownBg
            label.textColor = Theme.Color.marketDownText
            dotView.backgroundColor = Theme.Color.marketDown
        case .success:
            backgroundColor = Theme.Color.statusSuccessBg
            label.textColor = Theme.Color.statusSuccessText
            dotView.backgroundColor = Theme.Color.statusSuccess
        case .warning:
            backgroundColor = Theme.Color.statusWarningBg
            label.textColor = Theme.Color.statusWarningText
            dotView.backgroundColor = Theme.Color.statusWarning
        case .danger:
            backgroundColor = Theme.Color.statusDangerBg
            label.textColor = Theme.Color.statusDangerText
            dotView.backgroundColor = Theme.Color.statusDanger
        case .accent:
            backgroundColor = Theme.Color.surfaceRaised
            label.textColor = Theme.Color.accent
            dotView.backgroundColor = Theme.Color.accent
        }
    }
}
