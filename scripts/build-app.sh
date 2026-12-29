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

# Workflows: agent templates and the browser guard with its one dependency (not its tests).
GUARD="Resources/Workflows/guard"
[[ -d "$GUARD/node_modules" ]] || (cd "$GUARD" && npm ci --omit=dev)
rsync -a --exclude '/Workflows/guard/test' --exclude '.DS_Store' Resources/Workflows "$APP/Contents/Resources/"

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

# Sign with a stable identity when there is one, so macOS keeps Screen Recording and
# Accessibility permissions across rebuilds (ad-hoc signatures change every build).
# HALO_DEV_IDENTITY overrides; otherwise the personal Apple Development certificate (by SHA-1,
# never a company team's) if it's in the keychain; else ad-hoc.
PERSONAL_CERT="D531CD53458687861838293D1576FE2BB26BE2A9"
if [[ -z "${HALO_DEV_IDENTITY:-}" ]] && security find-identity -v -p codesigning 2>/dev/null | grep -q "$PERSONAL_CERT"; then
  HALO_DEV_IDENTITY="$PERSONAL_CERT"
fi
IDENTITY="${HALO_DEV_IDENTITY:-}"
if [[ -n "$IDENTITY" ]]; then
  codesign --force --deep --sign "$IDENTITY" "$APP" >/dev/null
  echo "Signed with: $IDENTITY"
else
  codesign --force --deep --sign - "$APP" >/dev/null
  echo "note: no signing identity found, ad-hoc signed (permissions reset on each rebuild)" >&2
fi
echo "Built $APP"
