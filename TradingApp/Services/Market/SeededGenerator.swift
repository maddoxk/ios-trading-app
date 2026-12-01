import Foundation

/// Deterministic SplitMix64 pseudo-random number generator conforming to `RandomNumberGenerator`.
/// Using the same seed produces the exact same market trajectory across runs and unit tests.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    /// Returns a uniform floating-point number strictly inside `(0.0, 1.0)`.
    mutating func nextUnitDouble() -> Double {
        let mantissa = Double(next() >> 11)
        let denominator = Double(1 << 53)
        let raw = mantissa / denominator
        return min(max(raw, 1e-12), 1.0 - 1e-12)
    }

    /// Generates an independent standard normal random variable `Z ~ N(0, 1)` via Box-Muller.
    mutating func nextStandardNormal() -> Double {
        let u1 = nextUnitDouble()
        let u2 = nextUnitDouble()
        return sqrt(-2.0 * log(u1)) * cos(2.0 * Double.pi * u2)
    }
}
