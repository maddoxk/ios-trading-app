import UIKit

/// Meridian Callout: tinted block with icon, bold title, and concise guidance.
/// Uses tint as the signal (no heavy side borders per Meridian Callout spec).
final class MeridianCalloutView: UIView {

    enum Severity {
        case info
        case success
        case warning
        case danger
    }

    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let bodyLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        layer.cornerRadius = Theme.Radius.md
        clipsToBounds = true

        iconView.contentMode = .scaleAspectFit
        iconView.setContentHuggingPriority(.required, for: .horizontal)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18)
        ])

        titleLabel.font = Theme.Font.title
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0

        bodyLabel.font = Theme.Font.small
        bodyLabel.adjustsFontForContentSizeCategory = true
        bodyLabel.numberOfLines = 0

        let textStack = UIStackView(arrangedSubviews: [titleLabel, bodyLabel])
        textStack.axis = .vertical
        textStack.spacing = Theme.Space.s1

        let row = UIStackView(arrangedSubviews: [iconView, textStack])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = Theme.Space.s2

        addSubview(row)
        row.pinEdges(
            to: self,
            insets: UIEdgeInsets(top: Theme.Space.s3, left: Theme.Space.s3, bottom: Theme.Space.s3, right: Theme.Space.s3)
        )
    }

    func configure(severity: Severity, title: String, message: String) {
        titleLabel.text = title
        bodyLabel.text = message
        bodyLabel.isHidden = message.isEmpty

        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        switch severity {
        case .info:
            backgroundColor = Theme.Color.selectionBg
            titleLabel.textColor = Theme.Color.textPrimary
            bodyLabel.textColor = Theme.Color.textSecondary
            iconView.tintColor = Theme.Color.actionPrimary
            iconView.image = UIImage(systemName: "info.circle", withConfiguration: symbolConfig)
        case .success:
            backgroundColor = Theme.Color.statusSuccessBg
            titleLabel.textColor = Theme.Color.statusSuccessText
            bodyLabel.textColor = Theme.Color.textPrimary
            iconView.tintColor = Theme.Color.statusSuccess
            iconView.image = UIImage(systemName: "checkmark.circle", withConfiguration: symbolConfig)
        case .warning:
            backgroundColor = Theme.Color.statusWarningBg
            titleLabel.textColor = Theme.Color.statusWarningText
            bodyLabel.textColor = Theme.Color.textPrimary
            iconView.tintColor = Theme.Color.statusWarning
            iconView.image = UIImage(systemName: "exclamationmark.triangle", withConfiguration: symbolConfig)
        case .danger:
            backgroundColor = Theme.Color.statusDangerBg
            titleLabel.textColor = Theme.Color.statusDangerText
            bodyLabel.textColor = Theme.Color.textPrimary
            iconView.tintColor = Theme.Color.statusDanger
            iconView.image = UIImage(systemName: "xmark.octagon", withConfiguration: symbolConfig)
        }
    }
}
