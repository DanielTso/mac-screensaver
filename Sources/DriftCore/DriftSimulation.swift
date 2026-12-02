import Foundation

/// A single line segment to draw this frame. Coordinates use a bottom-left origin, y up.
public struct Segment: Equatable {
    public var x0: Double
    public var y0: Double
    public var x1: Double
    public var y1: Double
    public var color: RGBA
    public var width: Double

    public init(x0: Double, y0: Double, x1: Double, y1: Double, color: RGBA, width: Double) {
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
        self.color = color
        self.width = width
    }
}

/// Tunable parameters for the simulation. All values are sanitized internally, so any input is safe.
public struct DriftConfig {
    /// Number of particles. Default 900.
    public var particleCount: Int
    /// Base particle speed in points per second. Default 70.
    public var speed: Double
    /// Flow-field frequency per point. Default 0.0016.
    public var noiseScale: Double
    /// Speed of the noise field's time axis, per second. Default 0.06.
    public var fieldEvolution: Double
    /// Seconds for a full trip around the hue wheel. Default 240. Values <= 0 freeze the hue.
    public var hueCycleSeconds: Double
    /// Segment line width in points. Default 1.4.
    public var lineWidth: Double
    /// RNG seed; equal seeds (and equal inputs) produce identical output. Default 0xD01F7.
    public var seed: UInt64

    public init() {
        particleCount = 900
        speed = 70
        noiseScale = 0.0016
        fieldEvolution = 0.06
        hueCycleSeconds = 240
        lineWidth = 1.4
        seed = 0xD01F7
    }
}

/// Platform-independent particle flow-field simulation for the Drift screensaver.
///
/// Particles follow a slowly evolving 2D flow field derived from 3D gradient noise (z = time).
/// Each call to `step(dt:)` returns one short segment per particle that moved; the renderer is
/// expected to draw them over a slowly fading buffer to produce trails.
public final class DriftSimulation {
    // MARK: Tunables (fixed design constants)

    /// Max per-particle speed multiplier; segments are never longer than `speed * maxSpeedFactor * dt`.
    public static let maxSpeedFactor: Double = 1.25
    static let minSpeedFactor: Double = 0.75
    static let minLifetime: Double = 4
    static let maxLifetime: Double = 12
    static let fadeSeconds: Double = 1.2
    static let maxDt: Double = 0.1
    static let hueSpread: Double = 0.05         // +/- around the base hue
    static let minSaturation: Double = 0.65
    static let maxSaturation: Double = 0.85
    static let brightness: Double = 0.9
    static let minAlpha: Double = 0.35
    static let maxAlpha: Double = 0.6
    /// Noise value -> angle multiplier. Gradient noise mostly lives in about ±0.7, so 2π covers all directions.
    static let angleRange: Double = 2 * Double.pi

    private struct Particle {
        var x: Double
        var y: Double
        var age: Double
        var lifetime: Double
        var speedFactor: Double
        var hueOffset: Double
        var saturation: Double
        var alpha: Double
    }

    public private(set) var width: Double
    public private(set) var height: Double
    /// The (sanitized) configuration in use.
    public let config: DriftConfig
    /// Simulated seconds elapsed (sum of clamped dt values).
    public private(set) var time: Double = 0

    public var particleCount: Int { particles.count }

    private var particles: [Particle]
    private var rng: SplitMix64
    private let noise: GradientNoise3D
    private let hueStart: Double

    public init(width: Double, height: Double, config: DriftConfig = DriftConfig()) {
        let config = DriftSimulation.sanitize(config)
        self.config = config
        self.width = DriftSimulation.sanitizeDimension(width)
        self.height = DriftSimulation.sanitizeDimension(height)
        var rng = SplitMix64(seed: config.seed)
        self.hueStart = rng.nextUnit()
        self.rng = rng
        self.noise = GradientNoise3D(seed: config.seed)
        self.particles = []

        particles.reserveCapacity(config.particleCount)
        for _ in 0..<config.particleCount {
            var p = makeParticle()
            // Stagger initial ages so particles don't all fade in/out in lockstep.
            p.age = rng.nextUnit() * p.lifetime
            particles.append(p)
        }
    }

    /// Changes the field size. Particles are kept; any that are now out of bounds are respawned.
    public func resize(width: Double, height: Double) {
        self.width = DriftSimulation.sanitizeDimension(width)
        self.height = DriftSimulation.sanitizeDimension(height)
        for i in particles.indices where !inBounds(particles[i].x, particles[i].y) {
            particles[i] = makeParticle()
        }
    }

    /// Advances the simulation by `dt` seconds (clamped to 0...0.1) and returns the segments to draw.
    /// A particle that respawns this frame emits no segment, so there are never streaks across the screen.
    public func step(dt: Double) -> [Segment] {
        let dt = dt.isFinite ? min(max(dt, 0), DriftSimulation.maxDt) : 0
        guard dt > 0, !particles.isEmpty else { return [] }

        time += dt

        let scale = config.noiseScale
        let z = time * config.fieldEvolution
        let baseSpeed = config.speed
        let lineWidth = config.lineWidth
        let baseHue = currentBaseHue()
        let fade = DriftSimulation.fadeSeconds
        let angleRange = DriftSimulation.angleRange
        let brightness = DriftSimulation.brightness
        let w = width, h = height

        var segments: [Segment] = []
        segments.reserveCapacity(particles.count)

        for i in particles.indices {
            var p = particles[i]
            p.age += dt

            let angle = noise.sample(p.x * scale, p.y * scale, z) * angleRange
            let dist = baseSpeed * p.speedFactor * dt
            let nx = p.x + cos(angle) * dist
            let ny = p.y + sin(angle) * dist

            if p.age >= p.lifetime || !(nx >= 0 && nx < w && ny >= 0 && ny < h) {
                respawn(&p)
            } else {
                // Soft fade in at birth and out before death.
                let envelope = min(1, p.age / fade, (p.lifetime - p.age) / fade)
                let color = hsbToRGBA(h: baseHue + p.hueOffset,
                                      s: p.saturation,
                                      b: brightness,
                                      a: p.alpha * max(0, envelope))
                segments.append(Segment(x0: p.x, y0: p.y, x1: nx, y1: ny, color: color, width: lineWidth))
                p.x = nx
                p.y = ny
            }
            particles[i] = p
        }
        return segments
    }

    /// Base hue (0..<1) at the current simulation time.
    public func currentBaseHue() -> Double {
        let cycle = config.hueCycleSeconds
        let raw = cycle > 0 ? hueStart + time / cycle : hueStart
        return raw - floor(raw)
    }

    // MARK: - Private

    @inline(__always)
    private func inBounds(_ x: Double, _ y: Double) -> Bool {
        x >= 0 && x < width && y >= 0 && y < height
    }

    private func randomPosition(_ extent: Double) -> Double {
        let v = rng.nextUnit() * extent
        return v < extent ? v : extent.nextDown   // guard against rounding up to the edge
    }

    private func makeParticle() -> Particle {
        Particle(
            x: randomPosition(width),
            y: randomPosition(height),
            age: 0,
            lifetime: rng.nextDouble(DriftSimulation.minLifetime, DriftSimulation.maxLifetime),
            speedFactor: rng.nextDouble(DriftSimulation.minSpeedFactor, DriftSimulation.maxSpeedFactor),
            hueOffset: rng.nextDouble(-DriftSimulation.hueSpread, DriftSimulation.hueSpread),
            saturation: rng.nextDouble(DriftSimulation.minSaturation, DriftSimulation.maxSaturation),
            alpha: rng.nextDouble(DriftSimulation.minAlpha, DriftSimulation.maxAlpha)
        )
    }

    private func respawn(_ p: inout Particle) {
        p = makeParticle()
    }

    static func sanitizeDimension(_ v: Double) -> Double {
        (v.isFinite && v > 0) ? v : 1
    }

    static func sanitize(_ c: DriftConfig) -> DriftConfig {
        var c = c
        c.particleCount = min(max(c.particleCount, 0), 100_000)
        if !(c.speed.isFinite && c.speed >= 0) { c.speed = 70 }
        if !(c.noiseScale.isFinite && c.noiseScale > 0) { c.noiseScale = 0.0016 }
        if !c.fieldEvolution.isFinite { c.fieldEvolution = 0.06 }
        if !c.hueCycleSeconds.isFinite { c.hueCycleSeconds = 240 }
        if !(c.lineWidth.isFinite && c.lineWidth > 0) { c.lineWidth = 1.4 }
        return c
    }
}
