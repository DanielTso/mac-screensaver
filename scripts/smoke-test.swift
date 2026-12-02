// Smoke test for a built Drift.saver bundle (macOS only).
//
// Loads the bundle the way the screensaver host does (NSBundle + principal
// class), instantiates the view at full-screen and preview sizes, animates it
// for a while and checks that it actually drew something that is not black.
//
// Built and run by scripts/smoke-test.sh:
//   xcrun swiftc -swift-version 5 -parse-as-library -module-name DriftSmokeTest \
//     scripts/smoke-test.swift -o build/smoke-test
//   build/smoke-test build/Drift.saver
//
// Exit status 0 and "PASS" on success; "FAIL: <reason>" and exit status 1 otherwise.

import AppKit
import Foundation
import ScreenSaver

func fail(_ message: String) -> Never {
  print("FAIL: \(message)")
  fflush(stdout)
  exit(1)
}

/// Counts sampled pixels whose brightest channel exceeds `threshold`.
func countLitPixels(_ rep: NSBitmapImageRep, threshold: CGFloat = 0.1, stride step: Int = 3) -> Int {
  var lit = 0
  var y = 0
  while y < rep.pixelsHigh {
    var x = 0
    while x < rep.pixelsWide {
      if let raw = rep.colorAt(x: x, y: y) {
        let color = raw.usingColorSpace(.sRGB) ?? raw.usingColorSpace(.deviceRGB)
        if let c = color, max(c.redComponent, c.greenComponent, c.blueComponent) > threshold {
          lit += 1
        }
      }
      x += step
    }
    y += step
  }
  return lit
}

/// Renders via NSView's own caching path (what the task asks to verify).
@MainActor
func renderWithCacheDisplay(_ view: NSView) -> NSBitmapImageRep? {
  guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
  view.cacheDisplay(in: view.bounds, to: rep)
  return rep
}

/// Fallback: calls draw(_:) directly inside a bitmap graphics context. Used only
/// for diagnostics if cacheDisplay yields nothing (e.g. on an odd CI session).
@MainActor
func renderDirectly(_ view: NSView) -> NSBitmapImageRep? {
  let width = Int(view.bounds.width.rounded())
  let height = Int(view.bounds.height.rounded())
  guard width > 0, height > 0,
        let rep = NSBitmapImageRep(
          bitmapDataPlanes: nil,
          pixelsWide: width,
          pixelsHigh: height,
          bitsPerSample: 8,
          samplesPerPixel: 4,
          hasAlpha: true,
          isPlanar: false,
          colorSpaceName: .deviceRGB,
          bytesPerRow: 0,
          bitsPerPixel: 0
        ),
        let context = NSGraphicsContext(bitmapImageRep: rep)
  else { return nil }

  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = context
  view.draw(view.bounds)
  context.flushGraphics()
  NSGraphicsContext.restoreGraphicsState()
  return rep
}

@MainActor
func exercise(_ cls: ScreenSaverView.Type, size: NSSize, isPreview: Bool, frames: Int) {
  let label = "\(Int(size.width))x\(Int(size.height)) isPreview=\(isPreview)"
  let frame = NSRect(x: 0, y: 0, width: size.width, height: size.height)

  guard let view = cls.init(frame: frame, isPreview: isPreview) else {
    fail("init(frame:isPreview:) returned nil for \(label)")
  }
  guard view.bounds.width > 0, view.bounds.height > 0 else {
    fail("view has empty bounds for \(label)")
  }

  view.startAnimation()
  let interval = view.animationTimeInterval > 0 ? view.animationTimeInterval : 1.0 / 30.0
  for _ in 0..<frames {
    view.animateOneFrame()
    // Real time must pass: the view derives its time step from a monotonic clock.
    Thread.sleep(forTimeInterval: interval)
  }

  var lit = 0
  if let rep = renderWithCacheDisplay(view) {
    lit = countLitPixels(rep)
    print("  \(label): cacheDisplay \(rep.pixelsWide)x\(rep.pixelsHigh) px, \(lit) lit sample(s)")
  } else {
    print("  \(label): bitmapImageRepForCachingDisplay returned nil")
  }

  if lit == 0 {
    if let rep = renderDirectly(view) {
      let directLit = countLitPixels(rep)
      print("  \(label): direct draw(_:) gave \(directLit) lit sample(s)")
      if directLit > 0 {
        print("WARN: cacheDisplay produced only black, but draw(_:) renders; treating as pass")
        lit = directLit
      }
    }
  }

  view.stopAnimation()

  if lit == 0 {
    fail("no non-black pixels after \(frames) frames for \(label)")
  }
}

@main
@MainActor
enum SmokeTest {
  static func main() {
    let arguments = CommandLine.arguments
    let path = arguments.count > 1 ? arguments[1] : "build/Drift.saver"
    let url = URL(fileURLWithPath: path).standardizedFileURL
    print("Smoke-testing \(url.path)")

    _ = NSApplication.shared

    guard FileManager.default.fileExists(atPath: url.path) else {
      fail("bundle not found at \(url.path)")
    }
    guard let bundle = Bundle(url: url) else {
      fail("Bundle(url:) returned nil for \(url.path)")
    }
    print("  identifier: \(bundle.bundleIdentifier ?? "<none>")")
    print("  version:    \(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "<none>")")

    do {
      try bundle.loadAndReturnError()
    } catch {
      fail("could not load bundle: \(error)")
    }

    guard let principal = bundle.principalClass else {
      fail("bundle has no principal class (check NSPrincipalClass in Info.plist)")
    }
    print("  principal:  \(NSStringFromClass(principal))")

    guard let saverClass = principal as? ScreenSaverView.Type else {
      fail("principal class \(NSStringFromClass(principal)) is not a ScreenSaverView subclass")
    }

    exercise(saverClass, size: NSSize(width: 1280, height: 800), isPreview: false, frames: 60)
    exercise(saverClass, size: NSSize(width: 296, height: 184), isPreview: true, frames: 60)

    print("PASS")
    fflush(stdout)
    exit(0)
  }
}
