#!/bin/sh
# Builds HerdrNotch.app into ~/Applications.
set -eu
cd "$(dirname "$0")"
app="$HOME/Applications/HerdrNotch.app"
mkdir -p "$app/Contents/MacOS"
swiftc -O -swift-version 5 Sources/*.swift -o "$app/Contents/MacOS/HerdrNotch"
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
# A running copy is the old build; the next alert starts the new one.
pkill -x HerdrNotch || true
echo "built $app"
