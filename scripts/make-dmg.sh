#!/bin/bash
# Isle — builds the installer DMG: Isle.app, an Applications shortcut, and a
# background telling people to drag one onto the other. No brew dependency.
#
#   ./scripts/make-dmg.sh <Isle.app> <output.dmg>
#
# The window layout is set through Finder, so it needs a logged-in session; macOS
# asks once to let the calling terminal control Finder.

set -euo pipefail

APP_PATH="${1:?usage: $0 <Isle.app> <output.dmg>}"
DMG_PATH="${2:?usage: $0 <Isle.app> <output.dmg>}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
VOLUME="Isle"
MOUNT="/Volumes/${VOLUME}"

if [ -e "${MOUNT}" ]; then
    echo "❌ ERROR: ${MOUNT} is already mounted. Eject it and retry." >&2
    exit 1
fi

WORK="$(mktemp -d)"
cleanup() {
    [ -n "${DEVICE:-}" ] && hdiutil detach "${DEVICE}" -force >/dev/null 2>&1
    rm -rf "${WORK}"
}
DEVICE=""
trap cleanup EXIT

mkdir -p "${WORK}/root/.background"
ditto "${APP_PATH}" "${WORK}/root/Isle.app"
ln -s /Applications "${WORK}/root/Applications"
cp "${SCRIPT_DIR}/dmg/background.tiff" "${WORK}/root/.background/background.tiff"

hdiutil create -quiet -volname "${VOLUME}" -srcfolder "${WORK}/root" -fs HFS+ -format UDRW "${WORK}/rw.dmg"
DEVICE="$(hdiutil attach -readwrite -noverify -noautoopen "${WORK}/rw.dmg" 2>/dev/null | awk '/^\/dev\// {print $1; exit}')"

# Positions are icon centres and must match scripts/dmg/make-background.swift.
# The window is 28 pt taller than the background to make room for the title bar.
osascript <<APPLESCRIPT
tell application "Finder"
    tell disk "${VOLUME}"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 120, 840, 548}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 112
        set text size of viewOptions to 13
        set background picture of viewOptions to file ".background:background.tiff"
        set position of item "Isle.app" of container window to {170, 200}
        set position of item "Applications" of container window to {470, 200}
        close
        open
        update without registering applications
        delay 2
        close
    end tell
end tell
APPLESCRIPT

# Finder writes the layout asynchronously.
for _ in $(seq 1 20); do
    [ -s "${MOUNT}/.DS_Store" ] && break
    sleep 0.5
done
[ -s "${MOUNT}/.DS_Store" ] || { echo "❌ ERROR: Finder did not save the window layout." >&2; exit 1; }
rm -rf "${MOUNT}/.fseventsd"
sync

for _ in $(seq 1 10); do
    hdiutil detach "${DEVICE}" >/dev/null 2>&1 && { DEVICE=""; break; }
    sleep 1
done
[ -z "${DEVICE}" ] || { echo "❌ ERROR: could not eject the working image." >&2; exit 1; }

rm -f "${DMG_PATH}"
hdiutil convert -quiet "${WORK}/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "${DMG_PATH}"
echo "Isle: created ${DMG_PATH}"
