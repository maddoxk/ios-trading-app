import QuartzCore
import UIKit

/// Centralized Taptic Engine coordinator with explicit generator priming and throttled step feedback.
enum TactileFeedback {

    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    static func prepareImpact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        generator(for: style).prepare()
    }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light, intensity: CGFloat = 1.0) {
        let gen = generator(for: style)
        gen.impactOccurred(intensity: intensity)
    }

    static func prepareSelection() {
        selectionGenerator.prepare()
    }

    static func selection() {
        selectionGenerator.selectionChanged()
    }

    static func prepareNotification() {
        notificationGenerator.prepare()
    }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        notificationGenerator.notificationOccurred(type)
    }

    private static func generator(for style: UIImpactFeedbackGenerator.FeedbackStyle) -> UIImpactFeedbackGenerator {
        switch style {
        case .light:
            return lightImpact
        case .medium:
            return mediumImpact
        case .rigid, .heavy:
            return rigidImpact
        case .soft:
            return lightImpact
        @unknown default:
            return lightImpact
        }
    }
}

/// Throttles continuous gesture haptics so rapid scrubbing fires only across step thresholds
/// spaced by at least `minimumInterval` seconds, preventing Taptic Engine buzz.
final class TactileStepHaptic {

    private let minimumInterval: TimeInterval
    private let nowProvider: () -> TimeInterval
    private let onFire: () -> Void

    private var lastStep: Int?
    private var lastFireTime: TimeInterval = -.infinity

    init(
        minimumInterval: TimeInterval = 0.045,
        nowProvider: @escaping () -> TimeInterval = { CACurrentMediaTime() },
        onFire: @escaping () -> Void = { TactileFeedback.selection() }
    ) {
        self.minimumInterval = minimumInterval
        self.nowProvider = nowProvider
        self.onFire = onFire
    }

    func prepare() {
        TactileFeedback.prepareSelection()
    }

    @discardableResult
    func stepChanged(to step: Int) -> Bool {
        guard lastStep != step else { return false }
        lastStep = step

        let now = nowProvider()
        guard now - lastFireTime >= minimumInterval else { return false }
        lastFireTime = now
        onFire()
        return true
    }

    func reset() {
        lastStep = nil
    }
}
