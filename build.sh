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
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>Recording</string>
<key>CFBundleTypeRole</key><string>Viewer</string>
<key>LSHandlerRank</key><string>None</string>
<key>LSItemContentTypes</key><array><string>public.audio</string><string>public.movie</string></array>
</dict></array>
<key>LSUIElement</key><true/>
<key>NSMicrophoneUsageDescription</key><string>Murmur listens only while you dictate, and turns your speech into text on this Mac.</string>
</dict></plist>
P
cp THIRD-PARTY.md LICENSE "$APP/Contents/Resources/"
# The hardened runtime stops other programs loading code into Murmur to borrow its permissions.
sign() { codesign --force --options runtime --entitlements Resources/Murmur.entitlements -s "$1" "$APP"; }

if [ "${1:-}" = --download ]; then
    # Makes the ready-to-use download, with the speech model inside. Signed without a personal identity.
    cp -Rc "$HOME/Library/Application Support/Murmur/parakeet-v2" "$APP/Contents/Resources/"
    sign -
    rm -rf .build/disk .build/Murmur.dmg && mkdir .build/disk
    mv "$APP" .build/disk/ && ln -s /Applications .build/disk/Applications
    hdiutil create -quiet -volname Murmur -srcfolder .build/disk -format UDZO .build/Murmur.dmg
    rm -rf .build/disk
    echo ".build/Murmur.dmg is ready."
    exit
fi

# A stable signature keeps the Accessibility permission after each rebuild.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
sign "${IDENTITY:--}"
# Keep a single copy, so macOS permissions always point at the installed app.
rm -rf /Applications/Murmur.app
ditto "$APP" /Applications/Murmur.app
rm -rf "$APP"
