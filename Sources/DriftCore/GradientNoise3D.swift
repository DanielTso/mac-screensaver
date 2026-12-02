import Foundation

/// Seeded 3D gradient noise (Ken Perlin's "improved noise" algorithm, own implementation).
/// Output is roughly in -1...1 (typically within about ±0.7), continuous and smooth.
public struct GradientNoise3D {
    /// Permutation table duplicated to 512 entries to avoid wrapping on lookup.
    private let perm: [Int]

    public init(seed: UInt64) {
        var rng = SplitMix64(seed: seed ^ 0x6E6F_6973_6533_44)  // decorrelate from other users of the seed
        var p = Array(0..<256)
        // Fisher-Yates shuffle
        var i = 255
        while i > 0 {
            let j = rng.nextInt(below: i + 1)
            p.swapAt(i, j)
            i -= 1
        }
        perm = p + p
    }

    @inline(__always)
    private static func fade(_ t: Double) -> Double {
        t * t * t * (t * (t * 6 - 15) + 10)
    }

    @inline(__always)
    private static func lerp(_ t: Double, _ a: Double, _ b: Double) -> Double {
        a + t * (b - a)
    }

    @inline(__always)
    private static func grad(_ hash: Int, _ x: Double, _ y: Double, _ z: Double) -> Double {
        // 12 cube-edge gradients (+4 repeats), as in improved Perlin noise.
        switch hash & 15 {
        case 0: return x + y
        case 1: return -x + y
        case 2: return x - y
        case 3: return -x - y
        case 4: return x + z
        case 5: return -x + z
        case 6: return x - z
        case 7: return -x - z
        case 8: return y + z
        case 9: return -y + z
        case 10: return y - z
        case 11: return -y - z
        case 12: return x + y
        case 13: return -y + z
        case 14: return -x + y
        default: return -y - z
        }
    }

    /// Samples the noise field. Non-finite inputs return 0.
    public func sample(_ x: Double, _ y: Double, _ z: Double) -> Double {
        guard x.isFinite, y.isFinite, z.isFinite else { return 0 }
        let fx = floor(x), fy = floor(y), fz = floor(z)
        // Wrap lattice coordinates into 0...255 (works for negatives and very large values).
        let xi = Int(fx.truncatingRemainder(dividingBy: 256)) & 255
        let yi = Int(fy.truncatingRemainder(dividingBy: 256)) & 255
        let zi = Int(fz.truncatingRemainder(dividingBy: 256)) & 255
        let xf = x - fx, yf = y - fy, zf = z - fz
        let u = Self.fade(xf), v = Self.fade(yf), w = Self.fade(zf)

        return perm.withUnsafeBufferPointer { p -> Double in
            let a = p[xi] + yi
            let aa = p[a] + zi
            let ab = p[a + 1] + zi
            let b = p[xi + 1] + yi
            let ba = p[b] + zi
            let bb = p[b + 1] + zi

            let x1 = Self.lerp(u, Self.grad(p[aa], xf, yf, zf), Self.grad(p[ba], xf - 1, yf, zf))
            let x2 = Self.lerp(u, Self.grad(p[ab], xf, yf - 1, zf), Self.grad(p[bb], xf - 1, yf - 1, zf))
            let y1 = Self.lerp(v, x1, x2)
            let x3 = Self.lerp(u, Self.grad(p[aa + 1], xf, yf, zf - 1), Self.grad(p[ba + 1], xf - 1, yf, zf - 1))
            let x4 = Self.lerp(u, Self.grad(p[ab + 1], xf, yf - 1, zf - 1), Self.grad(p[bb + 1], xf - 1, yf - 1, zf - 1))
            let y2 = Self.lerp(v, x3, x4)
            return Self.lerp(w, y1, y2)
        }
    }
}
