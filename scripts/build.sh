#!/usr/bin/env bash
# Build Drift.saver: a universal (arm64 + x86_64), ad-hoc signed screensaver
# bundle, plus a zip of it for distribution.
#
# Usage:   scripts/build.sh
# Env:     ARCHS    architectures to build (default: "arm64 x86_64")
#          VERSION  overrides CFBundleShortVersionString (a leading "v" is dropped)
# Output:  build/Drift.saver and build/Drift.saver.zip
#
# DriftCore (simulation) and Saver (ScreenSaverView) sources are compiled
# together into ONE Swift module named "Drift", so the Saver code uses the
# DriftCore types without importing anything.
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: build.sh must run on macOS (it needs Xcode or the Command Line Tools)." >&2
  echo "       On Linux/WSL you can only test DriftCore: swift test" >&2
  exit 1
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

ARCHS="${ARCHS:-arm64 x86_64}"
MIN_MACOS="11.0"
BUILD_DIR="build"
OBJ_DIR="$BUILD_DIR/obj"
SAVER="$BUILD_DIR/Drift.saver"
ZIP="$BUILD_DIR/Drift.saver.zip"

shopt -s nullglob
CORE_SOURCES=(Sources/DriftCore/*.swift)
SAVER_SOURCES=(Saver/*.swift)
shopt -u nullglob

if [[ ${#CORE_SOURCES[@]} -eq 0 ]]; then
  echo "error: no Swift sources found in Sources/DriftCore" >&2
  exit 1
fi
if [[ ${#SAVER_SOURCES[@]} -eq 0 ]]; then
  echo "error: no Swift sources found in Saver" >&2
  exit 1
fi

SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
echo "==> SDK: $SDK_PATH"
xcrun swiftc --version

rm -rf "$BUILD_DIR"
mkdir -p "$OBJ_DIR" "$SAVER/Contents/MacOS"

SLICES=()
for arch in $ARCHS; do
  out="$OBJ_DIR/Drift-$arch"
  echo "==> Compiling for $arch"
  xcrun swiftc \
    -swift-version 5 \
    -O \
    -whole-module-optimization \
    -module-name Drift \
    -sdk "$SDK_PATH" \
    -target "$arch-apple-macos$MIN_MACOS" \
    -emit-library \
    -o "$out" \
    "${CORE_SOURCES[@]}" "${SAVER_SOURCES[@]}" \
    -framework ScreenSaver \
    -framework AppKit \
    -framework QuartzCore \
    -Xlinker -install_name -Xlinker @rpath/Drift
  SLICES+=("$out")
done

if [[ ${#SLICES[@]} -eq 0 ]]; then
  echo "error: ARCHS is empty" >&2
  exit 1
fi

echo "==> Assembling $SAVER"
xcrun lipo -create "${SLICES[@]}" -output "$SAVER/Contents/MacOS/Drift"
xcrun lipo -info "$SAVER/Contents/MacOS/Drift"

PLIST="$SAVER/Contents/Info.plist"
cp Saver/Info.plist "$PLIST"
if [[ -n "${VERSION:-}" ]]; then
  version="${VERSION#v}"
  echo "==> Setting CFBundleShortVersionString to $version"
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$PLIST"
fi
plutil -lint "$PLIST"

echo "==> Ad-hoc signing"
codesign --force --deep --sign - "$SAVER"
codesign --verify --verbose "$SAVER"

echo "==> Zipping"
ditto -c -k --keepParent "$SAVER" "$ZIP"

echo
echo "Built: $REPO_ROOT/$SAVER"
echo "Zip:   $REPO_ROOT/$ZIP"
