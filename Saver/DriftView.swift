import AppKit
import QuartzCore
import ScreenSaver

// NOTE: `scripts/build.sh` compiles Sources/DriftCore/*.swift together with this
// file into a single module named `Drift`, so DriftCore's types (DriftSimulation,
// DriftConfig, Segment, RGBA) are visible here without an import.

/// The screensaver's principal class. The explicit `@objc(DriftView)` name keeps
/// the Objective-C class name unmangled so Info.plist's `NSPrincipalClass` can
/// refer to it as plain `DriftView`.
@objc(DriftView)
final class DriftView: ScreenSaverView {

  // MARK: - Tuning

  /// Longest side, in pixels, of the offscreen buffer. Keeps CPU use low on
  /// Retina / 5K displays; the buffer is scaled up when drawn.
  private static let maxBufferLongSide: Double = 1600

  /// Buffer area (pixels) at which the full default particle count is used.
  /// Preview thumbnails get proportionally fewer particles.
  private static let referenceArea: Double = 1600 * 1000

  /// Minimum particle count for small (preview) views.
  private static let minPreviewParticles = 150

  /// Opacity of the black wash applied every frame; controls trail length.
  private static let fadeAlpha: CGFloat = 0.07

  /// Each frame, subtract this much (0...1) from every channel using
  /// `.plusDarker`. With 8-bit channels a pure alpha fade stalls at a faint grey
  /// (rounding keeps values below ~7/255 from ever decreasing); this small
  /// subtraction lets trails decay all the way to black.
  private static let residueSubtract: CGFloat = 2.0 / 255.0

  /// Clamp for the per-frame time step (seconds), so a stall or sleep/wake does
  /// not make particles jump.
  private static let minStep: Double = 1.0 / 240.0
  private static let maxStep: Double = 0.1

  // MARK: - State

  private let colorSpace: CGColorSpace = CGColorSpaceCreateDeviceRGB()
  private var buffer: CGContext?
  private var bufferWidth = 0
  private var bufferHeight = 0
  private var simulation: DriftSimulation?
  private var lastTimestamp: CFTimeInterval?
  /// False until our own init has run. NSView may call setFrameSize(_:) from
  /// inside super.init, before ScreenSaverView has recorded `isPreview`, so we
  /// must not size the simulation that early.
  private var isReady = false

  // MARK: - Init

  override init?(frame: NSRect, isPreview: Bool) {
    super.init(frame: frame, isPreview: isPreview)
    commonInit()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    commonInit()
  }

  private func commonInit() {
    animationTimeInterval = 1.0 / 30.0
    isReady = true

    // Sonoma+ workaround. Since macOS 14, third-party savers are hosted by
    // Apple's `legacyScreenSaver` process, which frequently does not terminate
    // (and keeps calling animateOneFrame on orphaned instances, burning CPU in
    // the background) after the screensaver is dismissed. Each activation then
    // adds another instance. The system does post this distributed notification
    // when the screensaver is about to stop, so for the real (non-preview)
    // saver we exit the host process shortly afterwards; macOS relaunches it
    // the next time the screensaver starts. The short delay lets the system
    // finish its own teardown first. Previews (System Settings thumbnail) are
    // left alone, since exiting there would kill the Settings preview host.
    if !isPreview {
      DistributedNotificationCenter.default().addObserver(
        self,
        selector: #selector(screenSaverWillStop(_:)),
        name: NSNotification.Name("com.apple.screensaver.willstop"),
        object: nil
      )
    }
  }

  deinit {
    // Selector-based observers are removed by object identity, so no stored
    // token needs to be read here.
    DistributedNotificationCenter.default().removeObserver(self)
  }

  @objc private func screenSaverWillStop(_ notification: Notification) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
      exit(0)
    }
  }

  // MARK: - ScreenSaverView

  override var hasConfigureSheet: Bool { false }

  override var configureSheet: NSWindow? { nil }

  override var isOpaque: Bool { true }

  override func startAnimation() {
    super.startAnimation()
    lastTimestamp = nil
    rebuildIfNeeded()
  }

  override func stopAnimation() {
    super.stopAnimation()
    lastTimestamp = nil
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    rebuildIfNeeded()
  }

  override func animateOneFrame() {
    rebuildIfNeeded()
    guard let ctx = buffer, let sim = simulation else { return }

    let now = CACurrentMediaTime()
    var dt = animationTimeInterval
    if let last = lastTimestamp {
      dt = now - last
    }
    lastTimestamp = now
    dt = min(max(dt, Self.minStep), Self.maxStep)

    let segments = sim.step(dt: dt)

    let fullRect = CGRect(x: 0, y: 0, width: bufferWidth, height: bufferHeight)

    // 1. Fade previous frames towards black (this is what makes the trails).
    ctx.setBlendMode(.normal)
    ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: Self.fadeAlpha)
    ctx.fill(fullRect)

    // 2. Subtract a tiny constant so 8-bit rounding can't leave grey residue.
    //    plusDarker: R = max(0, D + S - 1), so S = 1 - e subtracts e.
    let keep = 1.0 - Self.residueSubtract
    ctx.setBlendMode(.plusDarker)
    ctx.setFillColor(red: keep, green: keep, blue: keep, alpha: 1)
    ctx.fill(fullRect)

    // 3. Additive strokes for the glow.
    ctx.setBlendMode(.plusLighter)
    ctx.setLineCap(.round)
    for segment in segments {
      let color = segment.color
      guard color.a > 0, segment.width > 0 else { continue }
      ctx.setStrokeColor(
        red: CGFloat(color.r),
        green: CGFloat(color.g),
        blue: CGFloat(color.b),
        alpha: CGFloat(color.a)
      )
      ctx.setLineWidth(CGFloat(segment.width))
      ctx.beginPath()
      ctx.move(to: CGPoint(x: segment.x0, y: segment.y0))
      ctx.addLine(to: CGPoint(x: segment.x1, y: segment.y1))
      ctx.strokePath()
    }
    ctx.setBlendMode(.normal)

    setNeedsDisplay(bounds)
  }

  override func draw(_ rect: NSRect) {
    guard let cg = NSGraphicsContext.current?.cgContext else { return }
    cg.saveGState()
    defer { cg.restoreGState() }

    cg.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
    cg.fill(bounds)

    guard let image = buffer?.makeImage() else { return }
    cg.interpolationQuality = .medium
    cg.draw(image, in: bounds)
  }

  // MARK: - Buffer / simulation management

  /// (Re)creates the offscreen buffer and simulation when the view size changes.
  /// Cheap no-op when nothing changed.
  private func rebuildIfNeeded() {
    guard isReady else { return }
    let viewWidth = Double(bounds.width)
    let viewHeight = Double(bounds.height)
    guard viewWidth.isFinite, viewHeight.isFinite, viewWidth >= 1, viewHeight >= 1 else {
      return
    }

    let scale = min(1.0, Self.maxBufferLongSide / max(viewWidth, viewHeight))
    let width = max(1, Int((viewWidth * scale).rounded()))
    let height = max(1, Int((viewHeight * scale).rounded()))

    if buffer != nil, simulation != nil, width == bufferWidth, height == bufferHeight {
      return
    }

    guard let ctx = CGContext(
      data: nil,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: 0,
      space: colorSpace,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
      buffer = nil
      return
    }

    ctx.setShouldAntialias(true)
    ctx.setAllowsAntialiasing(true)
    ctx.setBlendMode(.normal)
    ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

    buffer = ctx
    bufferWidth = width
    bufferHeight = height

    // The buffer was just cleared, so there are no trails to preserve; a fresh
    // simulation also picks up the new pixels-per-point scale. (Size changes
    // are rare: display reconfiguration or a resized preview.)
    simulation = DriftSimulation(
      width: Double(width),
      height: Double(height),
      config: makeConfig(width: width, height: height, pixelsPerPoint: Double(width) / viewWidth)
    )
    lastTimestamp = nil
  }

  /// DriftConfig's speed, noise scale and line width are expressed in points,
  /// but the simulation runs in buffer pixels, so convert them using the
  /// buffer's pixels-per-point scale (<= 1). This keeps the on-screen look the
  /// same whatever the buffer resolution.
  private func makeConfig(width: Int, height: Int, pixelsPerPoint: Double) -> DriftConfig {
    var config = DriftConfig()
    let scale = (pixelsPerPoint.isFinite && pixelsPerPoint > 0) ? pixelsPerPoint : 1
    config.seed = UInt64.random(in: 1...UInt64.max)
    config.speed *= scale
    config.noiseScale /= scale
    config.lineWidth = max(1.0, config.lineWidth * scale)
    if isPreview {
      let area = Double(width) * Double(height)
      let full = config.particleCount
      let scaled = Int((Double(full) * area / Self.referenceArea).rounded())
      config.particleCount = min(full, max(Self.minPreviewParticles, scaled))
    }
    return config
  }
}
