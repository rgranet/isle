#!/bin/zsh
# Isle — Release pipeline.
#
# What this does (in order):
#   1. Builds IsleHooks + IsleSetup CLIs (Release).
#   2. Archives the DynamicIsland scheme.
#   3. Exports a Developer-ID-signed .app + .zip.
#   4. Submits the zip to Apple's notary service.
#   5. Staples the notarization ticket onto the .app.
#   6. Produces a DMG ready to drop on a CDN.
#   7. Generates a Sparkle appcast entry stub the user fills in.
#
# Pre-requisites (one-time setup):
#   - Apple Developer Program seat ("Developer ID Application" cert in Keychain).
#   - `xcrun notarytool store-credentials ISLE_NOTARY \
#         --apple-id you@example.com --team-id TEAMID12 --password "app-specific-pwd"`
#     (creates a keychain entry that `notarytool` can read non-interactively).
#   - A logged-in session: step 6 (scripts/make-dmg.sh) lays out the DMG window in Finder.
#   - `xcrun --find sign_update` (ships with Sparkle if installed via SPM/CocoaPods;
#     used in step 7 to sign the appcast entry's EdDSA signature).
#   - Set EDDSA_PRIVATE_KEY env var or have it in your Keychain as the Sparkle docs describe.
#
# Usage:
#   ./scripts/release.sh 1.0.0
#
# Output:
#   build/release/Isle-1.0.0.dmg
#   build/release/Isle-1.0.0.appcast.xml   (paste into your hosted appcast)

set -euo pipefail

VERSION="${1:?usage: $0 <version>  (e.g. 1.0.0)}"
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${PROJECT_ROOT}"

BUILD_DIR="${PROJECT_ROOT}/build/release/${VERSION}"
ARCHIVE_PATH="${BUILD_DIR}/Isle.xcarchive"
EXPORT_DIR="${BUILD_DIR}/export"
APP_PATH="${EXPORT_DIR}/Isle.app"
ZIP_PATH="${BUILD_DIR}/Isle-${VERSION}.zip"
DMG_PATH="${BUILD_DIR}/Isle-${VERSION}.dmg"
APPCAST_STUB="${BUILD_DIR}/Isle-${VERSION}.appcast.xml"

NOTARY_KEYCHAIN_PROFILE="${NOTARY_KEYCHAIN_PROFILE:-ISLE_NOTARY}"

CHANGELOG_FILE="${PROJECT_ROOT}/CHANGELOG.md"

# ── Release notes ──────────────────────────────────────────────────────────
# Pull the "## <VERSION>" section out of CHANGELOG.md and render it as the HTML
# Sparkle shows in its "Update Available" dialog BEFORE the user installs.
# Validated up front so a missing changelog fails the release in seconds rather
# than after the 10-minute notarization step.
RELEASE_NOTES_BODY="$(
    awk -v ver="${VERSION}" '
        $0 ~ "^## +" ver "([[:space:]]|$)" { capture = 1; next }
        capture && /^## / { exit }
        capture { print }
    ' "${CHANGELOG_FILE}" 2>/dev/null | sed '/^[[:space:]]*$/d'
)" || true

if [ -z "${RELEASE_NOTES_BODY}" ]; then
    echo "❌ ERROR: no '## ${VERSION}' section found in CHANGELOG.md." >&2
    echo "   Add the section (with '- ' bullets) before releasing — it becomes the" >&2
    echo "   changelog Sparkle shows before each update." >&2
    exit 1
fi

# Convert the Markdown bullets to the HTML <description> Sparkle renders.
# Body + version are passed via the environment so the heredoc stays the
# program on stdin (can't pipe data and a heredoc to the same stdin).
RELEASE_NOTES_HTML="$(
    RELEASE_NOTES_BODY="${RELEASE_NOTES_BODY}" RELEASE_VERSION="${VERSION}" python3 <<'PY'
import os, html
version = os.environ["RELEASE_VERSION"]
lines = [l.rstrip() for l in os.environ["RELEASE_NOTES_BODY"].splitlines() if l.strip()]
parts, in_ul = [], False
for line in lines:
    s = line.strip()
    if s[:2] in ("- ", "* "):
        if not in_ul:
            parts.append("    <ul>"); in_ul = True
        parts.append("      <li>" + html.escape(s[2:].strip()) + "</li>")
    else:
        if in_ul:
            parts.append("    </ul>"); in_ul = False
        parts.append("    <p>" + html.escape(s) + "</p>")
if in_ul:
    parts.append("    </ul>")
body = "\n".join(parts)
print(f"""<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<style>
  body {{ font-family: -apple-system, Helvetica, sans-serif; font-size: 13px; line-height: 1.45; color: #1d1d1f; margin: 0; padding: 10px 6px; }}
  h2 {{ font-size: 15px; margin: 0 0 10px; }}
  ul {{ margin: 0; padding-left: 18px; }}
  li {{ margin-bottom: 5px; }}
  p {{ margin: 0 0 6px; }}
  @media (prefers-color-scheme: dark) {{ body {{ color: #f5f5f7; }} }}
</style>
</head>
<body>
  <h2>Isle {html.escape(version)}</h2>
{body}
</body>
</html>""")
PY
)"

# REUSE_APP=1 repackages the app already exported for this version (steps 6-7 only),
# for changes that touch the DMG but not the app.
if [ "${REUSE_APP:-0}" = "1" ]; then
    echo "▶ 1-5/7 skipped, reusing ${APP_PATH}"
    xcrun stapler validate "${APP_PATH}"
else
echo "▶ 1/7 building SwiftPM CLIs"
swift build -c release --package-path Packages/IsleCore

echo "▶ 2/7 archiving"
mkdir -p "${BUILD_DIR}"
xcodebuild \
    -project DynamicIsland.xcodeproj \
    -scheme DynamicIsland \
    -configuration Release \
    -archivePath "${ARCHIVE_PATH}" \
    -destination 'generic/platform=macOS' \
    -allowProvisioningUpdates \
    MARKETING_VERSION="${VERSION}" \
    archive

echo "▶ 3/7 exporting Developer-ID-signed .app"
mkdir -p "${EXPORT_DIR}"
xcodebuild \
    -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportPath "${EXPORT_DIR}" \
    -exportOptionsPlist scripts/exportOptions.plist \
    -allowProvisioningUpdates

echo "▶ 4/7 zipping for notarization"
ditto -c -k --keepParent "${APP_PATH}" "${ZIP_PATH}"

echo "▶ 5/7 notarising via Apple"
xcrun notarytool submit "${ZIP_PATH}" \
    --keychain-profile "${NOTARY_KEYCHAIN_PROFILE}" \
    --wait
xcrun stapler staple "${APP_PATH}"
fi

echo "▶ 6/7 building DMG"
"${PROJECT_ROOT}/scripts/make-dmg.sh" "${APP_PATH}" "${DMG_PATH}"

# The .app inside the DMG was already notarized & stapled, but the DMG
# container itself is a separate artifact in Apple's eyes — Gatekeeper
# will phone home on first-open unless the DMG is also notarized and
# stapled. So we submit + wait again. This is fast (re-submitting an
# already-vetted .app inside a new container).
echo "Isle: notarising DMG container…"
xcrun notarytool submit "${DMG_PATH}" \
    --keychain-profile "${NOTARY_KEYCHAIN_PROFILE}" \
    --wait

xcrun stapler staple "${DMG_PATH}"

echo "▶ 7/7 generating Sparkle appcast entry"
DMG_SIZE=$(stat -f%z "${DMG_PATH}")

# Build number drives Sparkle's update comparison (sparkle:version). It must
# be the CFBundleVersion that actually shipped, NOT the marketing version —
# otherwise existing installs won't recognise the build as newer. Read it back
# from the signed app so the appcast always matches reality.
BUILD_NUMBER=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "${APP_PATH}/Contents/Info.plist")
# Same for the minimum system: advertising a lower one offers the update to Macs
# that cannot open it.
MINIMUM_SYSTEM=$(/usr/libexec/PlistBuddy -c 'Print LSMinimumSystemVersion' "${APP_PATH}/Contents/Info.plist")

# sign_update is NOT on PATH (it ships inside the Sparkle SwiftPM artifact
# bundle under DerivedData), so resolve it explicitly. A missing signature
# would silently break auto-update, so we fail hard if we can't produce one.
SIGN_UPDATE="$(command -v sign_update || true)"
if [ -z "${SIGN_UPDATE}" ]; then
    SIGN_UPDATE="$(find "${HOME}/Library/Developer/Xcode/DerivedData" -type f -name sign_update -perm +111 2>/dev/null | head -1)"
fi
SPARKLE_SIG=""
if [ -n "${SIGN_UPDATE}" ]; then
    SPARKLE_SIG=$("${SIGN_UPDATE}" "${DMG_PATH}" | awk -F'"' '/sparkle:edSignature/ {print $2}')
fi
if [ -z "${SPARKLE_SIG}" ]; then
    echo "❌ ERROR: no Sparkle EdDSA signature produced." >&2
    echo "   sign_update: ${SIGN_UPDATE:-<not found>}" >&2
    echo "   Ensure the private key is in the Keychain (generate_keys -p must print SUPublicEDKey)." >&2
    exit 1
fi

# DMG is hosted on GitHub Releases (tag v<version>); the appcast lives on the
# isle-main branch (matches SUFeedURL in Info.plist).
DMG_URL="https://github.com/rgranet/isle/releases/download/v${VERSION}/Isle-${VERSION}.dmg"
RELEASE_URL="https://github.com/rgranet/isle/releases/tag/v${VERSION}"

cat > "${APPCAST_STUB}" <<EOF
        <item>
            <title>Isle ${VERSION}</title>
            <link>${RELEASE_URL}</link>
            <sparkle:version>${BUILD_NUMBER}</sparkle:version>
            <sparkle:shortVersionString>${VERSION}</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>${MINIMUM_SYSTEM}</sparkle:minimumSystemVersion>
            <description><![CDATA[
${RELEASE_NOTES_HTML}
            ]]></description>
            <pubDate>$(date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
            <enclosure
                url="${DMG_URL}"
                length="${DMG_SIZE}"
                type="application/octet-stream"
                sparkle:edSignature="${SPARKLE_SIG}" />
        </item>
EOF

echo ""
echo "✅ Release ${VERSION} built (CFBundleVersion ${BUILD_NUMBER})."
echo "   App     : ${APP_PATH}"
echo "   DMG     : ${DMG_PATH}"
echo "   Appcast : ${APPCAST_STUB}"
echo ""
echo "Next steps:"
echo "  1. Publish the DMG on GitHub Releases under tag v${VERSION}:"
echo "       gh release create v${VERSION} --target main --title \"Isle ${VERSION}\" \"${DMG_PATH}\""
echo "  2. Insert the generated <item> at the top of Updates/appcast.xml on the"
echo "     isle-main branch (matches SUFeedURL), then commit + push."
echo "  3. Reminder: bump CURRENT_PROJECT_VERSION in the project BEFORE the next"
echo "     release — Sparkle compares build numbers (current: ${BUILD_NUMBER})."
echo "  4. Smoke test: launch the prior installed Isle build and watch it offer the update."
