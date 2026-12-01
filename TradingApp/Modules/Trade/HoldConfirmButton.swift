import UIKit

/// Hold-to-confirm interactive button with a Core Animation progress ring (`CAShapeLayer`)
/// and haptic confirmation feedback. Supports VoiceOver double-tap via `accessibilityActivate()`.
final class HoldConfirmButton: UIView {

    var onConfirmed: (() -> Void)?

    var isEnabled: Bool = true {
        didSet { updateAppearance() }
    }

    var side: TradeSide = .buy {
        didSet { updateAppearance() }
    }

    private let container = UIView()
    private let fillView = UIView()
    private let titleLabel = UILabel()
    private let ringTrackLayer = CAShapeLayer()
    private let ringProgressLayer = CAShapeLayer()
    private let ringContainer = UIView()
    private var fillWidthConstraint: NSLayoutConstraint?

    private var displayLink: CADisplayLink?
    private var holdStartTime: CFTimeInterval = 0
    private let holdDuration: CFTimeInterval = 0.55
    private var didFireConfirmation = false

    private let stepHaptic = TactileStepHaptic(minimumInterval: 0.09) {
        TactileFeedback.impact(.light, intensity: 0.55)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    deinit {
        displayLink?.invalidate()
    }

    private func setup() {
        container.layer.cornerRadius = Theme.Radius.sm
        container.clipsToBounds = true
        addSubview(container)
        container.pinEdges(to: self)
        heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true

        fillView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(fillView)
        let widthConstraint = fillView.widthAnchor.constraint(equalToConstant: 0)
        fillWidthConstraint = widthConstraint
        NSLayoutConstraint.activate([
            fillView.topAnchor.constraint(equalTo: container.topAnchor),
            fillView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            fillView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            widthConstraint
        ])

        ringContainer.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            ringContainer.widthAnchor.constraint(equalToConstant: 22),
            ringContainer.heightAnchor.constraint(equalToConstant: 22)
        ])

        ringTrackLayer.fillColor = UIColor.clear.cgColor
        ringTrackLayer.lineWidth = 2.5
        ringContainer.layer.addSublayer(ringTrackLayer)

        ringProgressLayer.fillColor = UIColor.clear.cgColor
        ringProgressLayer.lineWidth = 2.5
        ringProgressLayer.lineCap = .round
        ringProgressLayer.strokeEnd = 0
        ringContainer.layer.addSublayer(ringProgressLayer)

        titleLabel.font = Theme.Font.title
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textAlignment = .center

        let contentStack = UIStackView(arrangedSubviews: [ringContainer, titleLabel])
        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = Theme.Space.s2
        contentStack.isUserInteractionEnabled = false

        container.addSubview(contentStack)
        contentStack.center(in: container)

        let holdGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleHold(_:)))
        holdGesture.minimumPressDuration = 0.0
        holdGesture.allowableMovement = 32
        addGestureRecognizer(holdGesture)

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityHint = "Hold briefly or double tap to submit market order"
        accessibilityIdentifier = "trade_hold_confirm_button"

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: HoldConfirmButton, _) in
            self.updateAppearance()
        }

        updateAppearance()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let ringBounds = CGRect(x: 0, y: 0, width: 22, height: 22)
        let center = CGPoint(x: ringBounds.midX, y: ringBounds.midY)
        let path = UIBezierPath(
            arcCenter: center,
            radius: 9,
            startAngle: -.pi / 2,
            endAngle: 1.5 * .pi,
            clockwise: true
        )
        ringTrackLayer.frame = ringBounds
        ringTrackLayer.path = path.cgPath
        ringProgressLayer.frame = ringBounds
        ringProgressLayer.path = path.cgPath
    }

    func setTitle(_ title: String) {
        titleLabel.text = title
        accessibilityLabel = title
    }

    override func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        completeHold()
        return true
    }

    @objc private func handleHold(_ gesture: UILongPressGestureRecognizer) {
        guard isEnabled else {
            cancelHold()
            return
        }

        switch gesture.state {
        case .began:
            startHold()
        case .ended, .cancelled, .failed:
            if !didFireConfirmation {
                cancelHold()
            }
        default:
            break
        }
    }

    private func startHold() {
        didFireConfirmation = false
        stepHaptic.reset()
        TactileFeedback.prepareNotification()
        TactileFeedback.prepareImpact(.light)
        TactileFeedback.impact(.light, intensity: 0.7)
        animateTactilePress(isPressed: true, pressedScale: 0.975, pressedAlpha: 0.96)
        holdStartTime = CACurrentMediaTime()
        displayLink?.invalidate()
        let link = CADisplayLink(target: self, selector: #selector(tickHold))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func tickHold() {
        let elapsed = CACurrentMediaTime() - holdStartTime
        let progress = min(max(CGFloat(elapsed / holdDuration), 0), 1)
        applyProgress(progress)

        let quartile = Int(progress * 4)
        if quartile >= 1 && quartile <= 3 {
            stepHaptic.stepChanged(to: quartile)
        }

        if progress >= 1.0 {
            completeHold()
        }
    }

    private func completeHold() {
        guard !didFireConfirmation else { return }
        didFireConfirmation = true
        displayLink?.invalidate()
        displayLink = nil
        applyProgress(1.0)
        animateTactilePress(isPressed: false)
        TactileFeedback.notify(.success)
        onConfirmed?()
    }

    private func cancelHold() {
        displayLink?.invalidate()
        displayLink = nil
        didFireConfirmation = false
        stepHaptic.reset()
        animateTactilePress(isPressed: false)
        TactilePhysics.spring(duration: 0.30, dampingRatio: 0.82, animations: {
            self.applyProgress(0)
        })
    }

    private func applyProgress(_ progress: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ringProgressLayer.strokeEnd = progress
        CATransaction.commit()
        fillWidthConstraint?.constant = bounds.width * progress
        layoutIfNeeded()
    }

    private func updateAppearance() {
        if !isEnabled {
            container.backgroundColor = Theme.Color.surfaceDisabled
            fillView.backgroundColor = .clear
            titleLabel.textColor = Theme.Color.textDisabled
            ringTrackLayer.strokeColor = Theme.Color.borderDisabled.resolvedColor(with: traitCollection).cgColor
            ringProgressLayer.strokeColor = Theme.Color.textDisabled.resolvedColor(with: traitCollection).cgColor
            container.layer.borderWidth = Theme.Border.hairline
            container.layer.borderColor = Theme.Color.borderDisabled.resolvedColor(with: traitCollection).cgColor
            return
        }

        container.layer.borderWidth = 0
        let baseColor = side == .buy ? Theme.Color.actionPrimary : Theme.Color.actionDanger
        let fillColor = side == .buy ? Theme.Color.actionPrimaryActive : Theme.Color.actionDangerHover
        container.backgroundColor = baseColor
        fillView.backgroundColor = fillColor
        titleLabel.textColor = Theme.Color.textOnAction
        ringTrackLayer.strokeColor = UIColor.white.withAlphaComponent(0.30).cgColor
        ringProgressLayer.strokeColor = Theme.Color.textOnAction.resolvedColor(with: traitCollection).cgColor
    }
}
