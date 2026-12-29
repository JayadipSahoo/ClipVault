#!/usr/bin/env bash
# Builds a release ClipVault.app and packages it as a drag-to-install DMG.
set -euo pipefail

PACKAGE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PACKAGE_DIR"

scripts/bundle_app.sh

BUILD="$PACKAGE_DIR/build"
VOLUME="ClipVault"
DMG="$BUILD/ClipVault.dmg"
WORK="$(mktemp -d)"
MOUNT="/Volumes/$VOLUME"

cleanup() {
  if [[ -d "$MOUNT" ]]; then hdiutil detach "$MOUNT" -force >/dev/null 2>&1 || true; fi
  rm -rf "$WORK"
}
trap cleanup EXIT

if [[ -d "$MOUNT" ]]; then
  echo "Eject the mounted $VOLUME disk image first." >&2
  exit 1
fi

mkdir -p "$WORK/stage/.background"
ditto "$BUILD/ClipVault.app" "$WORK/stage/ClipVault.app"
ln -s /Applications "$WORK/stage/Applications"
swift scripts/make_dmg_background.swift "$WORK/stage/.background/background.png"

hdiutil create -quiet -srcfolder "$WORK/stage" -volname "$VOLUME" -fs HFS+ -format UDRW -ov "$WORK/rw.dmg"
hdiutil attach -quiet -readwrite -noverify -noautoopen "$WORK/rw.dmg"

osascript <<EOF
tell application "Finder"
  tell disk "$VOLUME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 120, 800, 548}
    set opts to icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:background.png"
    set position of item "ClipVault.app" of container window to {160, 200}
    set position of item "Applications" of container window to {440, 200}
    update without registering applications
    delay 1
    close
  end tell
end tell
EOF

rm -rf "$MOUNT/.fseventsd"
sync
hdiutil detach -quiet "$MOUNT"

rm -f "$DMG" "$DMG.sha256"
hdiutil convert -quiet "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$DMG"

KEYCHAIN="$HOME/Library/Keychains/clipvault-signing.keychain-db"
if [[ -f "$KEYCHAIN" ]]; then
  security unlock-keychain -p "clipvault-local-signing" "$KEYCHAIN"
  codesign --force --keychain "$KEYCHAIN" --sign "ClipVault Local Signing" --timestamp=none "$DMG"
fi

(cd "$BUILD" && shasum -a 256 ClipVault.dmg > ClipVault.dmg.sha256)
echo "==> Packaged build/ClipVault.dmg"
