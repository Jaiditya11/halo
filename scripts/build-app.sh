#!/bin/zsh
# Builds Halo.app into ./build (release, ad-hoc signed).
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product Halo
BIN_DIR="$(swift build -c release --show-bin-path)"
BIN="$BIN_DIR/Halo"

APP="build/Halo.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Halo"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"

# Update feed: HALO_SITE_URL=https://yourdomain.com → https://yourdomain.com/appcast.xml.
# Without it, the placeholder stays and Halo simply doesn't check for updates.
if [[ -n "${HALO_SITE_URL:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :SUFeedURL ${HALO_SITE_URL%/}/appcast.xml" "$APP/Contents/Info.plist"
else
  echo "note: HALO_SITE_URL not set, so this build won't check for updates" >&2
fi

# Sparkle.framework (self-updates) lives in Contents/Frameworks; the binary's rpath points there.
mkdir -p "$APP/Contents/Frameworks"
ditto "$BIN_DIR/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"

codesign --force --deep --sign - "$APP" >/dev/null
echo "Built $APP"
