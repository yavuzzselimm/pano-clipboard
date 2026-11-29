#!/bin/zsh
# Builds build/Pano.app with swiftc (no Xcode project needed).
set -euo pipefail
cd "${0:A:h}"

APP=build/Pano.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -O \
    -target arm64-apple-macos14.0 \
    -o "$APP/Contents/MacOS/Pano" \
    Sources/*.swift

cp Resources/Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature with the sandbox entitlement and hardened runtime.
codesign --force --sign - --options runtime \
    --entitlements Resources/Pano.entitlements \
    "$APP"

echo "Built $APP"
