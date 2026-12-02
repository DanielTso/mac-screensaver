# Drift

A calm, glowing macOS screensaver: about 900 particles drift through a slowly evolving flow field, leaving soft trails while the colours cycle.

Drift is a native `.saver` bundle written in Swift. It runs on macOS 11 Big Sur and later, on both Apple silicon and Intel Macs.

## Install on a Mac

1. **Download** `Drift.saver.zip` from the [latest release](https://github.com/DanielTso/mac-screensaver/releases/latest).
   (No release yet? Open the newest green run under the repo's **Actions** tab and download the `Drift-saver` artifact instead. It's a zip containing `Drift.saver.zip`, `install.sh` and `uninstall.sh`.)
2. **Unzip** it by double-clicking it in Finder.
3. **Install**, using either of these:
   - **Terminal:** `bash install.sh` (from the folder you unzipped into). This copies Drift to `~/Library/Screen Savers/`, clears the quarantine flag and opens Screen Saver settings.
   - **Finder:** double-click `Drift.saver` and choose to install it.
4. **Choose it:** System Settings → **Screen Saver** → Drift.
   On macOS 26 Tahoe it's under System Settings → **Wallpaper** → Screen Saver.

### If macOS blocks it

Drift is *ad-hoc signed* but not *notarized*. Notarization requires a paid ($99/yr) Apple Developer ID. So macOS may say Drift "can't be opened" or comes from an unidentified developer. The app isn't damaged. To allow it, do one of the following:

- In Terminal, run:

  ```sh
  xattr -dr com.apple.quarantine ~/Library/Screen\ Savers/Drift.saver
  ```

- Or open System Settings → **Privacy & Security**, scroll down, and click **Open Anyway** next to the Drift message.

`install.sh` already does the `xattr` step for you.

### Old version still showing?

macOS caches screensavers. Run `killall legacyScreenSaver` (or log out and back in, or reboot), then pick Drift again.

### Uninstall

Run `bash uninstall.sh`, or delete `~/Library/Screen Savers/Drift.saver`.

## Build from source on a Mac

```sh
xcode-select --install     # Command Line Tools; full Xcode not required
scripts/build.sh           # -> build/Drift.saver and build/Drift.saver.zip (universal)
scripts/smoke-test.sh      # optional: load the bundle and check it renders
scripts/install.sh         # install the fresh build
```

`build.sh` honours `VERSION` (bundle version, e.g. `VERSION=1.2.0`) and `ARCHS` (e.g. `ARCHS=arm64` for a faster local build).

## Develop on Linux / WSL

The simulation (`DriftCore`) is plain Swift + Foundation, so you can test it without a Mac:

```sh
docker run --rm -v "$PWD:/src" -w /src swift:6.0 swift test
```

The `.saver` bundle itself needs Apple's SDK, so GitHub Actions builds it on a macOS runner:

- Every push and pull request runs the Linux tests, then builds, verifies and smoke-tests `Drift.saver` on macOS, and uploads it as the `Drift-saver` artifact.
- Pushing a tag publishes a GitHub Release with the zip and install scripts attached:

  ```sh
  git tag v0.1.0 && git push origin v0.1.0
  ```

## Project layout

```text
.
├── Package.swift              # SwiftPM: DriftCore library + tests
├── Sources/DriftCore/         # simulation: particles, flow field, colour (Foundation only)
├── Tests/DriftCoreTests/      # XCTest unit tests (Linux + macOS)
├── Saver/
│   ├── DriftView.swift        # ScreenSaverView subclass: rendering
│   └── Info.plist             # bundle metadata (io.github.danieltso.drift)
├── scripts/
│   ├── build.sh               # swiftc -> universal, ad-hoc signed Drift.saver (+ zip)
│   ├── smoke-test.sh          # load the built bundle and check it draws
│   ├── install.sh             # install for the current user
│   └── uninstall.sh
├── .github/workflows/build.yml  # Linux tests, macOS build/smoke test, releases
└── docs/                      # architecture notes and ADRs
```

See [docs/architecture.md](docs/architecture.md) for how it fits together.

## Known issues

Since macOS 14 Sonoma, third-party screensavers run inside Apple's `legacyScreenSaver` host, which has known bugs that Drift can only partly work around:

- **Stale versions / caching:** after an update, the old bundle may keep running until you `killall legacyScreenSaver` or log out.
- **Leaked processes:** `legacyScreenSaver` doesn't always quit when the screensaver stops, so CPU stays busy in the background. Drift listens for `com.apple.screensaver.willstop` and exits its host process to avoid this.
- **Multiple monitors on Tahoe:** on macOS 26 some displays may show black or a frozen frame, and the preview in Settings can misbehave. Changing these is up to Apple.

## Contributing

Contributions are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## License

Released under the MIT license. See [LICENSE](LICENSE).
