#!/bin/bash
# Builds a distributable DMG + tarball in dist/.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
APP="$HOME/Library/Application Support/DisplayCorners/DisplayCorners.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Info.plist")"

"$ROOT/scripts/ctl.sh" build
rm -rf "$DIST"
mkdir -p "$DIST/payload"

cp -R "$APP" "$DIST/payload/"
cp "$ROOT/install.sh" "$ROOT/README.md" "$DIST/payload/"
mkdir -p "$DIST/payload/scripts"
cp "$ROOT/scripts/ctl.sh" "$DIST/payload/scripts/"
mkdir -p "$DIST/payload/LaunchAgent"
cp "$ROOT/LaunchAgent/com.local.display-corners.plist" "$DIST/payload/LaunchAgent/"

tar -czf "$DIST/DisplayCorners-$VERSION.tar.gz" -C "$DIST/payload" .

DMG="$DIST/DisplayCorners-$VERSION.dmg"
hdiutil create -volname "DisplayCorners $VERSION" -srcfolder "$DIST/payload" -ov -format UDZO "$DMG" >/dev/null

echo "Artifacts:"
ls -lh "$DIST"/*.tar.gz "$DIST"/*.dmg
