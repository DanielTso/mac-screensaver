#!/usr/bin/env bash
# Install Drift.saver for the current user.
#
# Usage: bash install.sh [path/to/Drift.saver]
# Without an argument it looks for, in order: ./Drift.saver, Drift.saver next to
# this script, build/Drift.saver, and finally a Drift.saver.zip in the same
# places (which it unpacks).
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: Drift is a macOS screensaver; run install.sh on a Mac." >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST_DIR="$HOME/Library/Screen Savers"
DEST="$DEST_DIR/Drift.saver"
TMP_DIR=""

cleanup() {
  if [[ -n "$TMP_DIR" ]]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT

# Sets SRC to the first Drift.saver found (unpacking a Drift.saver.zip into a
# temp dir if that is all there is). Runs in the current shell so TMP_DIR is
# visible to the cleanup trap.
find_saver() {
  local dir
  for dir in "." "$SCRIPT_DIR" "build" "$SCRIPT_DIR/../build"; do
    if [[ -d "$dir/Drift.saver" ]]; then
      SRC="$dir/Drift.saver"
      return 0
    fi
  done
  for dir in "." "$SCRIPT_DIR" "build" "$SCRIPT_DIR/../build"; do
    if [[ -f "$dir/Drift.saver.zip" ]]; then
      unpack_zip "$dir/Drift.saver.zip"
      return 0
    fi
  done
  return 1
}

unpack_zip() {
  TMP_DIR="$(mktemp -d)"
  ditto -x -k "$1" "$TMP_DIR"
  SRC="$TMP_DIR/Drift.saver"
}

SRC=""
if [[ $# -gt 0 ]]; then
  SRC="$1"
  if [[ -f "$SRC" && "$SRC" == *.zip ]]; then
    unpack_zip "$SRC"
  fi
else
  find_saver || true
fi

if [[ -z "$SRC" || ! -d "$SRC" ]]; then
  echo "error: could not find Drift.saver." >&2
  echo "       Run this from the folder that contains Drift.saver (or Drift.saver.zip)," >&2
  echo "       or pass the path: bash install.sh /path/to/Drift.saver" >&2
  exit 1
fi

if [[ ! -f "$SRC/Contents/Info.plist" ]]; then
  echo "error: $SRC does not look like a screensaver bundle (no Contents/Info.plist)." >&2
  exit 1
fi

echo "==> Installing $SRC"

# System Settings keeps the old bundle loaded; quit it first. Only ask apps
# that are running: AppleScript pops up a "Where is ...?" chooser for an app
# that doesn't exist on this macOS version (Settings vs. Preferences).
for app in "System Settings" "System Preferences"; do
  if pgrep -xq "$app"; then
    osascript -e "quit app \"$app\"" >/dev/null 2>&1 || true
  fi
done

mkdir -p "$DEST_DIR"
rm -rf "$DEST"
ditto "$SRC" "$DEST"

# Downloaded files carry a quarantine flag that makes macOS refuse to load the
# (ad-hoc signed, not notarized) bundle.
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

# Drop any cached copy of an older version that the host processes still hold.
killall legacyScreenSaver 2>/dev/null || true
killall WallpaperAgent 2>/dev/null || true

echo "==> Installed to $DEST"

open "x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension" >/dev/null 2>&1 || true

cat <<'MSG'

Next steps:
  1. Open System Settings -> Screen Saver
     (on macOS 26 Tahoe: System Settings -> Wallpaper -> Screen Saver...).
  2. Choose "Drift".

If macOS says Drift can't be opened, go to System Settings -> Privacy & Security
and click "Open Anyway". If an old version still shows, log out and back in.
MSG
