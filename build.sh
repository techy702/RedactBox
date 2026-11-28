#!/bin/bash
# Builds RedactBox.app into ./build (ad-hoc signed) and installs a copy to ~/Applications.
# Note: every rebuild changes the ad-hoc signature, so macOS may ask for Screen Recording again
# (only needed for Blur/Pixelate styles).
# Headless check (never shows a box): ~/Applications/RedactBox.app/Contents/MacOS/RedactBox --selftest
set -euo pipefail
cd "$(dirname "$0")"
APP=build/RedactBox.app
mkdir -p "$APP/Contents/MacOS"
swiftc -O -target arm64-apple-macos14.0 -o "$APP/Contents/MacOS/RedactBox" Sources/*.swift \
  -framework AppKit -framework ServiceManagement -framework ScreenCaptureKit -framework Carbon -framework CoreImage
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
if [ ! -f build/AppIcon.icns ]; then
  swiftc -O -o build/makeicon Tools/MakeIcon.swift -framework AppKit
  ./build/makeicon build/AppIcon.iconset && iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp build/AppIcon.iconset/icon_512x512.png "$APP/Contents/Resources/AppIcon.png"
codesign --force -s - "$APP"
mkdir -p "$HOME/Applications"
ditto "$APP" "$HOME/Applications/RedactBox.app"
echo "Built and installed: $HOME/Applications/RedactBox.app"
