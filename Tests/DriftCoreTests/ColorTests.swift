import XCTest
import DriftCore

final class ColorTests: XCTestCase {
    private func assertColor(_ c: RGBA, _ r: Double, _ g: Double, _ b: Double, _ a: Double,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(c.r, r, accuracy: 1e-9, "r", file: file, line: line)
        XCTAssertEqual(c.g, g, accuracy: 1e-9, "g", file: file, line: line)
        XCTAssertEqual(c.b, b, accuracy: 1e-9, "b", file: file, line: line)
        XCTAssertEqual(c.a, a, accuracy: 1e-9, "a", file: file, line: line)
    }

    func testPrimaries() {
        assertColor(hsbToRGBA(h: 0, s: 1, b: 1, a: 1), 1, 0, 0, 1)
        assertColor(hsbToRGBA(h: 1.0 / 3.0, s: 1, b: 1, a: 1), 0, 1, 0, 1)
        assertColor(hsbToRGBA(h: 2.0 / 3.0, s: 1, b: 1, a: 0.5), 0, 0, 1, 0.5)
    }

    func testSecondaries() {
        assertColor(hsbToRGBA(h: 1.0 / 6.0, s: 1, b: 1, a: 1), 1, 1, 0, 1)   // yellow
        assertColor(hsbToRGBA(h: 0.5, s: 1, b: 1, a: 1), 0, 1, 1, 1)         // cyan
        assertColor(hsbToRGBA(h: 5.0 / 6.0, s: 1, b: 1, a: 1), 1, 0, 1, 1)   // magenta
    }

    func testWhiteBlackGray() {
        assertColor(hsbToRGBA(h: 0.37, s: 0, b: 1, a: 1), 1, 1, 1, 1)
        assertColor(hsbToRGBA(h: 0.37, s: 1, b: 0, a: 1), 0, 0, 0, 1)
        assertColor(hsbToRGBA(h: 0.9, s: 0, b: 0.5, a: 1), 0.5, 0.5, 0.5, 1)
    }

    func testHueWrapsAndInputsClamp() {
        assertColor(hsbToRGBA(h: 1, s: 1, b: 1, a: 1), 1, 0, 0, 1)
        assertColor(hsbToRGBA(h: -1.0 / 3.0, s: 1, b: 1, a: 1), 0, 0, 1, 1)
        assertColor(hsbToRGBA(h: 7.0 + 1.0 / 3.0, s: 1, b: 1, a: 1), 0, 1, 0, 1)
        assertColor(hsbToRGBA(h: 0, s: 2, b: 5, a: -3), 1, 0, 0, 0)
        let nan = hsbToRGBA(h: .nan, s: .nan, b: .nan, a: .nan)
        for v in [nan.r, nan.g, nan.b, nan.a] { XCTAssertTrue((0...1).contains(v)) }
    }

    func testAllOutputsInUnitRange() {
        var h = -2.0
        while h <= 2 {
            for s in stride(from: 0.0, through: 1.0, by: 0.25) {
                let c = hsbToRGBA(h: h, s: s, b: 0.9, a: 0.5)
                for v in [c.r, c.g, c.b, c.a] { XCTAssertTrue((0...1).contains(v)) }
            }
            h += 0.013
        }
    }
}
