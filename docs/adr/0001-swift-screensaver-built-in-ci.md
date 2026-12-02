# 1. Swift screensaver, built and released in CI

- **Status:** Accepted
- **Date:** 2026-12-01

## Context

macOS screensavers must be native `.saver` bundles that load into the system's screensaver host (`legacyScreenSaver` since Sonoma). Building one needs Apple's SDK and toolchain (`ScreenSaver.framework`, `codesign`, `lipo`), which only run on macOS. Development happens on Windows/WSL Ubuntu with no Mac available. The end user is a friend who installs the result on a MacBook, so the build has to produce a ready-to-install artifact without anyone running Xcode.

## Decision

- Write the screensaver in **Swift** against **ScreenSaver.framework**. Keep the simulation in a Foundation-only `DriftCore` library so it can be unit-tested on Linux.
- Build with a **plain `swiftc` shell script** (`scripts/build.sh`), not an Xcode project. It produces a universal (arm64 + x86_64) `Drift.saver` and a zip.
- Use **GitHub Actions** for everything that needs macOS. A `macos-latest` runner tests, builds, verifies the signature and architectures, and smoke-tests the bundle on every push. On `v*` tags it publishes a GitHub Release.
- **Ad-hoc sign** the bundle for now (`codesign --sign -`). No Apple Developer ID.

## Consequences

- The dev loop for the simulation is fast and local (`swift test` in Docker). Changes to the renderer can only be verified through CI and by the person with the Mac.
- The bundle is not signed with a Developer ID and not notarized. Downloads get the quarantine flag, and Gatekeeper may block them. Users must clear quarantine (`install.sh` does `xattr -dr com.apple.quarantine`) or approve it under Privacy & Security → Open Anyway. The README documents this.
- The build script reuses the same source files as SwiftPM, so the two build descriptions must stay in step (new source directories need adding to both).
- **Future:** with an Apple Developer Program membership, add Developer ID signing and notarization to CI. Import the certificate from encrypted secrets into a temporary keychain, sign with `--options runtime`, submit with `xcrun notarytool submit --wait` using an App Store Connect API key, then `xcrun stapler staple`. This removes the quarantine step for users.
