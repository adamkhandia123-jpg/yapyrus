#!/bin/bash
# Installs Murmur: gets the speech model, checks it, builds the app and puts it in Applications.
set -euo pipefail
cd "$(dirname "$0")"

MODEL_REPO="https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v2-coreml/resolve/ee09c569f73759e6d44c9bd16766f477b2b36d39"
SUPPORT="$HOME/Library/Application Support"
MODEL="$SUPPORT/Murmur/parakeet-v2"
SHARED="$SUPPORT/FluidAudio/Models/parakeet-tdt-0.6b-v2-coreml"
SUMS="$PWD/Resources/model.sha256"

stop() { echo "Murmur can't be installed: $1" >&2; exit 1; }

[ "$(uname -m)" = arm64 ] || stop "it needs a Mac with Apple silicon (M1 or later)."
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || stop "it needs macOS 14 or later."
xcrun --find swift >/dev/null 2>&1 || stop "it needs Xcode 26 or later. Get it from the App Store, open it once, then run this again."
SWIFT=$(xcrun swift --version 2>/dev/null | sed -nE 's/.*Swift version ([0-9]+)\.([0-9]+).*/\1 \2/p' | head -1)
read -r MAJOR MINOR <<< "${SWIFT:-0 0}"
[ "$MAJOR" -gt 6 ] || { [ "$MAJOR" -eq 6 ] && [ "$MINOR" -ge 2 ]; } || stop "it needs Xcode 26 or later. Update Xcode, then run this again."

check() { (cd "$1" && shasum -a 256 --status -c "$SUMS") 2>/dev/null; }

if check "$MODEL"; then
    echo "Speech model: already here."
else
    PARTIAL="$MODEL.download"
    mkdir -p "$PARTIAL"
    if check "$SHARED"; then
        echo "Speech model: copying the one already on this Mac."
        cp -Rc "$SHARED/." "$PARTIAL/"
    else
        echo "Speech model: downloading about 460 MB. This happens once."
        while read -r _ file; do
            mkdir -p "$PARTIAL/$(dirname "$file")"
            curl --fail --location --retry 3 --continue-at - --progress-bar --output "$PARTIAL/$file" "$MODEL_REPO/$file" || {
                rm -f "$PARTIAL/$file"
                curl --fail --location --retry 3 --progress-bar --output "$PARTIAL/$file" "$MODEL_REPO/$file"
            }
        done < "$SUMS"
    fi
    check "$PARTIAL" || { rm -rf "$PARTIAL"; stop "the speech model didn't download correctly. Run this again."; }
    rm -rf "$MODEL"
    mv "$PARTIAL" "$MODEL"
fi

[ "${1:-}" = --model-only ] && exit 0

echo "Building Murmur. The first time takes a few minutes."
pkill -x Murmur 2>/dev/null && sleep 1
./build.sh
open /Applications/Murmur.app
echo
echo "Murmur is installed. Follow \"Finish setting up\" in its window to switch on Microphone and Accessibility."
