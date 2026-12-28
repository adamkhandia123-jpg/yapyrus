#!/bin/bash
# Builds Yapyrus and installs it in Applications. Quit Yapyrus first. New here? Use install.sh instead.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=.build/Yapyrus.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Yapyrus.icns "$APP/Contents/Resources/"
cp .build/release/Yapyrus "$APP/Contents/MacOS/Yapyrus"
# Debugging notes hold the path of the folder it was built in, which includes your username.
strip -S "$APP/Contents/MacOS/Yapyrus"
# The exact code this copy is built from, if nothing has been changed since it was saved.
COMMIT=main
if [ -z "$(git status --porcelain 2>/dev/null)" ]; then COMMIT=$(git rev-parse HEAD 2>/dev/null || echo main); fi
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.yapyrus.app</string>
<key>CFBundleName</key><string>Yapyrus</string>
<key>CFBundleExecutable</key><string>Yapyrus</string>
<key>CFBundleIconFile</key><string>Yapyrus</string>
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
<key>NSCalendarsFullAccessUsageDescription</key><string>Yapyrus reads today's events for your spoken update. They stay on this Mac.</string>
<key>NSRemindersFullAccessUsageDescription</key><string>Yapyrus reads what's due today for your spoken update. It stays on this Mac.</string>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
$([ "$COMMIT" = main ] || echo "<key>YapyrusCommit</key><string>$COMMIT</string>")
<key>NSMicrophoneUsageDescription</key><string>Yapyrus listens only while you dictate, and turns your speech into text on this Mac.</string>
</dict></plist>
P
# Tells Siri and Shortcuts what Yapyrus can do.
LISTS=$(mktemp -d)
find "$PWD/Sources/Yapyrus" -name '*.swift' > "$LISTS/sources"
find "$PWD/.build/out/Intermediates.noindex/Yapyrus.build/Release/Yapyrus-p.build" -name '*.swiftconstvalues' > "$LISTS/values" 2>/dev/null || true
xcrun appintentsmetadataprocessor --output "$APP/Contents/Resources" --module-name Yapyrus --bundle-identifier local.yapyrus.app \
    --toolchain-dir "$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain" --sdk-root "$(xcrun --show-sdk-path)" \
    --xcode-version "$(xcodebuild -version | awk '/Build/{print $3}')" --platform-family macOS --deployment-target 14.0 \
    --target-triple arm64-apple-macos14.0 --source-file-list "$LISTS/sources" --swift-const-vals-list "$LISTS/values" \
    --force --compile-time-extraction --no-app-shortcuts-localization > "$LISTS/log" 2>&1 || cat "$LISTS/log"
[ -d "$APP/Contents/Resources/Metadata.appintents" ] || echo "Siri won't know about this copy, but everything else works."

cp THIRD-PARTY.md LICENSE "$APP/Contents/Resources/"
# The hardened runtime stops other programs loading code into Yapyrus to borrow its permissions.
sign() { codesign --force --options runtime --entitlements Resources/Yapyrus.entitlements -s "$1" "$APP"; }

if [ "${1:-}" = --download ]; then
    # Makes the ready-to-use download, with the speech model inside. Signed without a personal identity.
    cp -Rc "$HOME/Library/Application Support/Yapyrus/parakeet-v2" "$APP/Contents/Resources/"
    sign -
    rm -rf .build/disk .build/Yapyrus.dmg && mkdir .build/disk
    mv "$APP" .build/disk/
    # dmgbuild adds the picture with instructions. Without it, you get a plain window.
    if command -v dmgbuild >/dev/null; then
        make() { dmgbuild -s Resources/disk.py -D app=.build/disk/Yapyrus.app Yapyrus .build/Yapyrus.dmg >/dev/null; }
    else
        ln -s /Applications .build/disk/Applications
        make() { hdiutil create -quiet -ov -volname Yapyrus -srcfolder .build/disk -format UDZO .build/Yapyrus.dmg; }
    fi
    # macOS is sometimes still busy with the folder, so this may take a few goes.
    for try in 1 2 3 4 5; do
        make && break
        [ "$try" -lt 5 ] || { echo "The download couldn't be made." >&2; exit 1; }
        sleep 3
    done
    rm -rf .build/disk
    echo ".build/Yapyrus.dmg is ready."
    exit
fi

# A stable signature keeps the Accessibility permission after each rebuild.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
sign "${IDENTITY:--}"
# Keep a single copy, so macOS permissions always point at the installed app.
rm -rf /Applications/Yapyrus.app
ditto "$APP" /Applications/Yapyrus.app
rm -rf "$APP"
