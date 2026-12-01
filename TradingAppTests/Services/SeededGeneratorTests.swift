import XCTest
@testable import TradingApp

final class SeededGeneratorTests: XCTestCase {

    func testSameSeedProducesIdenticalSequence() {
        var lhs = SeededGenerator(seed: 123_456)
        var rhs = SeededGenerator(seed: 123_456)

        for _ in 0..<100 {
            XCTAssertEqual(lhs.next(), rhs.next())
        }
    }

    func testDifferentSeedsProduceDifferentSequences() {
        var lhs = SeededGenerator(seed: 1)
        var rhs = SeededGenerator(seed: 2)

        let seqA = (0..<10).map { _ in lhs.next() }
        let seqB = (0..<10).map { _ in rhs.next() }
        XCTAssertNotEqual(seqA, seqB)
    }

    func testUnitDoublesStayStrictlyInsideOpenInterval() {
        var generator = SeededGenerator(seed: 99)
        for _ in 0..<1_000 {
            let value = generator.nextUnitDouble()
            XCTAssertGreaterThan(value, 0.0)
            XCTAssertLessThan(value, 1.0)
        }
    }

    func testStandardNormalProducesFiniteZeroCenteredSamples() {
        var generator = SeededGenerator(seed: 42)
        let samples = (0..<2_000).map { _ in generator.nextStandardNormal() }
        XCTAssertTrue(samples.allSatisfy(\.isFinite))
        let mean = samples.reduce(0.0, +) / Double(samples.count)
        XCTAssertLessThan(abs(mean), 0.1)
    }
}
