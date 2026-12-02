#!/usr/bin/env bash
# Load a built Drift.saver, animate it and check that it renders non-black
# pixels. Runs on macOS (CI runs it after scripts/build.sh).
#
# Usage: scripts/smoke-test.sh [path/to/Drift.saver]   (default: build/Drift.saver)
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: smoke-test.sh must run on macOS." >&2
  exit 1
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

SAVER="${1:-build/Drift.saver}"
if [[ ! -d "$SAVER" ]]; then
  echo "error: $SAVER not found. Run scripts/build.sh first." >&2
  exit 1
fi

TEST_BIN_DIR="build/smoke-test-bin"
TEST_BIN="$TEST_BIN_DIR/smoke-test"
mkdir -p "$TEST_BIN_DIR"

echo "==> Compiling smoke test"
xcrun swiftc \
  -swift-version 5 \
  -parse-as-library \
  -module-name DriftSmokeTest \
  -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
  -o "$TEST_BIN" \
  scripts/smoke-test.swift \
  -framework ScreenSaver \
  -framework AppKit

echo "==> Running smoke test"
"$TEST_BIN" "$SAVER"
