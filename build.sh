#!/bin/bash
# Domates Büyücüsü uygulamasını derler: ./build.sh  →  build/DomatesBuyucusu.app
set -euo pipefail
cd "$(dirname "$0")"
APP="build/DomatesBuyucusu.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 Sources/*.swift -o "$APP/Contents/MacOS/DomatesBuyucusu"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/*.png "$APP/Contents/Resources/"
codesign --force --deep -s - "$APP" >/dev/null 2>&1
echo "Hazır: $APP"
