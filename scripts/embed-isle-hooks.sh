#!/bin/zsh
# Isle — Build phase script. Copies the IsleHooks + IsleSetup binaries built
# by SwiftPM into the .app bundle's Helpers/ folder.
#
# Apple convention: helper executables live at
#   <App>.app/Contents/Helpers/<Binary>
# i.e. at the SAME level as Contents/MacOS, NOT inside it.
# So we use $CONTENTS_FOLDER_PATH (= ".../Isle.app/Contents") rather than
# $EXECUTABLE_FOLDER_PATH (= ".../Isle.app/Contents/MacOS").
#
# Add this script as "New Run Script Phase" in Xcode → DynamicIsland target →
# Build Phases, AFTER "Copy Bundle Resources" and BEFORE Xcode's CodeSign.
#
# Input files (Run Script phase → Input Files):
#   $(SRCROOT)/Packages/IsleCore/.build/release/IsleHooks
#   $(SRCROOT)/Packages/IsleCore/.build/release/IsleSetup
# Output files (Run Script phase → Output Files):
#   $(BUILT_PRODUCTS_DIR)/$(CONTENTS_FOLDER_PATH)/Helpers/IsleHooks
#   $(BUILT_PRODUCTS_DIR)/$(CONTENTS_FOLDER_PATH)/Helpers/IsleSetup
#
# We DO codesign the binaries here with --options runtime so they have
# the hardened runtime flag set when Apple's notary service validates
# the .app. Xcode's final CodeSign step signs the bundle itself but does
# NOT re-sign the helpers in Contents/Helpers/ — without this step,
# notarization fails with:
#   "The executable does not have the hardened runtime enabled."
#
# We sign with $EXPANDED_CODE_SIGN_IDENTITY (= "-" for Debug,
# "Developer ID Application: …" for Release/Archive) so the helper
# signatures match the .app's signing identity.

set -euo pipefail

PKG_DIR="${SRCROOT}/Packages/IsleCore"
HOOKS_BIN="${PKG_DIR}/.build/release/IsleHooks"
SETUP_BIN="${PKG_DIR}/.build/release/IsleSetup"

# Auto-build if missing (release configuration).
# `swift build -c release` (without --product) builds the whole package,
# which gives us both IsleHooks and IsleSetup in one pass. `--product` is
# single-valued in SwiftPM so passing it twice would only build the last.
if [[ ! -x "${HOOKS_BIN}" || ! -x "${SETUP_BIN}" ]]; then
    echo "Isle: building IsleHooks + IsleSetup via SwiftPM…"
    (cd "${PKG_DIR}" && swift build -c release)
fi

DEST_DIR="${BUILT_PRODUCTS_DIR}/${CONTENTS_FOLDER_PATH}/Helpers"
mkdir -p "${DEST_DIR}"

cp -f "${HOOKS_BIN}" "${DEST_DIR}/IsleHooks"
cp -f "${SETUP_BIN}" "${DEST_DIR}/IsleSetup"

chmod +x "${DEST_DIR}/IsleHooks" "${DEST_DIR}/IsleSetup"

# Hardened-runtime codesign per Apple notarization requirements. Falls
# back to ad-hoc ("-") if no identity is exported (e.g. plain
# `xcodebuild build` without an archive).
SIGN_IDENTITY="${EXPANDED_CODE_SIGN_IDENTITY:--}"
for bin in "${DEST_DIR}/IsleHooks" "${DEST_DIR}/IsleSetup"; do
    /usr/bin/codesign --force --sign "${SIGN_IDENTITY}" \
        --options runtime --timestamp \
        "${bin}"
done

echo "Isle: embedded IsleHooks + IsleSetup → ${DEST_DIR} (signed with ${SIGN_IDENTITY}, hardened runtime)"
