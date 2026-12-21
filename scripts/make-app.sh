#!/bin/zsh
# Builds ImagePir and assembles build/ImagePir.app (ad-hoc signed).
# Usage: scripts/make-app.sh [debug|release]   (default: release)
# The app is a universal binary (Apple Silicon + Intel). To build only for this Mac:
#   IMAGEPIR_ARCHS=arm64 scripts/make-app.sh
set -euo pipefail

CONFIG="${1:-release}"
ROOT="${0:A:h:h}"
cd "$ROOT"

# Build outside the project: when it lives in an iCloud-synced folder (~/Documents),
# sync tags the build products with attributes that break code signing.
SCRATCH="${IMAGEPIR_BUILD_DIR:-$HOME/Library/Caches/ImagePir/build}"
ARCHS=(${=${IMAGEPIR_ARCHS:-arm64 x86_64}})
MIN_MACOS="14.0"

# One build per architecture, each in its own scratch folder (works with the Command Line
# Tools alone, no Xcode needed), then lipo joins them into a single universal executable.
SLICES=()
for ARCH in $ARCHS; do
  TRIPLE="$ARCH-apple-macosx$MIN_MACOS"
  ARCH_SCRATCH="$SCRATCH/$ARCH"
  swift build -c "$CONFIG" --scratch-path "$ARCH_SCRATCH" --triple "$TRIPLE"
  SLICES+=("$(swift build -c "$CONFIG" --scratch-path "$ARCH_SCRATCH" --triple "$TRIPLE" --show-bin-path)/ImagePir")
done

# Assemble and sign here too, for the same reason; the finished app is then copied to build/.
APP="$SCRATCH/app/ImagePir.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/ImagePir"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
[[ -f "$ROOT/Resources/AppIcon.icns" ]] && cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/"
# Translations: macOS picks the system language, English when it isn't available.
cp -R "$ROOT"/Resources/*.lproj "$APP/Contents/Resources/"
# GPL-3.0: the license text travels with every copy of the app.
cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE.txt"

xattr -cr "$APP"
codesign --force --sign - "$APP" >/dev/null
codesign --verify --strict "$APP"

BUILT="$ROOT/build/ImagePir.app"
rm -rf "$BUILT"
mkdir -p "$ROOT/build"
ditto "$APP" "$BUILT"
APP="$BUILT"

# Let Launch Services know about the app so "Open With" lists it.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
[[ -x "$LSREGISTER" ]] && "$LSREGISTER" -f "$APP" || echo "warning: could not register with Launch Services"

echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/ImagePir"))"
