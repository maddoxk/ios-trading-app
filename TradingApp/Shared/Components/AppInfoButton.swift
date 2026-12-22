import UIKit

/// Small "What's this?" affordance placed beside a trading term.
///
/// - `info.circle` SF Symbol in the accent tint, scaled with Dynamic Type.
/// - A real 44x44pt frame (not just an expanded hit area), so taps near the icon always land.
/// - VoiceOver: "What is <term>?" with the button trait; identifier `info_<key>` for UI tests.
final class AppInfoButton: UIButton {

    static let minimumSide: CGFloat = 44

    private(set) var key: GlossaryKey

    init(key: GlossaryKey) {
        self.key = key
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.key = .orderType
        super.init(coder: coder)
        setup()
    }

    override var intrinsicContentSize: CGSize {
        let icon = super.intrinsicContentSize
        return CGSize(width: max(icon.width, Self.minimumSide), height: max(icon.height, Self.minimumSide))
    }

    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            if UIAccessibility.isReduceMotionEnabled {
                alpha = isHighlighted ? 0.5 : 1
            } else {
                imageView?.animateTactilePress(isPressed: isHighlighted, pressedScale: 0.88, pressedAlpha: 0.6)
            }
        }
    }

    private func setup() {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: "info.circle")
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: .subheadline)
        config.contentInsets = .zero
        config.baseForegroundColor = Theme.Color.accent
        // Keep the tint steady on press; the press feedback comes from the icon scale below.
        configuration = config
        configurationUpdateHandler = { button in
            button.configuration?.baseForegroundColor = Theme.Color.accent
        }

        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(greaterThanOrEqualToConstant: Self.minimumSide),
            heightAnchor.constraint(greaterThanOrEqualToConstant: Self.minimumSide)
        ])

        isPointerInteractionEnabled = true
        addTarget(self, action: #selector(touchDown), for: .touchDown)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        applyKey()
    }

    func configure(key: GlossaryKey) {
        self.key = key
        applyKey()
    }

    private func applyKey() {
        accessibilityLabel = Glossary.term(key).accessibilityLabel
        accessibilityTraits = .button
        accessibilityIdentifier = key.accessibilityIdentifier
    }

    @objc private func touchDown() {
        TactileFeedback.prepareImpact(.light)
    }

    @objc private func tapped() {
        TactileFeedback.impact(.light, intensity: 0.7)
    }

    /// Wraps a caption and its info button in a centered row so the icon reads as part of the term.
    /// Pass `fillsWidth` when the row is stretched by its parent (a `.fill` vertical stack) so a
    /// trailing spacer, not the caption, absorbs the extra width and the icon stays by the text.
    static func captionRow(_ caption: UIView, button: AppInfoButton, fillsWidth: Bool = false) -> UIStackView {
        let row = UIStackView(arrangedSubviews: [caption, button])
        row.axis = .horizontal
        row.alignment = .center
        // The icon sits centered in its 44pt frame; pull it in so it reads as attached to the caption.
        row.spacing = -Theme.Space.s1
        if fillsWidth {
            let spacer = UIView()
            spacer.setContentHuggingPriority(.init(1), for: .horizontal)
            row.addArrangedSubview(spacer)
            row.setCustomSpacing(0, after: button)
        }
        return row
    }
}
