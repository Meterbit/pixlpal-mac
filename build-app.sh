#!/bin/sh
# Builds Pixlpal.app in build/. Signing: SIGN_IDENTITY (default "-", ad hoc: fine on this Mac only). For other Macs
# sign with a "Developer ID Application" identity (hardened runtime is added) and notarise: see README.md.
set -e
cd "$(dirname "$0")"
IDENTITY="${SIGN_IDENTITY:--}"
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/PixlpalMac"
APP=build/Pixlpal.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PixlpalMac"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ "$IDENTITY" = "-" ]; then
    codesign --force --sign - --entitlements Resources/PixlpalMac.entitlements "$APP"
else
    codesign --force --options runtime --timestamp --sign "$IDENTITY" --entitlements Resources/PixlpalMac.entitlements "$APP"
fi
codesign --verify --strict "$APP"
echo "Built $APP"
