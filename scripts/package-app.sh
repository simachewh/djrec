#!/bin/bash
# Builds DJRecApp in release mode and packages it as a double-clickable .app,
# ad-hoc signed (no paid Apple Developer account needed) and zipped for
# distribution. Run from anywhere; paths below are relative to this script.
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="djrec"
BUNDLE_ID="com.simachewh.djrec"
DIST_DIR="dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"

echo "==> Building release binary"
swift build -c release --product DJRecApp

echo "==> Assembling $APP_BUNDLE"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp ".build/release/DJRecApp" "$APP_BUNDLE/Contents/MacOS/DJRecApp"
cp "packaging/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "packaging/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

echo "==> Ad-hoc code signing (no Developer ID — friends will need to right-click > Open the first time)"
codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"

echo "==> Zipping for distribution"
ZIP_PATH="$DIST_DIR/$APP_NAME.zip"
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

echo "==> Done: $ZIP_PATH"
