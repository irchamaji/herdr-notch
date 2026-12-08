#!/bin/sh
# Builds HerdrNotch.app into ~/Applications.
set -eu
cd "$(dirname "$0")"
app="$HOME/Applications/HerdrNotch.app"
mkdir -p "$app/Contents/MacOS"
swiftc -O -swift-version 5 Sources/main.swift Sources/sound.swift -o "$app/Contents/MacOS/HerdrNotch"
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "built $app"
