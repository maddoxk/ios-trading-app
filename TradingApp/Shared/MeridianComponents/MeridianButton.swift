import UIKit

/// Meridian button adhering to Meridian Design System rules:
/// - Variants: `.primary`, `.secondary`, `.danger`, `.minimal`
/// - States: default, highlighted/pressed (darker hue), disabled (muted + explanation support),
///   loading (spinner replaces title), success (check + past-tense verb)
/// - `radiusSm` (2pt) near-square geometry, 44pt minimum touch height on mobile.
final class MeridianButton: UIButton {

    enum Variant {
        case primary
        case secondary
        case danger
        case minimal
    }

    enum DisplayState: Equatable {
        case normal
        case loading
        case success(String)
        case error(String)
    }

    var variant: Variant {
        didSet { applyStyle() }
    }

    var displayState: DisplayState = .normal {
        didSet { applyDisplayState() }
    }

    private var baseTitle: String = ""
    private let activityIndicator = UIActivityIndicatorView(style: .medium)

    init(title: String, variant: Variant = .primary) {
        self.variant = variant
        self.baseTitle = title
        super.init(frame: .zero)
        setup()
        setTitle(title, for: .normal)
    }

    required init?(coder: NSCoder) {
        self.variant = .primary
        super.init(coder: coder)
        setup()
    }

    override var isEnabled: Bool {
        didSet { applyStyle() }
    }

    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            applyStyle()
            animateTactilePress(isPressed: isHighlighted, pressedScale: 0.97, pressedAlpha: 0.93)
        }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        TactilePhysics.expandedHitBounds(for: bounds).contains(point)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if isEnabled {
            TactileFeedback.prepareImpact(variant == .danger ? .medium : .light)
        }
        super.touchesBegan(touches, with: event)
    }

    override func setTitle(_ title: String?, for state: UIControl.State) {
        if state == .normal, let title {
            baseTitle = title
        }
        super.setTitle(title, for: state)
    }

    private func setup() {
        titleLabel?.font = Theme.Font.title
        titleLabel?.adjustsFontForContentSizeCategory = true
        layer.cornerRadius = Theme.Radius.sm
        contentEdgeInsets = UIEdgeInsets(
            top: Theme.Space.s2,
            left: Theme.Space.s4,
            bottom: Theme.Space.s2,
            right: Theme.Space.s4
        )
        heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true

        activityIndicator.hidesWhenStopped = true
        addSubview(activityIndicator)
        activityIndicator.center(in: self)

        addTarget(self, action: #selector(didTapFireHaptic), for: .touchUpInside)

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: MeridianButton, _) in
            self.applyStyle()
        }

        applyStyle()
    }

    @objc private func didTapFireHaptic() {
        TactileFeedback.impact(variant == .danger ? .medium : .light)
    }

    private func applyDisplayState() {
        switch displayState {
        case .normal:
            activityIndicator.stopAnimating()
            isUserInteractionEnabled = true
            super.setTitle(baseTitle, for: .normal)
            setImage(nil, for: .normal)
        case .loading:
            activityIndicator.startAnimating()
            isUserInteractionEnabled = false
            super.setTitle("", for: .normal)
            setImage(nil, for: .normal)
        case .success(let message):
            activityIndicator.stopAnimating()
            isUserInteractionEnabled = false
            super.setTitle(" \(message)", for: .normal)
            let cfg = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
            setImage(UIImage(systemName: "checkmark", withConfiguration: cfg), for: .normal)
        case .error(let message):
            activityIndicator.stopAnimating()
            isUserInteractionEnabled = true
            super.setTitle(" \(message)", for: .normal)
            let cfg = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
            setImage(UIImage(systemName: "exclamationmark.triangle", withConfiguration: cfg), for: .normal)
        }
        applyStyle()
    }

    private func applyStyle() {
        TactilePhysics.spring(duration: 0.24, dampingRatio: 0.85, animations: {
            self.updateColors()
        })
    }

    private func updateColors() {
        if !isEnabled {
            backgroundColor = Theme.Color.surfaceDisabled
            setTitleColor(Theme.Color.textDisabled, for: .normal)
            tintColor = Theme.Color.textDisabled
            layer.borderWidth = Theme.Border.hairline
            layer.borderColor = Theme.Color.borderDisabled.resolvedColor(with: traitCollection).cgColor
            activityIndicator.color = Theme.Color.textDisabled
            return
        }

        switch variant {
        case .primary:
            backgroundColor = isHighlighted ? Theme.Color.actionPrimaryActive : Theme.Color.actionPrimary
            setTitleColor(Theme.Color.textOnAction, for: .normal)
            tintColor = Theme.Color.textOnAction
            layer.borderWidth = 0
            layer.borderColor = nil
            activityIndicator.color = Theme.Color.textOnAction

        case .secondary:
            backgroundColor = isHighlighted ? Theme.Color.surfacePressed : Theme.Color.surfaceRaised
            setTitleColor(Theme.Color.textPrimary, for: .normal)
            tintColor = Theme.Color.textPrimary
            layer.borderWidth = Theme.Border.hairline
            layer.borderColor = Theme.Color.borderDefault.resolvedColor(with: traitCollection).cgColor
            activityIndicator.color = Theme.Color.textPrimary

        case .danger:
            backgroundColor = isHighlighted ? Theme.Color.actionDangerHover : Theme.Color.actionDanger
            setTitleColor(Theme.Color.textOnAction, for: .normal)
            tintColor = Theme.Color.textOnAction
            layer.borderWidth = 0
            layer.borderColor = nil
            activityIndicator.color = Theme.Color.textOnAction

        case .minimal:
            backgroundColor = isHighlighted ? Theme.Color.surfacePressed : .clear
            setTitleColor(Theme.Color.textLink, for: .normal)
            tintColor = Theme.Color.textLink
            layer.borderWidth = 0
            layer.borderColor = nil
            activityIndicator.color = Theme.Color.textLink
        }
    }
}
