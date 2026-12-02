#!/usr/bin/env bash
# Remove Drift.saver from the current user's screensavers.
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: run uninstall.sh on a Mac." >&2
  exit 1
fi

DEST="$HOME/Library/Screen Savers/Drift.saver"

# System Settings keeps the old bundle loaded; quit it first. Only ask apps
# that are running: AppleScript pops up a "Where is ...?" chooser for an app
# that doesn't exist on this macOS version (Settings vs. Preferences).
for app in "System Settings" "System Preferences"; do
  if pgrep -xq "$app"; then
    osascript -e "quit app \"$app\"" >/dev/null 2>&1 || true
  fi
done

if [[ -e "$DEST" ]]; then
  rm -rf "$DEST"
  echo "Removed $DEST"
else
  echo "Drift is not installed at $DEST (nothing to do)."
fi

# Make sure no host process keeps running the removed bundle.
killall legacyScreenSaver 2>/dev/null || true
killall WallpaperAgent 2>/dev/null || true

echo "Pick another screensaver in System Settings -> Screen Saver"
echo "(on macOS 26 Tahoe: System Settings -> Wallpaper -> Screen Saver...)."
