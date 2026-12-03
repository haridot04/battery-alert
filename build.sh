#!/bin/zsh
# Builds build/Battery Alert.app (release, ad-hoc signed).
# Usage: ./build.sh [--install]   --install also copies it to ~/Applications
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/BatteryAlert"

APP="build/Battery Alert.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/BatteryAlert"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp -R BatAssets/frames "$APP/Contents/Resources/frames"
cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"
cp BatAssets/bubble_amber.png BatAssets/bubble_red.png Resources/copy.json "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p ~/Applications
  rm -rf ~/Applications/"Battery Alert.app"
  cp -R "$APP" ~/Applications/
  echo "Installed to ~/Applications/Battery Alert.app"
fi
