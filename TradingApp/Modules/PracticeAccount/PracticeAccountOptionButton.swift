import UIKit

/// One selectable starting balance tile: amount centered, checkmark when selected.
///
/// VoiceOver reads it as "1,000 dollars, selected, button". The selected look uses a thicker
/// accent border and a checkmark, not color alone.
final class PracticeAccountOptionButton: UIControl {

    let amount: Decimal

    private let titleLabel = UILabel()
    private let checkmark = UIImageView()

    override var isSelected: Bool {
        didSet {
            guard isSelected != oldValue else { return }
            updateAppearance(animated: true)
        }
    }

    override var isEnabled: Bool {
        didSet { updateAppearance(animated: false) }
    }

    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue, !UIAccessibility.isReduceMotionEnabled else { return }
            animateTactilePress(isPressed: isHighlighted, pressedScale: 0.97, pressedAlpha: 0.9)
        }
    }

    init(option: PracticeAccountOptionViewModel) {
        self.amount = option.amount
        super.init(frame: .zero)
        setup()
        configure(with: option)
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(option:)")
    }

    func configure(with option: PracticeAccountOptionViewModel) {
        titleLabel.text = option.title
        accessibilityLabel = option.accessibilityLabel
        accessibilityIdentifier = option.accessibilityIdentifier
        isSelected = option.isSelected
        updateAppearance(animated: false)
    }

    private func setup() {
        layer.cornerRadius = Theme.Radius.sm

        titleLabel.font = Theme.Font.dataStrong
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0

        let symbolConfig = UIImage.SymbolConfiguration(textStyle: .subheadline, scale: .medium)
        checkmark.image = UIImage(systemName: "checkmark.circle.fill", withConfiguration: symbolConfig)
        checkmark.tintColor = Theme.Color.accent
        checkmark.contentMode = .scaleAspectFit
        checkmark.adjustsImageSizeForAccessibilityContentSizeCategory = true
        checkmark.setContentHuggingPriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [checkmark, titleLabel])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = Theme.Space.s1
        row.isUserInteractionEnabled = false
        addSubview(row)
        row.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: centerXAnchor),
            row.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: Theme.Space.s2),
            row.topAnchor.constraint(equalTo: topAnchor, constant: Theme.Space.s3),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Theme.Space.s3),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 48)
        ])

        isAccessibilityElement = true

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: PracticeAccountOptionButton, _) in
            self.updateAppearance(animated: false)
        }
    }

    private func updateAppearance(animated: Bool) {
        accessibilityTraits = isSelected ? [.button, .selected] : .button
        if !isEnabled { accessibilityTraits.insert(.notEnabled) }

        let apply = {
            self.backgroundColor = self.isSelected ? Theme.Color.selectionBg : Theme.Color.surfaceRaised
            self.layer.borderWidth = self.isSelected ? Theme.Border.focus : Theme.Border.hairline
            let border = self.isSelected ? Theme.Color.focusRing : Theme.Color.borderControl
            self.layer.borderColor = border.resolvedColor(with: self.traitCollection).cgColor
            self.titleLabel.textColor = self.isEnabled ? Theme.Color.textPrimary : Theme.Color.textDisabled
            self.checkmark.isHidden = !self.isSelected
            self.alpha = self.isEnabled ? 1 : 0.6
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            TactilePhysics.spring(duration: 0.28, dampingRatio: 0.86, animations: apply)
        } else {
            apply()
        }
    }
}
