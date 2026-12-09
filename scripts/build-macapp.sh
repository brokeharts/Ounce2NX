#!/usr/bin/env bash
# Builds build/Ounce2NX.app: the desktop app (src/gui) as a macOS app bundle
# that opens from Finder, the Dock or Launchpad.
#
#   Ounce2NX.app/Contents/
#     Info.plist
#     MacOS/ounce2nx-gui          the app (scripts/build-gui.sh)
#     Resources/engine/o2n_fetch.py  the download helper (only signed code
#                                 may be in MacOS/)
#     Resources/resources/        borealis's ./resources/ (inside a .app,
#                                 borealis works from Contents/Resources;
#                                 third_party/borealis/o2n-borealis.patch)
#     Resources/Ounce2NX.icns     the icon (src/settings/icon.jpg)
#
# The app carries no tools or Python of its own (unlike the AppImage): it
# uses an Ounce2NX checkout with its tools built (docs/building.md, macOS).
# At its first start it finds the checkout it was built in by walking up
# from Contents/MacOS, and keeps that path; moved elsewhere (for example to
# /Applications) after that first start, it keeps using it. Setup can
# choose another.
#
# The bundle is signed ad hoc (no Apple Developer ID): it opens on the Mac
# that built it. Copied to another Mac, macOS asks once (Control-click >
# Open, or System Settings > Privacy & Security > Open Anyway).
#
# usage: scripts/build-macapp.sh [--out DIR]   (default: build/)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT="$ROOT/build"
while [ $# -gt 0 ]; do
    case "$1" in
        --out) OUT="$2"; shift 2 ;;
        *) echo "usage: $0 [--out DIR]" >&2; exit 2 ;;
    esac
done

fail() {
    echo "macapp: $*" >&2
    exit 1
}

[ "$(uname -s)" = Darwin ] || fail "builds on macOS only (iconutil, codesign)"
for t in sips iconutil codesign plutil; do
    command -v "$t" >/dev/null 2>&1 || fail "$t is missing (it comes with macOS and Xcode's command line tools)"
done

"$ROOT/scripts/build-gui.sh"
GUI="$ROOT/build/gui"
[ -x "$GUI/ounce2nx-gui" ] || fail "no $GUI/ounce2nx-gui"
[ -d "$GUI/resources" ] || fail "no $GUI/resources"
[ -f "$GUI/engine/o2n_fetch.py" ] || fail "no $GUI/engine/o2n_fetch.py"

VERSION="$(sed -n 's/^#define O2N_VERSION "\(.*\)"$/\1/p' include/o2n/version.h)"
[ -n "$VERSION" ] || fail "no O2N_VERSION in include/o2n/version.h"
COMMIT="$(git -C "$ROOT" rev-parse --short=12 HEAD 2>/dev/null || echo unknown)"

mkdir -p "$OUT"
APP="$OUT/Ounce2NX.app"
TMP="$OUT/.Ounce2NX.app.tmp"
rm -rf "$TMP"
mkdir -p "$TMP/Contents/MacOS" "$TMP/Contents/Resources"

cp "$GUI/ounce2nx-gui" "$TMP/Contents/MacOS/"
cp -R "$GUI/engine" "$TMP/Contents/Resources/engine"
cp -R "$GUI/resources" "$TMP/Contents/Resources/resources"

# The icon: every size iconutil takes up to the 256x256 source.
ICONSET="$OUT/.Ounce2NX.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
sips -s format png src/settings/icon.jpg --out "$ICONSET/src.png" >/dev/null
for s in 16 32 128 256; do
    sips -z "$s" "$s" "$ICONSET/src.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
done
for s in 16 32 128; do
    d=$((s * 2))
    sips -z "$d" "$d" "$ICONSET/src.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
rm -f "$ICONSET/src.png"
iconutil -c icns "$ICONSET" -o "$TMP/Contents/Resources/Ounce2NX.icns"
rm -rf "$ICONSET"

cat > "$TMP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Ounce2NX</string>
    <key>CFBundleDisplayName</key>
    <string>Ounce2NX</string>
    <key>CFBundleExecutable</key>
    <string>ounce2nx-gui</string>
    <key>CFBundleIdentifier</key>
    <string>local.ounce2nx.desktop</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION+$COMMIT</string>
    <key>CFBundleIconFile</key>
    <string>Ounce2NX</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>11.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.developer-tools</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
EOF
plutil -lint "$TMP/Contents/Info.plist" >/dev/null || fail "Info.plist does not check out"

# Ad hoc: the executable was signed by the linker, but the bundle around it
# is new; without a seal macOS may call it damaged.
if ! out="$(codesign --force --sign - --timestamp=none "$TMP" 2>&1)"; then
    echo "$out" >&2
    fail "codesign could not sign the bundle"
fi
codesign --verify --strict "$TMP" || fail "the bundle's signature does not verify"

rm -rf "$APP"
mv "$TMP" "$APP"
echo "macapp: built $APP (Ounce2NX $VERSION, commit $COMMIT)"
