import XCTest
import DriftCore

final class NoiseAndRNGTests: XCTestCase {
    func testSplitMixIsDeterministic() {
        var a = SplitMix64(seed: 42)
        var b = SplitMix64(seed: 42)
        var c = SplitMix64(seed: 43)
        var differs = false
        for _ in 0..<100 {
            let va = a.next()
            XCTAssertEqual(va, b.next())
            if va != c.next() { differs = true }
        }
        XCTAssertTrue(differs)
    }

    func testSplitMixKnownValue() {
        // Reference value for SplitMix64 with seed 0 (first output).
        var r = SplitMix64(seed: 0)
        XCTAssertEqual(r.next(), 0xE220_A839_7B1D_CDAF)
    }

    func testUnitRange() {
        var r = SplitMix64(seed: 7)
        for _ in 0..<10_000 {
            let u = r.nextUnit()
            XCTAssertGreaterThanOrEqual(u, 0)
            XCTAssertLessThan(u, 1)
        }
    }

    func testNoiseRangeAndSmoothness() {
        let n = GradientNoise3D(seed: 1)
        var r = SplitMix64(seed: 99)
        var minV = 1.0, maxV = -1.0
        for _ in 0..<20_000 {
            let x = r.nextDouble(-50, 50), y = r.nextDouble(-50, 50), z = r.nextDouble(0, 1000)
            let v = n.sample(x, y, z)
            minV = min(minV, v)
            maxV = max(maxV, v)
            XCTAssertLessThanOrEqual(abs(v), 1.0001)
            // Continuity: tiny step -> tiny change.
            XCTAssertLessThan(abs(n.sample(x + 1e-4, y, z) - v), 0.01)
        }
        XCTAssertLessThan(minV, -0.3)
        XCTAssertGreaterThan(maxV, 0.3)
        XCTAssertEqual(n.sample(.nan, 0, 0), 0)
        XCTAssertEqual(n.sample(3, 4, 0), 0, accuracy: 1e-12)  // zero at lattice points
    }

    func testNoiseDeterministicPerSeed() {
        let a = GradientNoise3D(seed: 5), b = GradientNoise3D(seed: 5), c = GradientNoise3D(seed: 6)
        XCTAssertEqual(a.sample(1.3, 2.7, 0.4), b.sample(1.3, 2.7, 0.4))
        XCTAssertNotEqual(a.sample(1.3, 2.7, 0.4), c.sample(1.3, 2.7, 0.4))
    }
}
