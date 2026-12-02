import Foundation

/// A color with straight (non-premultiplied) components, each in 0...1.
public struct RGBA: Equatable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }
}

/// Converts hue/saturation/brightness (HSB, a.k.a. HSV) to RGBA.
///
/// - Parameters:
///   - h: Hue in turns; any value is accepted and wrapped into 0..<1 (0 = red, 1/3 = green, 2/3 = blue).
///   - s: Saturation, clamped to 0...1.
///   - b: Brightness, clamped to 0...1.
///   - a: Alpha, clamped to 0...1.
public func hsbToRGBA(h: Double, s: Double, b: Double, a: Double) -> RGBA {
    let s = clampUnit(s)
    let v = clampUnit(b)
    let alpha = clampUnit(a)

    var hue = h.isFinite ? h - floor(h) : 0   // wrap into [0, 1)
    if hue >= 1 { hue = 0 }

    if s == 0 {
        return RGBA(r: v, g: v, b: v, a: alpha)
    }

    let h6 = hue * 6
    let sector = Int(h6)           // 0...5
    let f = h6 - Double(sector)
    let p = v * (1 - s)
    let q = v * (1 - s * f)
    let t = v * (1 - s * (1 - f))

    let rgb: (Double, Double, Double)
    switch sector {
    case 0: rgb = (v, t, p)
    case 1: rgb = (q, v, p)
    case 2: rgb = (p, v, t)
    case 3: rgb = (p, q, v)
    case 4: rgb = (t, p, v)
    default: rgb = (v, p, q)
    }
    return RGBA(r: clampUnit(rgb.0), g: clampUnit(rgb.1), b: clampUnit(rgb.2), a: alpha)
}

@inline(__always)
func clampUnit(_ x: Double) -> Double {
    if !(x > 0) { return 0 }   // also maps NaN to 0
    return x < 1 ? x : 1
}
