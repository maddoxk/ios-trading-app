import UIKit

/// Meridian uppercase tracked section label (`label` typography + optional mono count).
final class MeridianSectionHeaderView: UIView {

    private let titleLabel = UILabel()
    private let countLabel = UILabel()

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

        countLabel.font = Theme.Font.data
        countLabel.textColor = Theme.Color.textSecondary
        countLabel.adjustsFontForContentSizeCategory = true
        countLabel.setContentHuggingPriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [titleLabel, countLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = Theme.Space.s2
        addSubview(stack)
        stack.pinEdges(
            to: self,
            insets: UIEdgeInsets(top: Theme.Space.s2, left: Theme.Space.s4, bottom: Theme.Space.s1, right: Theme.Space.s4)
        )
    }

    func configure(title: String, count: String? = nil) {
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
    }
}
