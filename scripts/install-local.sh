#!/usr/bin/env bash
# Builds VieTyper (Release) and installs it on this Mac: the app into
# /Applications and the input method it carries into ~/Library/Input Methods.
#   ./scripts/install-local.sh
# The build is signed with the identity in Local.xcconfig. Registering and
# enabling the input method is the app's job; this script only copies.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="VieTyper"
IM_NAME="VieTyperIM"
IM_DIR="$HOME/Library/Input Methods"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

[ -f Local.xcconfig ] || { echo "Error: Local.xcconfig is missing. Copy Local.xcconfig.example first." >&2; exit 1; }

BUILD_DIR=$(mktemp -d)
APP_PATH="$BUILD_DIR/Build/Products/Release/$APP_NAME.app"
cleanup() {
  # The build registered its products with Launch Services, some of them
  # inside others. Each is taken out again by the path Launch Services has
  # for it (under /private/var, found by the folder's own name), so that the
  # installed copies are the only ones the system knows.
  rm -rf "$BUILD_DIR"
  "$LSREGISTER" -dump | sed -nE 's/^path: +(.*) \(0x[0-9a-f]+\)$/\1/p' | grep -F "/$(basename "$BUILD_DIR")/" | sort -u |
    while IFS= read -r stale; do "$LSREGISTER" -u "$stale" >/dev/null 2>&1 || true; done || true
}
trap cleanup EXIT

echo "==> Building (Release)"
xcodebuild build \
  -project "$APP_NAME.xcodeproj" -scheme "${APP_NAME}App" -configuration Release \
  -derivedDataPath "$BUILD_DIR" -quiet
[ -d "$APP_PATH/Contents/Library/Input Methods/$IM_NAME.app" ] || {
  echo "Error: the build has no input method inside $APP_NAME.app." >&2
  exit 1
}

if pgrep -x "$APP_NAME" >/dev/null; then
  echo "==> Quitting the running $APP_NAME"
  osascript -e "tell application \"$APP_NAME\" to quit" || true
  for _ in $(seq 1 20); do pgrep -x "$APP_NAME" >/dev/null || break; sleep 0.5; done
fi

echo "==> Installing $APP_NAME to /Applications"
rm -rf "/Applications/$APP_NAME.app"
ditto "$APP_PATH" "/Applications/$APP_NAME.app"

echo "==> Installing the input method to $IM_DIR"
mkdir -p "$IM_DIR"
rm -rf "$IM_DIR/$IM_NAME.app"
ditto "/Applications/$APP_NAME.app/Contents/Library/Input Methods/$IM_NAME.app" "$IM_DIR/$IM_NAME.app"
# The system starts the input method again by itself, from the copy now on
# disk, the next time a key needs it.
pkill -x "$IM_NAME" || true

open "/Applications/$APP_NAME.app"
echo "Done."
