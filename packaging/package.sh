#!/bin/bash
# Builds Klippy.app bundle and a distributable Klippy-<version>.dmg.
# Ad-hoc signed (free, no Apple Developer account required).

set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-1.0}"
APP="dist/Klippy.app"
DMG="dist/Klippy-${VERSION}.dmg"

echo "▶ Building Klippy ${VERSION}…"

# 1. Clean & build release binary
rm -rf dist
mkdir -p dist
swift build -c release

# 2. Generate icon if missing
if [ ! -f packaging/AppIcon.icns ]; then
    echo "▶ Generating app icon…"
    swift packaging/make-icon.swift
fi

# 3. Build .app bundle
echo "▶ Assembling Klippy.app…"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Klippy        "$APP/Contents/MacOS/Klippy"
cp packaging/Info.plist          "$APP/Contents/Info.plist"
cp packaging/AppIcon.icns        "$APP/Contents/Resources/AppIcon.icns"

# 4. Ad-hoc code sign (free; users see Gatekeeper warning once)
echo "▶ Code signing (ad-hoc)…"
codesign --deep --force --sign - --options runtime "$APP"
codesign --verify --verbose "$APP"

# 5. Build DMG with /Applications symlink for drag-to-install
echo "▶ Building DMG…"
DMG_STAGING=$(mktemp -d)
cp -R "$APP" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"
hdiutil create \
    -volname "Klippy" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG" >/dev/null
rm -rf "$DMG_STAGING"

echo ""
echo "✅ Done."
echo "   App: $APP"
echo "   DMG: $DMG  ($(du -h "$DMG" | cut -f1))"
echo ""
echo "Test locally:  open $APP"
echo "Distribute:    upload $DMG to GitHub Releases"
