#!/bin/zsh
# Prepares everything needed for a GitHub release in dist/<version>/:
#   ImagePir-<version>.zip        universal app + LICENSE.txt
#   ImagePir-<version>.zip.sha256 checksum (shasum -a 256 -c can verify it)
#   release-notes.md              the CHANGELOG section for this version + checksum
# Usage: scripts/make-release.sh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "$ROOT"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
NAME="ImagePir-$VERSION"
OUT="$ROOT/dist/$VERSION"

# The changelog must describe this version before anything is published.
NOTES="$(awk -v v="$VERSION" '
  $0 ~ "^## \\[" v "\\]" { on = 1; next }
  on && /^## \[/ { exit }
  on { print }
' CHANGELOG.md | sed -e '/./,$!d')"
if [[ -z "${NOTES//[[:space:]]/}" ]]; then
  echo "error: CHANGELOG.md has no section '## [$VERSION]'" >&2
  exit 1
fi

scripts/make-app.sh release

# Package the signed original, not the copy in build/: iCloud may have tagged that one.
SCRATCH="${IMAGEPIR_BUILD_DIR:-$HOME/Library/Caches/ImagePir/build}"

rm -rf "$OUT"
STAGE="$SCRATCH/stage"
rm -rf "$STAGE"
mkdir -p "$OUT" "$STAGE"
ditto "$SCRATCH/app/ImagePir.app" "$STAGE/ImagePir.app"
cp LICENSE "$STAGE/LICENSE.txt"

# --norsrc: no AppleDouble/resource-fork files inside the zip.
( cd "$STAGE" && ditto -c -k --norsrc --keepParent ImagePir.app "$OUT/$NAME.zip" \
  && zip -q "$OUT/$NAME.zip" LICENSE.txt )
rm -rf "$STAGE"

( cd "$OUT" && shasum -a 256 "$NAME.zip" > "$NAME.zip.sha256" )
SHA="$(cut -d' ' -f1 "$OUT/$NAME.zip.sha256")"

cat > "$OUT/release-notes.md" <<EOF
$NOTES

---

**Requirements:** macOS 14 Sonoma or later · Apple Silicon or Intel

**First launch:** ImagePir isn't notarized by Apple yet. If macOS says it can't verify the app,
open System Settings › Privacy & Security and click **Open Anyway**.

**SHA-256** of \`$NAME.zip\`:
\`\`\`
$SHA
\`\`\`
Verify with: \`shasum -a 256 -c $NAME.zip.sha256\`

ImagePir is free software, licensed under the GNU GPL v3.
EOF

echo
echo "Release $VERSION ready in $OUT:"
ls -lh "$OUT"
echo "SHA-256: $SHA"
