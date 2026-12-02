import XCTest
import DriftCore

final class DriftSimulationTests: XCTestCase {
    private let frame = 1.0 / 30.0

    func testDefaults() {
        let c = DriftConfig()
        XCTAssertEqual(c.particleCount, 900)
        XCTAssertEqual(c.speed, 70)
        XCTAssertEqual(c.noiseScale, 0.0016)
        XCTAssertEqual(c.fieldEvolution, 0.06)
        XCTAssertEqual(c.hueCycleSeconds, 240)
        XCTAssertEqual(c.lineWidth, 1.4)
        XCTAssertEqual(c.seed, 0xD01F7)
        let sim = DriftSimulation(width: 800, height: 600)
        XCTAssertEqual(sim.particleCount, 900)
        XCTAssertEqual(sim.width, 800)
        XCTAssertEqual(sim.height, 600)
    }

    func testDeterminism() {
        let a = DriftSimulation(width: 1440, height: 900)
        let b = DriftSimulation(width: 1440, height: 900)
        for i in 0..<300 {
            let dt = i % 7 == 0 ? 0.05 : frame
            XCTAssertEqual(a.step(dt: dt), b.step(dt: dt), "diverged at step \(i)")
        }
    }

    func testDifferentSeedsDiffer() {
        var c = DriftConfig()
        c.seed = 12345
        let a = DriftSimulation(width: 1440, height: 900)
        let b = DriftSimulation(width: 1440, height: 900, config: c)
        XCTAssertNotEqual(a.step(dt: frame), b.step(dt: frame))
    }

    func testSegmentInvariantsOverLongRun() {
        let sim = DriftSimulation(width: 1280, height: 800)
        let cfg = sim.config
        var total = 0
        // ~40 s simulated: well past max lifetime, so many respawns happen.
        for _ in 0..<1200 {
            let segs = sim.step(dt: frame)
            XCTAssertLessThanOrEqual(segs.count, sim.particleCount)
            total += segs.count
            let maxLen = cfg.speed * DriftSimulation.maxSpeedFactor * frame * 1.0001
            for s in segs {
                for (x, y) in [(s.x0, s.y0), (s.x1, s.y1)] {
                    XCTAssertTrue(x >= 0 && x < sim.width, "x out of bounds: \(x)")
                    XCTAssertTrue(y >= 0 && y < sim.height, "y out of bounds: \(y)")
                }
                let len = ((s.x1 - s.x0) * (s.x1 - s.x0) + (s.y1 - s.y0) * (s.y1 - s.y0)).squareRoot()
                XCTAssertLessThanOrEqual(len, maxLen, "streak detected")
                XCTAssertGreaterThan(len, 0)
                for v in [s.color.r, s.color.g, s.color.b, s.color.a] {
                    XCTAssertTrue((0...1).contains(v), "color component out of range: \(v)")
                }
                XCTAssertLessThanOrEqual(s.color.a, 0.6 + 1e-12)
                XCTAssertEqual(s.width, cfg.lineWidth)
            }
        }
        // Most particles should be drawing most of the time.
        XCTAssertGreaterThan(Double(total) / 1200.0, Double(sim.particleCount) * 0.8)
    }

    func testRespawnsHappenAndEmitNoSegment() {
        let sim = DriftSimulation(width: 300, height: 200)
        var sawRespawn = false
        for _ in 0..<600 {
            if sim.step(dt: frame).count < sim.particleCount { sawRespawn = true }
        }
        XCTAssertTrue(sawRespawn)
    }

    func testHueAdvances() {
        var c = DriftConfig()
        c.hueCycleSeconds = 10
        let sim = DriftSimulation(width: 100, height: 100, config: c)
        let h0 = sim.currentBaseHue()
        for _ in 0..<75 { _ = sim.step(dt: frame) }   // 2.5 s = quarter cycle
        var d = sim.currentBaseHue() - h0
        if d < 0 { d += 1 }
        XCTAssertEqual(d, 0.25, accuracy: 1e-9)
        XCTAssertEqual(sim.time, 2.5, accuracy: 1e-9)
    }

    func testResizeKeepsParticlesInBounds() {
        let sim = DriftSimulation(width: 1920, height: 1080)
        for _ in 0..<30 { _ = sim.step(dt: frame) }
        sim.resize(width: 400, height: 300)
        XCTAssertEqual(sim.width, 400)
        XCTAssertEqual(sim.height, 300)
        XCTAssertEqual(sim.particleCount, 900)
        for _ in 0..<60 {
            for s in sim.step(dt: frame) {
                XCTAssertTrue(s.x0 >= 0 && s.x0 < 400 && s.y0 >= 0 && s.y0 < 300)
                XCTAssertTrue(s.x1 >= 0 && s.x1 < 400 && s.y1 >= 0 && s.y1 < 300)
            }
        }
        sim.resize(width: 2560, height: 1440)
        for s in sim.step(dt: frame) {
            XCTAssertTrue(s.x1 >= 0 && s.x1 < 2560 && s.y1 >= 0 && s.y1 < 1440)
        }
    }

    func testDegenerateSizesDoNotCrash() {
        for (w, h) in [(0.0, 0.0), (-10.0, 50.0), (50.0, -1.0), (.nan, .infinity), (0.5, 0.5)] {
            let sim = DriftSimulation(width: w, height: h)
            XCTAssertGreaterThan(sim.width, 0)
            XCTAssertGreaterThan(sim.height, 0)
            for _ in 0..<20 {
                for s in sim.step(dt: frame) {
                    XCTAssertTrue(s.x1 >= 0 && s.x1 < sim.width && s.y1 >= 0 && s.y1 < sim.height)
                }
            }
            sim.resize(width: 0, height: -5)
            XCTAssertEqual(sim.width, 1)
            XCTAssertEqual(sim.height, 1)
            _ = sim.step(dt: frame)
        }
    }

    func testDtEdgeCases() {
        let sim = DriftSimulation(width: 800, height: 600)
        XCTAssertTrue(sim.step(dt: 0).isEmpty)
        XCTAssertTrue(sim.step(dt: -1).isEmpty)
        XCTAssertTrue(sim.step(dt: .nan).isEmpty)
        XCTAssertEqual(sim.time, 0)
        // Huge dt is clamped to 0.1 s.
        let segs = sim.step(dt: 1_000_000)
        XCTAssertEqual(sim.time, 0.1, accuracy: 1e-12)
        let maxLen = sim.config.speed * DriftSimulation.maxSpeedFactor * 0.1 * 1.0001
        for s in segs {
            let len = ((s.x1 - s.x0) * (s.x1 - s.x0) + (s.y1 - s.y0) * (s.y1 - s.y0)).squareRoot()
            XCTAssertLessThanOrEqual(len, maxLen)
        }
        _ = sim.step(dt: .infinity)
    }

    func testOddConfigsDoNotCrash() {
        var c = DriftConfig()
        c.particleCount = 0
        XCTAssertTrue(DriftSimulation(width: 100, height: 100, config: c).step(dt: frame).isEmpty)
        c.particleCount = -5
        XCTAssertEqual(DriftSimulation(width: 100, height: 100, config: c).particleCount, 0)
        c = DriftConfig()
        c.particleCount = 10
        c.speed = .nan
        c.noiseScale = -1
        c.fieldEvolution = .infinity
        c.hueCycleSeconds = 0
        c.lineWidth = -2
        let sim = DriftSimulation(width: 100, height: 100, config: c)
        for _ in 0..<10 {
            for s in sim.step(dt: frame) {
                XCTAssertTrue(s.x1.isFinite && s.y1.isFinite)
                XCTAssertGreaterThan(s.width, 0)
            }
        }
    }

    func testPerformance300Steps() {
        let sim = DriftSimulation(width: 2560, height: 1440)
        let start = Date()
        var count = 0
        for _ in 0..<300 { count += sim.step(dt: frame).count }
        let elapsed = Date().timeIntervalSince(start)
        print("[perf] 300 steps x \(sim.particleCount) particles: \(String(format: "%.3f", elapsed)) s (\(count) segments)")
        XCTAssertLessThan(elapsed, 3.0)
    }
}
