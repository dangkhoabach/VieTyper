#!/usr/bin/env bash
# Builds, signs, notarizes, DMGs and Sparkle-signs a VieTyper release entirely
# on this Mac (docs/release.md).
#
# An input method handles every key typed, so VieTyper is released only signed
# with a Developer ID Application certificate and notarized by Apple: nobody
# should have to override Gatekeeper to install one. This script stops before
# building anything when the certificate or the notary credentials are
# missing.
set -euo pipefail
cd "$(dirname "$0")/.."

SCHEME="VieTyperApp"
PROJECT="VieTyper.xcodeproj"
APP_NAME="VieTyper"
IM_NAME="VieTyperIM"
APP_INFO_PLIST="VieTyperApp/Info.plist"
IM_INFO_PLIST="VieTyperIM/Info.plist"
APP_ENTITLEMENTS="VieTyperApp/VieTyperApp.entitlements"
IM_ENTITLEMENTS="VieTyperIM/VieTyperIM.entitlements"
# What the input method may do, and nothing else: run in the sandbox, register
# the name applications reach it by, and read the settings the app wrote. No
# network. Checked against this list, not against the file above, so that an
# entitlement added there cannot reach a release unnoticed.
IM_EXPECTED_ENTITLEMENTS='<key>com.apple.security.app-sandbox</key><key>com.apple.security.temporary-exception.files.home-relative-path.read-only</key><key>com.apple.security.temporary-exception.mach-register.global-name</key>'
# The Keychain profile `xcrun notarytool store-credentials` saved the notary
# credentials under.
NOTARY_PROFILE="vietyper-notary"
# The Keychain account generate_keys created this app's EdDSA key under.
# Required: without --account, sign_update signs with the default account's
# key, a signature no installed copy accepts.
SPARKLE_ACCOUNT="vietyper"
SPARKLE_VERSION="2.10.0"
# SHA-256 of Sparkle-2.10.0.tar.xz as GitHub lists it for the release asset.
# The tools run with access to the signing key, so they are verified first.
SPARKLE_SHA256="c2bf58aa8387266ac179357b1415d6f2635f044da8be41042af32425dae6da0c"
SPARKLE_TOOLS_DIR=".sparkle-tools"

[ -f Local.xcconfig ] || { echo "Error: Local.xcconfig is missing. Copy Local.xcconfig.example first." >&2; exit 1; }

# DEVELOPER_ID picks one when the Keychain holds several.
IDENTITY="${DEVELOPER_ID:-$(security find-identity -v -p codesigning | sed -nE 's/.*"(Developer ID Application: [^"]+)".*/\1/p' | head -1)}"
[[ "$IDENTITY" == "Developer ID Application:"* ]] || {
  cat >&2 <<'MESSAGE'
Error: no Developer ID Application certificate in the Keychain.

A VieTyper release must be signed with a Developer ID and notarized, and that
needs a membership of the Apple Developer Program. Until there is one, no
release can be made. To try the app on this Mac, run scripts/install-local.sh,
which signs with the identity in Local.xcconfig.
MESSAGE
  exit 1
}
TEAM=$(sed -nE 's/.*\(([A-Z0-9]{10})\)$/\1/p' <<< "$IDENTITY")
[ -n "$TEAM" ] || { echo "Error: no Team ID at the end of \"$IDENTITY\"." >&2; exit 1; }
xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 || {
  echo "Error: no notary credentials under the Keychain profile \"$NOTARY_PROFILE\" (docs/release.md, one-time setup), or Apple's notary service can't be reached." >&2
  exit 1
}
command -v create-dmg >/dev/null || { echo "Error: create-dmg not found. Run: brew install create-dmg" >&2; exit 1; }
# Without these an installed copy could never update itself.
for key in SUFeedURL SUPublicEDKey; do
  /usr/libexec/PlistBuddy -c "Print :$key" "$APP_INFO_PLIST" >/dev/null 2>&1 || {
    echo "Error: $APP_INFO_PLIST has no $key." >&2
    exit 1
  }
done

echo "==> Testing VieTyperCore"
(cd VieTyperCore && swift test)

echo "==> Testing VieTyperApp"
xcodebuild test -project "$PROJECT" -scheme "$SCHEME" -destination "platform=macOS" -quiet

# The app's Info.plist is the source of truth for the version. The input
# method gets the same one, and both fields get the same MAJOR.MINOR.PATCH,
# which is what admin.dangkhoabach.vn writes into the appcast.
CURRENT_VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_INFO_PLIST")
SUGGESTED_VERSION=$(awk -F. '{print $1"."$2"."$3+1}' <<< "$CURRENT_VERSION")
read -rp "Current version is $CURRENT_VERSION. New version (e.g. $SUGGESTED_VERSION) [Enter to keep]: " INPUT
VERSION="${INPUT:-$CURRENT_VERSION}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Error: version must be MAJOR.MINOR.PATCH (digits only), got \"$VERSION\"." >&2; exit 1; }

# Sparkle decides "is there an update" by comparing versions, so a lower
# number than the published one leaves every install quietly stuck.
if [ "$VERSION" != "$CURRENT_VERSION" ] &&
   [ "$(printf '%s\n%s\n' "$CURRENT_VERSION" "$VERSION" | sort -V | tail -1)" != "$VERSION" ]; then
  echo "Error: $VERSION is lower than the current $CURRENT_VERSION." >&2
  exit 1
fi

# Both Info.plist files are edited in place before the build, so any failure
# from here on would otherwise leave them bumped to a version that never
# shipped.
APP_INFO_PLIST_BACKUP=$(mktemp)
IM_INFO_PLIST_BACKUP=$(mktemp)
cp "$APP_INFO_PLIST" "$APP_INFO_PLIST_BACKUP"
cp "$IM_INFO_PLIST" "$IM_INFO_PLIST_BACKUP"

# One handler, installed once: `$?` inside a trap is whatever ran last, so
# chaining two traps would have the second read the first's exit code.
on_exit() {
  local status=$?
  if [ -n "${BUILD_DIR:-}" ]; then
    rm -rf "$BUILD_DIR"
  fi
  if [ "$status" -ne 0 ]; then
    echo "==> Failed (exit $status) — restoring the Info.plist files" >&2
    cp "$APP_INFO_PLIST_BACKUP" "$APP_INFO_PLIST"
    cp "$IM_INFO_PLIST_BACKUP" "$IM_INFO_PLIST"
  fi
  rm -f "$APP_INFO_PLIST_BACKUP" "$IM_INFO_PLIST_BACKUP"
}
trap on_exit EXIT

for plist in "$APP_INFO_PLIST" "$IM_INFO_PLIST"; do
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" -c "Set :CFBundleVersion $VERSION" "$plist"
done
# The release date is shown in the About window, when the app has the field.
if /usr/libexec/PlistBuddy -c 'Print :AppReleaseDate' "$APP_INFO_PLIST" >/dev/null 2>&1; then
  /usr/libexec/PlistBuddy -c "Set :AppReleaseDate $(date +%F)" "$APP_INFO_PLIST"
fi
echo "==> Releasing version $VERSION"

OUT_DIR="release-output/$VERSION"
mkdir -p "$OUT_DIR"
BUILD_DIR=$(mktemp -d)

echo "==> Building (Release, universal arm64+x86_64)"
# Without the generic destination xcodebuild builds for this Mac's own
# architecture only and Intel Macs would be left out.
xcodebuild build \
  -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
  -derivedDataPath "$BUILD_DIR" \
  -destination "generic/platform=macOS" -quiet

APP_PATH="$BUILD_DIR/Build/Products/Release/$APP_NAME.app"
IM_SUBPATH="Contents/Library/Input Methods/$IM_NAME.app"
SPARKLE_SUBPATH="Contents/Frameworks/Sparkle.framework"
[ -d "$APP_PATH" ] || { echo "Error: no app at $APP_PATH — the build produced nothing." >&2; exit 1; }
[ -d "$APP_PATH/$IM_SUBPATH" ] || { echo "Error: the app carries no input method at $IM_SUBPATH." >&2; exit 1; }

echo "==> Signing with \"$IDENTITY\""
# The build is signed with the identity in Local.xcconfig, and Sparkle's
# helpers with whatever they were built with. Notarization wants every
# executable signed with the Developer ID, with the Hardened Runtime and a
# timestamp from Apple, so everything is signed again here, from the inside
# out: a bundle's signature covers what is in it.
sign() {
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$@"
}
SPARKLE_PATH="$APP_PATH/$SPARKLE_SUBPATH"
sign "$SPARKLE_PATH/Versions/B/XPCServices/Installer.xpc"
# The downloader keeps the entitlements Sparkle gave it.
sign --preserve-metadata=entitlements "$SPARKLE_PATH/Versions/B/XPCServices/Downloader.xpc"
sign "$SPARKLE_PATH/Versions/B/Autoupdate"
sign "$SPARKLE_PATH/Versions/B/Updater.app"
sign "$SPARKLE_PATH"
sign --entitlements "$IM_ENTITLEMENTS" "$APP_PATH/$IM_SUBPATH"
sign --entitlements "$APP_ENTITLEMENTS" "$APP_PATH"

echo "==> Verifying the signed app"
codesign --verify --deep --strict "$APP_PATH" || {
  echo "Error: $APP_PATH failed signature verification." >&2
  exit 1
}
# Each piece notarization looks at: signed by the release team, Hardened
# Runtime on, timestamp from Apple.
for signed in \
  "$APP_PATH" \
  "$APP_PATH/$IM_SUBPATH" \
  "$SPARKLE_PATH" \
  "$SPARKLE_PATH/Versions/B/Autoupdate" \
  "$SPARKLE_PATH/Versions/B/Updater.app" \
  "$SPARKLE_PATH/Versions/B/XPCServices/Installer.xpc" \
  "$SPARKLE_PATH/Versions/B/XPCServices/Downloader.xpc"; do
  # Into a variable first: `grep -q` closing the pipe early makes codesign
  # exit non-zero under pipefail, which read as a failed check.
  SIGNATURE=$(codesign -dvv "$signed" 2>&1)
  grep -q "^Authority=Developer ID Application: " <<< "$SIGNATURE" || { echo "Error: $signed is not signed with a Developer ID." >&2; exit 1; }
  grep -q "^TeamIdentifier=$TEAM\$" <<< "$SIGNATURE" || { echo "Error: $signed is not signed by team $TEAM." >&2; exit 1; }
  grep -q 'flags=.*runtime' <<< "$SIGNATURE" || { echo "Error: Hardened Runtime is not set on $signed." >&2; exit 1; }
  grep -q '^Timestamp=' <<< "$SIGNATURE" || { echo "Error: $signed has no timestamp from Apple." >&2; exit 1; }
done
for binary in "$APP_PATH/Contents/MacOS/$APP_NAME" "$APP_PATH/$IM_SUBPATH/Contents/MacOS/$IM_NAME"; do
  ARCHS_BUILT=$(lipo -archs "$binary")
  for arch in arm64 x86_64; do
    grep -qw "$arch" <<< "$ARCHS_BUILT" || {
      echo "Error: $binary is missing $arch (built: $ARCHS_BUILT). Intel or Apple Silicon Macs would be left out." >&2
      exit 1
    }
  done
done
# Into variables first, for the same reason as above.
IM_SIGNED_ENTITLEMENTS=$(codesign -d --entitlements :- "$APP_PATH/$IM_SUBPATH" 2>/dev/null)
IM_SIGNED_KEYS=$(grep -oE '<key>[^<]+</key>' <<< "$IM_SIGNED_ENTITLEMENTS" | sort | tr -d '\n')
[ "$IM_SIGNED_KEYS" = "$IM_EXPECTED_ENTITLEMENTS" ] || {
  echo "Error: unexpected entitlements on the input method: $IM_SIGNED_KEYS" >&2
  exit 1
}
# The value, not only the key: a sandbox entitlement set to false is no sandbox.
grep -q '<key>com.apple.security.app-sandbox</key><true/>' <<< "$(tr -d ' \n\t' <<< "$IM_SIGNED_ENTITLEMENTS")" || {
  echo "Error: the input method is not sandboxed." >&2
  exit 1
}
# Xcode injects get-task-allow into Debug builds; a release must not carry it.
APP_SIGNED_ENTITLEMENTS=$(codesign -d --entitlements :- "$APP_PATH" 2>/dev/null)
if grep -q 'get-task-allow' <<< "$APP_SIGNED_ENTITLEMENTS$IM_SIGNED_ENTITLEMENTS"; then
  echo "Error: the build carries get-task-allow." >&2
  exit 1
fi
echo "    team $TEAM OK, hardened runtime OK, timestamps OK, input method entitlements OK, architectures: $ARCHS_BUILT"

# One installer per chip instead of the universal build: each holds only its own code, about
# half the download, and goes up as its own platform at admin.dangkhoabach.vn, "macOS (Apple
# Silicon)" and "macOS (Intel)". The appcast offers each Mac its own. ditto --arch thins every
# Mach-O in the bundle; each slice carries its own signature, so nothing is re-signed, which
# the checks below confirm.
thin_app() {
  local arch=$1
  THIN_PATH="$BUILD_DIR/thin-$arch/$APP_NAME.app"
  mkdir -p "$(dirname "$THIN_PATH")"
  ditto --arch "$arch" "$APP_PATH" "$THIN_PATH"
  # ditto leaves out a file that has no slice for the arch rather than copying it as it is.
  diff <(cd "$APP_PATH" && find . | sort) <(cd "$THIN_PATH" && find . | sort) >/dev/null || {
    echo "Error: the $arch build is missing files the universal one has." >&2
    exit 1
  }
  local binary
  for binary in "$THIN_PATH/Contents/MacOS/$APP_NAME" "$THIN_PATH/$IM_SUBPATH/Contents/MacOS/$IM_NAME"; do
    [ "$(lipo -archs "$binary")" = "$arch" ] || {
      echo "Error: $binary is not $arch only." >&2
      exit 1
    }
  done
  codesign --verify --deep --strict "$THIN_PATH" || {
    echo "Error: the $arch build failed signature verification." >&2
    exit 1
  }
}

# Sends a DMG to Apple's notary service and waits for the answer. The ticket
# covers the DMG and the app and input method inside it.
notarize() {
  local dmg=$1 answer id
  # `|| true`: a refusal is reported below, with the service's log.
  answer=$(xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait 2>&1 | tee /dev/stderr) || true
  grep -q 'status: Accepted' <<< "$answer" && return 0
  id=$(sed -nE 's/^ *id: ([0-9a-f-]+)$/\1/p' <<< "$answer" | head -1)
  echo "Error: Apple did not accept $dmg." >&2
  # The log names each file the service refused and why.
  [ -z "$id" ] || xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" >&2 || true
  exit 1
}

# The Sparkle tools, fetched once for both installers.
# Cached per version, verified before anything is extracted.
SPARKLE_TOOLS_DIR="$SPARKLE_TOOLS_DIR/$SPARKLE_VERSION"
if [ ! -x "$SPARKLE_TOOLS_DIR/bin/sign_update" ]; then
  mkdir -p "$SPARKLE_TOOLS_DIR"
  curl -fsSL -o "$SPARKLE_TOOLS_DIR/sparkle.tar.xz" \
    "https://github.com/sparkle-project/Sparkle/releases/download/${SPARKLE_VERSION}/Sparkle-${SPARKLE_VERSION}.tar.xz"
  echo "$SPARKLE_SHA256  $SPARKLE_TOOLS_DIR/sparkle.tar.xz" | shasum -a 256 -c - || {
    echo "Error: Sparkle ${SPARKLE_VERSION} failed checksum verification. Refusing to run its tools." >&2
    rm -f "$SPARKLE_TOOLS_DIR/sparkle.tar.xz"
    exit 1
  }
  tar -xf "$SPARKLE_TOOLS_DIR/sparkle.tar.xz" -C "$SPARKLE_TOOLS_DIR"
fi

for ARCH in arm64 x86_64; do
  case "$ARCH" in arm64) CHIP="AppleSilicon" ;; x86_64) CHIP="Intel" ;; esac
  thin_app "$ARCH"

  echo "==> Creating DMG ($CHIP)"
  DMG_PATH="$OUT_DIR/$APP_NAME-$VERSION-$CHIP.dmg"
  rm -f "$DMG_PATH" "$DMG_PATH.sig"
  create-dmg \
    --volname "$APP_NAME" \
    --window-pos 200 120 \
    --window-size 660 400 \
    --icon-size 100 \
    --icon "$APP_NAME.app" 160 185 \
    --hide-extension "$APP_NAME.app" \
    --app-drop-link 460 185 \
    "$DMG_PATH" \
    "$THIN_PATH"

  echo "==> Notarizing ($CHIP)"
  codesign --force --timestamp --sign "$IDENTITY" "$DMG_PATH"
  notarize "$DMG_PATH"
  # The ticket is attached to the DMG, so Gatekeeper accepts it offline too.
  xcrun stapler staple "$DMG_PATH"
  spctl --assess --type open --context context:primary-signature "$DMG_PATH" || {
    echo "Error: Gatekeeper does not accept $DMG_PATH." >&2
    exit 1
  }
  spctl --assess --type execute "$THIN_PATH" || {
    echo "Error: Gatekeeper does not accept the $CHIP app." >&2
    exit 1
  }

  echo "==> Signing update with Sparkle ($CHIP)"
  # After stapling, which changes the file. -p prints only the raw EdDSA
  # signature — exactly what the admin panel's "Sparkle signature" field
  # expects.
  "$SPARKLE_TOOLS_DIR/bin/sign_update" -p --account "$SPARKLE_ACCOUNT" "$DMG_PATH" | tee "$DMG_PATH.sig"
  [ -s "$DMG_PATH.sig" ] || { echo "Error: sign_update produced an empty signature." >&2; exit 1; }
done

# The upload is two separate form fields; printing the installer's checksum
# gives something to compare against after uploading.
echo ""
echo "==> Done. Upload these at https://admin.dangkhoabach.vn (app: vietyper), each pair under its platform:"
for CHIP in AppleSilicon Intel; do
  DMG_PATH="$OUT_DIR/$APP_NAME-$VERSION-$CHIP.dmg"
  echo "    macOS (${CHIP/AppleSilicon/Apple Silicon}):"
  echo "      Installer:          $DMG_PATH"
  echo "      Sparkle signature:  $DMG_PATH.sig"
  echo "      Installer SHA-256:  $(shasum -a 256 "$DMG_PATH" | cut -d" " -f1)"
done
