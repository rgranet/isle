#!/bin/bash
#
# import-atoll.sh: add a snapshot of an Atoll release to the `upstream/atoll`
# branch, so that merging it into Isle is an ordinary three-way merge.
#
#   GIT_LFS_SKIP_SMUDGE=1 git clone https://github.com/Ebullioscopic/Atoll ../atoll
#   ./scripts/import-atoll.sh ../atoll v3.2.0
#   git merge upstream/atoll
#
# Snapshots are used instead of Atoll's real history because that history holds
# Git LFS pointers whose objects Isle does not have, and weighs about 160 MB.
# The paths below never enter Isle. Keep the list stable: removing an entry
# makes the next merge see those files as added by upstream.

set -euo pipefail

CLONE=${1:?usage: import-atoll.sh <atoll-clone> <revision>}
REV=${2:?usage: import-atoll.sh <atoll-clone> <revision>}
BRANCH=upstream/atoll

EXCLUDED=(
    '*.mov' '*.gif' '*.mp4' .gitattributes          # Git LFS
    .github Updates ExportOptions.plist              # CI, update feeds, signing
    ReadMe.md CHANGELOG.md VERSION docs/releases     # Atoll's own documents
    DynamicIslandSamples
    'DynamicIsland/Assets.xcassets/AppIcon*'         # Atoll's icons and logo
    DynamicIsland/Assets.xcassets/logo.imageset
    Localizable.xcstrings                            # stray copy at the root
    SECURITY.md 'scripts/*.rb'                       # Atoll's contacts, one-off project scripts
    tests/test_privacy_configuration.py              # checks Atoll's CI and wording
)

PATHSPECS=()
for path in "${EXCLUDED[@]}"; do PATHSPECS+=(":(top)$path"); done

SHA=$(git -C "$CLONE" rev-parse "$REV^{commit}")
DATE=$(git -C "$CLONE" log -1 --format=%cI "$SHA")
PARENT=$(git rev-parse -q --verify "refs/heads/$BRANCH" || true)

# Build the filtered tree inside the clone, with a throwaway index.
INDEX=$(mktemp -u)
trap 'rm -f "$INDEX"' EXIT
GIT_INDEX_FILE=$INDEX git -C "$CLONE" read-tree "$SHA"
GIT_INDEX_FILE=$INDEX git -C "$CLONE" rm -rqf --cached --ignore-unmatch -- "${PATHSPECS[@]}"
TREE=$(GIT_INDEX_FILE=$INDEX git -C "$CLONE" write-tree)

# Copy only that tree, not the commits behind it.
echo "$TREE" | git -C "$CLONE" pack-objects --revs --stdout -q | git index-pack --stdin >/dev/null

COMMIT=$(git commit-tree "$TREE" ${PARENT:+-p "$PARENT"} -F - <<MSG
Atoll snapshot: $REV

Upstream-Repository: https://github.com/Ebullioscopic/Atoll
Upstream-Commit: $SHA
Upstream-Date: $DATE

Tree of the upstream commit, filtered by scripts/import-atoll.sh.
MSG
)
git update-ref "refs/heads/$BRANCH" "$COMMIT"
echo "$BRANCH is now $COMMIT ($REV)"
