# Architecture

Drift has three parts. A platform-independent simulation (`DriftCore`). A thin macOS renderer (`DriftView`). A script-based build that CI runs on a macOS runner.

```text
 Sources/DriftCore  ──┐                          ┌─> build/Drift.saver (universal, ad-hoc signed)
 (pure Swift)         ├─ scripts/build.sh ──────>┤
 Saver/DriftView      │  swiftc, one module      └─> build/Drift.saver.zip ─> Actions artifact / Release
 Saver/Info.plist   ──┘  "Drift" per arch, lipo
```

## Components

### DriftCore: simulation (`Sources/DriftCore`)

- Pure Swift, imports only Foundation. It builds and tests on Linux and macOS.
- Holds about 900 particles. Each frame, every particle samples an evolving noise-based flow field at its position and moves along it. Particles that leave the field or reach the end of their life respawn.
- A global hue drifts slowly over time, so each particle's colour derives from the shared hue plus a small per-particle offset.
- It has no knowledge of screens, pixels or AppKit. It works in normalized coordinates and exposes positions (current and previous) plus colours for the renderer to draw.

### DriftView: renderer (`Saver/DriftView.swift`)

- An `@objc(DriftView)` subclass of `ScreenSaverView`, set as `NSPrincipalClass` in `Saver/Info.plist`. Bundle id is `io.github.danieltso.drift`, minimum macOS 11.
- Owns a `DriftCore` simulation and an offscreen `CGContext` bitmap. It runs at 30 fps (`animationTimeInterval = 1/30`).
- Draws trails by fading the previous frame slightly instead of clearing it. Each particle's segment is drawn with additive blending, so dense areas glow.
- Contains the Sonoma+ `willstop` workaround (see below).

### Build and CI (`scripts/`, `.github/workflows/build.yml`)

- `scripts/build.sh` compiles DriftCore and Saver sources together with `swiftc` into one module named `Drift`. It builds once for `arm64` and once for `x86_64`, `lipo`s them into a universal binary, assembles `build/Drift.saver`, ad-hoc codesigns it and zips it. It honours `VERSION` and `ARCHS`.
- `scripts/smoke-test.sh` loads the built bundle, instantiates the view, animates frames and asserts that non-black pixels were produced.
- `scripts/install.sh` / `uninstall.sh` are for end users.
- The GitHub Actions workflow has three jobs. `core-tests` runs `swift test` in a `swift:6.0` container on Linux. `macos` runs `swift test`, `build.sh`, `codesign --verify`, a `lipo` architecture check and `smoke-test.sh`, then uploads the `Drift-saver` artifact. `release` runs on `v*` tags and creates a GitHub Release using `gh`.

## Data flow per frame

1. The `ScreenSaverView` timer fires `animateOneFrame()` (about every 33 ms).
2. `DriftView` advances the simulation by one step. Each particle samples the flow field, updates its velocity and position, ages, and maybe respawns. The hue advances.
3. `DriftView` fades the offscreen buffer a little toward black, which shortens the trails.
4. For each particle, it strokes a short line from previous to current position (scaled to buffer pixels) in the particle's colour with additive blending.
5. The buffer becomes a `CGImage`, and `draw(_:)` scales it up to fill the view's bounds.

## Why a reduced-resolution offscreen buffer

- **Trails need persistence.** The fade-and-accumulate effect relies on keeping last frame's pixels. A bitmap context that DriftView owns gives full control over that, independent of how AppKit manages the view's backing store.
- **Cost.** A full-resolution Retina 5K display has about 15 M pixels per frame to fade. Rendering at a fraction of the resolution cuts fill-rate cost by an order of magnitude. That keeps CPU and power low, which matters for a screensaver that may run for hours, possibly on several displays at once.
- **Looks.** Upscaling softens the lines, which adds to the glow, so the lower resolution is hardly visible in this style.

## Why one `swiftc` module instead of an Xcode project

- The development machine is Windows/WSL with no Mac, so an `.xcodeproj` can't be created, opened or kept in sync locally.
- A plain shell script is reproducible and diffable. It runs the same way on a GitHub Actions macOS runner and on any Mac with only the Command Line Tools installed (no full Xcode).
- Compiling DriftCore's sources directly into the `Drift` module avoids embedding a separate framework or dynamic library inside the `.saver` bundle. One self-contained Mach-O is easier to sign and less fragile to load inside `legacyScreenSaver`.
- SwiftPM still describes `DriftCore` for `swift test`. The script reuses the same source files, so there's one source of truth.

## Testing strategy

| Layer | Where | What |
| --- | --- | --- |
| Simulation | Linux (Docker/CI) and macOS CI, `swift test` | Simulation behaviour, e.g. deterministic with a fixed seed, particles stay in bounds and respawn, hue cycling wraps |
| Bundle | macOS CI | `codesign --verify --deep --strict`, `lipo -archs` contains `arm64` and `x86_64` |
| Rendering | macOS CI, `scripts/smoke-test.sh` | Bundle loads, `DriftView` instantiates via its principal class, animating frames produces non-black pixels |
| On a real Mac | Manual | Install via the release zip, pick it in Settings, check preview, full screen and multiple displays |

Most logic lives in `DriftCore` so it can be tested on the Linux dev box. CI is the source of truth for anything that needs macOS.

## The `willstop` workaround

Since macOS 14 Sonoma, third-party screensavers are hosted by `legacyScreenSaver`. That process often keeps running after the screensaver is dismissed, still animating invisibly and burning CPU. Old instances also pile up and cache old bundle versions. `DriftView` subscribes to the distributed notification `com.apple.screensaver.willstop` and calls `exit(0)` when it arrives. That ends the host process cleanly, and macOS starts a fresh one the next time the screensaver activates. The trade-off: this is a blunt instrument that depends on Apple's undocumented behaviour, so it should be revisited if Apple fixes the host.

## Decisions

Record significant decisions as short ADRs in `docs/adr/` (one file per decision).

- [ADR 0001: Swift screensaver built in CI](adr/0001-swift-screensaver-built-in-ci.md)
