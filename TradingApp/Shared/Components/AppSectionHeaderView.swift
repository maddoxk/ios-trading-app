import UIKit

/// uppercase tracked section label (`label` typography + optional mono count).
final class AppSectionHeaderView: UIView {

    private let titleLabel = UILabel()
    private let countLabel = UILabel()
    private let infoButton = AppInfoButton(key: .orderType)

    /// Called with the header's glossary key when its info button is tapped.
    var onInfoTap: ((GlossaryKey) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        titleLabel.font = Theme.Font.label
        titleLabel.textColor = Theme.Color.textSecondary
        titleLabel.adjustsFontForContentSizeCategory = true
        // Longer titles wrap at large text sizes instead of truncating.
        titleLabel.numberOfLines = 0

        countLabel.font = Theme.Font.data
        countLabel.textColor = Theme.Color.textSecondary
        countLabel.adjustsFontForContentSizeCategory = true
        countLabel.setContentHuggingPriority(.required, for: .horizontal)

        // Placeholder until `configure(info:)` sets a real term: hidden and silent to VoiceOver/UI tests.
        infoButton.isHidden = true
        infoButton.isAccessibilityElement = false
        infoButton.accessibilityIdentifier = nil
        infoButton.accessibilityLabel = nil
        infoButton.addTarget(self, action: #selector(didTapInfo), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [titleLabel, countLabel, infoButton])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = Theme.Space.s2
        addSubview(stack)
        stack.pinEdges(
            to: self,
            insets: UIEdgeInsets(top: Theme.Space.s2, left: Theme.Space.s4, bottom: Theme.Space.s1, right: Theme.Space.s4)
        )
    }

    /// - Parameter info: Shows a trailing "What's this?" button for that term when set.
    func configure(title: String, count: String? = nil, info: GlossaryKey? = nil) {
        let attributed = NSAttributedString(
            string: title.uppercased(),
            attributes: [
                .kern: 0.7,
                .font: Theme.Font.label,
                .foregroundColor: Theme.Color.textSecondary
            ]
        )
        titleLabel.attributedText = attributed
        countLabel.text = count
        countLabel.isHidden = (count == nil)
        if let info {
            infoButton.configure(key: info)
        }
        infoButton.isHidden = (info == nil)
        infoButton.isAccessibilityElement = (info != nil)
    }

    @objc private func didTapInfo() {
        onInfoTap?(infoButton.key)
    }
}
