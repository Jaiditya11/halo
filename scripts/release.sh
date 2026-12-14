#!/bin/zsh
# Publishes a new Halo version to the website so installed copies update themselves (Sparkle).
#
#   1. Bump CFBundleShortVersionString (e.g. 0.2.0) AND CFBundleVersion (e.g. 2) in Resources/Info.plist.
#      Sparkle compares CFBundleVersion, so it must go up every release.
#   2. HALO_SITE_URL=https://yourdomain.com ./scripts/release.sh ["What's new in this version"]
#   3. Deploy the website folder.
#
# Signs the update with the private key stored in your Keychain (account app.halo.Halo).
set -euo pipefail
cd "$(dirname "$0")/.."

: "${HALO_SITE_URL:?Set HALO_SITE_URL, e.g. HALO_SITE_URL=https://haloformac.com}"
SITE="${HALO_SITE_URL%/}"
export HALO_SITE_URL="$SITE"
NOTES="${1:-}"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" Resources/Info.plist)
SPARKLE_BIN=".build/artifacts/sparkle/Sparkle/bin"
RELEASES="website/releases"
ZIP="$RELEASES/Halo-$VERSION.zip"

if [[ -f "$ZIP" ]]; then
  echo "error: $ZIP already exists. Bump the version in Resources/Info.plist first." >&2
  exit 1
fi
if [[ -f website/appcast.xml ]] && grep -q "<sparkle:version>$BUILD</sparkle:version>" website/appcast.xml; then
  echo "error: build number $BUILD is already published. Bump CFBundleVersion in Resources/Info.plist." >&2
  exit 1
fi

# Build the DMG (for new downloads) — this also builds build/Halo.app with the feed URL baked in.
./scripts/make-dmg.sh
mkdir -p "$RELEASES"
cp "build/Halo-$VERSION.dmg" website/Halo.dmg

# The update archive Sparkle downloads.
ditto -c -k --sequesterRsrc --keepParent build/Halo.app "$ZIP"
if [[ -n "$NOTES" ]]; then
  print -r -- "<p>${NOTES}</p>" > "$RELEASES/Halo-$VERSION.html"
fi

# Signs every archive in website/releases and (re)writes the feed.
"$SPARKLE_BIN/generate_appcast" --account app.halo.Halo \
  --download-url-prefix "$SITE/releases/" \
  --embed-release-notes \
  -o website/appcast.xml "$RELEASES"

echo
echo "Published Halo $VERSION (build $BUILD):"
echo "  website/Halo.dmg        new downloads"
echo "  $ZIP   update for installed copies"
echo "  website/appcast.xml     update feed"
echo "Now deploy the website folder. Installed copies will offer the update within a day,"
echo "or right away via the menu bar ring → Check for Updates…"
