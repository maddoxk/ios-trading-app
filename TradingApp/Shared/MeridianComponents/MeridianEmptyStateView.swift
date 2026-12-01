import UIKit

/// Meridian empty state view: states what is missing and offers one primary next-step action.
final class MeridianEmptyStateView: UIView {

    private let panel = MeridianPanelView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private lazy var actionButton = MeridianButton(title: "", variant: .primary)
    private var actionHandler: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .clear

        titleLabel.font = Theme.Font.heading
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0

        messageLabel.font = Theme.Font.body
        messageLabel.textColor = Theme.Color.textSecondary
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0

        actionButton.addTarget(self, action: #selector(didTapAction), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [titleLabel, messageLabel, actionButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = Theme.Space.s3

        addSubview(panel)
        panel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: Theme.Space.s4),
            panel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Theme.Space.s4),
            panel.centerXAnchor.constraint(equalTo: centerXAnchor),
            panel.centerYAnchor.constraint(equalTo: centerYAnchor),
            panel.widthAnchor.constraint(lessThanOrEqualToConstant: 340)
        ])

        panel.addSubview(stack)
        stack.pinEdges(
            to: panel,
            insets: UIEdgeInsets(top: Theme.Space.s6, left: Theme.Space.s4, bottom: Theme.Space.s6, right: Theme.Space.s4)
        )
    }

    func configure(
        title: String,
        message: String,
        actionTitle: String? = nil,
        actionIdentifier: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        titleLabel.text = title
        messageLabel.text = message
        actionHandler = onAction
        if let actionTitle {
            actionButton.setTitle(actionTitle, for: .normal)
            actionButton.accessibilityIdentifier = actionIdentifier
            actionButton.isHidden = false
        } else {
            actionButton.isHidden = true
        }
    }

    @objc private func didTapAction() {
        actionHandler?()
    }
}
