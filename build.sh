#!/bin/bash
# Builds Murmur and installs it in Applications. Quit Murmur first. New here? Use install.sh instead.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=.build/Murmur.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Murmur.icns "$APP/Contents/Resources/"
cp .build/release/Murmur "$APP/Contents/MacOS/Murmur"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.murmur.app</string>
<key>CFBundleName</key><string>Murmur</string>
<key>CFBundleExecutable</key><string>Murmur</string>
<key>CFBundleIconFile</key><string>Murmur</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSMicrophoneUsageDescription</key><string>Murmur listens only while you dictate, and turns your speech into text on this Mac.</string>
</dict></plist>
P
# A stable signature keeps the Accessibility permission after each rebuild.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
# The hardened runtime stops other programs loading code into Murmur to borrow its permissions.
codesign --force --options runtime --entitlements Resources/Murmur.entitlements -s "${IDENTITY:--}" "$APP"
# Keep a single copy, so macOS permissions always point at the installed app.
rm -rf /Applications/Murmur.app
ditto "$APP" /Applications/Murmur.app
rm -rf "$APP"
