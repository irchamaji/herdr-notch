#!/bin/sh
# Builds the app and copies the mod into Herdr. An existing mod.json keeps your settings.
set -eu
cd "$(dirname "$0")"
./build.sh
mod="${HERDR_APP_HOME:-$HOME/.config/herdr-app}/mods/notch-alerts"
mkdir -p "$mod"
cp mod/*.js "$mod/"
[ -f "$mod/mod.json" ] || cp mod/mod.json "$mod/mod.json"
echo "installed $mod"
