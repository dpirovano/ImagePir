#!/bin/zsh
# Builds ImagePir and assembles build/ImagePir.app (ad-hoc signed).
# Usage: scripts/make-app.sh [debug|release]   (default: release)
set -euo pipefail

CONFIG="${1:-release}"
ROOT="${0:A:h:h}"
cd "$ROOT"

# Build outside the project: when it lives in an iCloud-synced folder (~/Documents),
# sync tags the build products with attributes that break code signing.
SCRATCH="${IMAGEPIR_BUILD_DIR:-$HOME/Library/Caches/ImagePir/build}"
swift build -c "$CONFIG" --scratch-path "$SCRATCH"
BIN_DIR="$(swift build -c "$CONFIG" --scratch-path "$SCRATCH" --show-bin-path)"

APP="$ROOT/build/ImagePir.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN_DIR/ImagePir" "$APP/Contents/MacOS/ImagePir"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
[[ -f "$ROOT/Resources/AppIcon.icns" ]] && cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/"
# Translations: macOS picks the system language, English when it isn't available.
cp -R "$ROOT"/Resources/*.lproj "$APP/Contents/Resources/"

xattr -cr "$APP"
codesign --force --sign - "$APP" >/dev/null

# Let Launch Services know about the app so "Open With" lists it.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
[[ -x "$LSREGISTER" ]] && "$LSREGISTER" -f "$APP" || echo "warning: could not register with Launch Services"

echo "Built $APP"
