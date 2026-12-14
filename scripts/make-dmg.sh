#!/bin/zsh
# Builds build/Halo-<version>.dmg with a custom install window:
# espresso background, Halo on the left, Applications on the right.
#
# Optional, once you have an Apple Developer account:
#   HALO_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"  → signs app + DMG
#   HALO_NOTARY_PROFILE="halo-notary"  (xcrun notarytool store-credentials) → notarizes + staples
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
VOLNAME="Halo"
APP="build/Halo.app"
STAGE="build/dmg-stage"
RW_DMG="build/Halo-rw.dmg"
OUT_DMG="build/Halo-${VERSION}.dmg"

# 1. Artwork (regenerate if missing)
if [[ ! -f Resources/AppIcon.icns || ! -f Resources/dmg-background.tiff ]]; then
  swift scripts/generate-art.swift Resources
  iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns
  tiffutil -cathidpicheck Resources/dmg-background.png Resources/dmg-background@2x.png -out Resources/dmg-background.tiff
fi

# 2. App
./scripts/build-app.sh
if [[ -n "${HALO_SIGN_IDENTITY:-}" ]]; then
  codesign --force --deep --options runtime --timestamp --sign "$HALO_SIGN_IDENTITY" "$APP"
fi

# 3. Stage contents
rm -rf "$STAGE" "$RW_DMG" "$OUT_DMG"
mkdir -p "$STAGE/.background"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp Resources/dmg-background.tiff "$STAGE/.background/background.tiff"
cp Resources/AppIcon.icns "$STAGE/.VolumeIcon.icns"

# 4. Writable image, mount it, lay out the window with Finder
[[ -d "/Volumes/$VOLNAME" ]] && hdiutil detach "/Volumes/$VOLNAME" -force >/dev/null || true
hdiutil create -volname "$VOLNAME" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW_DMG" >/dev/null
DEVICE=$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG" | awk '/Apple_HFS/ {print $1}')
MOUNT="/Volumes/$VOLNAME"
xcrun SetFile -a C "$MOUNT" 2>/dev/null || true   # use .VolumeIcon.icns as the disk icon

osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$VOLNAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 860, 548}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:background.tiff"
    set position of item "Halo.app" of container window to {170, 205}
    set position of item "Applications" of container window to {490, 205}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT

sync
hdiutil detach "$DEVICE" >/dev/null

# 5. Compress
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUT_DMG" >/dev/null
rm -rf "$RW_DMG" "$STAGE"

# 6. Optional signing + notarization
if [[ -n "${HALO_SIGN_IDENTITY:-}" ]]; then
  codesign --force --sign "$HALO_SIGN_IDENTITY" --timestamp "$OUT_DMG"
fi
if [[ -n "${HALO_NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit "$OUT_DMG" --keychain-profile "$HALO_NOTARY_PROFILE" --wait
  xcrun stapler staple "$OUT_DMG"
fi

echo "Built $OUT_DMG ($(du -h "$OUT_DMG" | cut -f1))"
