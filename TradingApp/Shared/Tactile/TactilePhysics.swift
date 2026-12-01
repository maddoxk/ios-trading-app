import ObjectiveC
import UIKit

/// Native UIKit spring physics, rubber-banding resistance, and 44x44pt hit-target helpers.
enum TactilePhysics {

    private static var pressAnimatorKey: UInt8 = 0

    /// Classic iOS rubber-band edge resistance formula: yields smoothly past boundaries with diminishing travel.
    static func rubberBand(offset: CGFloat, limit: CGFloat = 120, coefficient: CGFloat = 0.55) -> CGFloat {
        guard limit > 0, offset != 0 else { return 0 }
        let absOffset = abs(offset)
        let damped = (1.0 - (1.0 / ((absOffset * coefficient / limit) + 1.0))) * limit
        return offset < 0 ? -damped : damped
    }

    /// Expands `bounds` symmetrically so interactive controls always offer at least a 44x44pt hit target.
    static func expandedHitBounds(for bounds: CGRect, minSize: CGSize = CGSize(width: 44, height: 44)) -> CGRect {
        let dx = min(0, (bounds.width - minSize.width) / 2.0)
        let dy = min(0, (bounds.height - minSize.height) / 2.0)
        return bounds.insetBy(dx: dx, dy: dy)
    }

    /// Creates an interruptible `UIViewPropertyAnimator` using `UISpringTimingParameters`
    /// that preserves gesture velocity and permits mid-flight user interaction.
    @discardableResult
    static func spring(
        duration: TimeInterval = 0.35,
        dampingRatio: CGFloat = 0.82,
        initialVelocity: CGVector = .zero,
        animations: @escaping () -> Void,
        completion: ((UIViewAnimatingPosition) -> Void)? = nil
    ) -> UIViewPropertyAnimator {
        let timing = UISpringTimingParameters(
            dampingRatio: dampingRatio,
            initialVelocity: initialVelocity
        )
        let animator = UIViewPropertyAnimator(duration: duration, timingParameters: timing)
        animator.isInterruptible = true
        animator.isUserInteractionEnabled = true
        animator.addAnimations(animations)
        if let completion {
            animator.addCompletion(completion)
        }
        animator.startAnimation()
        return animator
    }

    fileprivate static func activeAnimator(for view: UIView) -> UIViewPropertyAnimator? {
        objc_getAssociatedObject(view, &pressAnimatorKey) as? UIViewPropertyAnimator
    }

    fileprivate static func setActiveAnimator(_ animator: UIViewPropertyAnimator?, for view: UIView) {
        objc_setAssociatedObject(view, &pressAnimatorKey, animator, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}

extension UIView {

    /// Interruptible spring press compression (0.96–0.98) triggered immediately on touch-down.
    func animateTactilePress(
        isPressed: Bool,
        pressedScale: CGFloat = 0.97,
        pressedAlpha: CGFloat = 0.92
    ) {
        TactilePhysics.activeAnimator(for: self)?.stopAnimation(true)

        let targetTransform = isPressed
            ? CGAffineTransform(scaleX: pressedScale, y: pressedScale)
            : .identity
        let targetAlpha: CGFloat = isPressed ? pressedAlpha : 1.0

        let animator = TactilePhysics.spring(
            duration: isPressed ? 0.22 : 0.35,
            dampingRatio: 0.82,
            animations: {
                self.transform = targetTransform
                self.alpha = targetAlpha
            }
        )
        TactilePhysics.setActiveAnimator(animator, for: self)
    }

    /// Subtle spring horizontal nudge for validation / submission errors.
    func animateTactileErrorShake() {
        transform = CGAffineTransform(translationX: 8, y: 0)
        TactilePhysics.spring(duration: 0.42, dampingRatio: 0.38, animations: {
            self.transform = .identity
        })
    }
}
