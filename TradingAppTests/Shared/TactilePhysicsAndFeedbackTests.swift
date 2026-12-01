import XCTest
@testable import TradingApp

final class TactilePhysicsAndFeedbackTests: XCTestCase {

    func testStepHapticThrottlesRapidStepChanges() {
        var now: TimeInterval = 1.0
        var fireCount = 0
        let haptic = TactileStepHaptic(
            minimumInterval: 0.045,
            nowProvider: { now },
            onFire: { fireCount += 1 }
        )

        XCTAssertTrue(haptic.stepChanged(to: 1))
        XCTAssertEqual(fireCount, 1)

        // Same step should not refire even after interval
        now += 0.01
        XCTAssertFalse(haptic.stepChanged(to: 1))
        XCTAssertEqual(fireCount, 1)

        // Rapid step change within 45ms window (0.03s total elapsed) is throttled
        now += 0.02
        XCTAssertFalse(haptic.stepChanged(to: 2))
        XCTAssertEqual(fireCount, 1)

        // Step change after threshold (0.08s total elapsed) fires again
        now += 0.05
        XCTAssertTrue(haptic.stepChanged(to: 3))
        XCTAssertEqual(fireCount, 2)
    }

    func testRubberBandProvidesMonotonicBoundedEdgeResistance() {
        let small = TactilePhysics.rubberBand(offset: 10, limit: 100)
        let medium = TactilePhysics.rubberBand(offset: 60, limit: 100)
        let large = TactilePhysics.rubberBand(offset: 400, limit: 100)

        XCTAssertGreaterThan(small, 0)
        XCTAssertGreaterThan(medium, small)
        XCTAssertGreaterThan(large, medium)
        XCTAssertLessThan(large, 100)

        let negative = TactilePhysics.rubberBand(offset: -60, limit: 100)
        XCTAssertEqual(negative, -medium, accuracy: 0.001)
    }

    func testExpandedHitBoundsGuaranteesMinimum44PtTarget() {
        let smallRect = CGRect(x: 0, y: 0, width: 24, height: 24)
        let expanded = TactilePhysics.expandedHitBounds(for: smallRect)
        XCTAssertEqual(expanded.width, 44, accuracy: 0.001)
        XCTAssertEqual(expanded.height, 44, accuracy: 0.001)
        XCTAssertTrue(expanded.contains(CGPoint(x: -5, y: 12)))

        let button = MeridianButton(title: "OK", variant: .primary)
        button.frame = CGRect(x: 0, y: 0, width: 30, height: 30)
        XCTAssertTrue(button.point(inside: CGPoint(x: -4, y: 15), with: nil))
    }
}
