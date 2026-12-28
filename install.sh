#!/bin/bash
# Installs Yapyrus: gets the speech model, checks it, builds the app and puts it in Applications.
#   ./install.sh                Install, or update
#   ./install.sh --languages    Also get the model for 25 European languages
#   ./install.sh --languages-only   Just get that model, for the ready-made download
#   ./install.sh --model-only   Just get the English model
set -euo pipefail
cd "$(dirname "$0")"

SUPPORT="$HOME/Library/Application Support"
SUMS="$PWD/Resources"

stop() { echo "Yapyrus can't be installed: $1" >&2; exit 1; }
check() { (cd "$1" && shasum -a 256 --status -c "$2") 2>/dev/null; }

# get <name> <checksums> <folder other apps keep it in> <address> <size>
get() {
    local model="$SUPPORT/Yapyrus/$1" sums="$SUMS/$2" shared="$SUPPORT/FluidAudio/Models/$3" address="$4" partial file
    if check "$model" "$sums"; then echo "Speech model: already here."; return; fi
    partial="$model.download"
    mkdir -p "$partial"
    if check "$shared" "$sums"; then
        echo "Speech model: copying the one already on this Mac."
        cp -Rc "$shared/." "$partial/"
    else
        echo "Speech model: downloading about $5. This happens once."
        while read -r _ file; do
            mkdir -p "$partial/$(dirname "$file")"
            # Starts each file afresh, so a broken download can't be left half finished.
            curl --fail --location --retry 3 --progress-bar --output "$partial/$file" "$address/$file"
        done < "$sums"
    fi
    check "$partial" "$sums" || stop "the speech model didn't download correctly. Run this again."
    if [ -d "$model" ]; then mv "$model" "$model.old-$(date +%s)"; fi
    mv "$partial" "$model"
}

[ "$(uname -m)" = arm64 ] || stop "it needs a Mac with Apple silicon."
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || stop "it needs macOS 14 or later."

FROM=https://huggingface.co/FluidInference
[ "${1:-}" = --languages-only ] || get parakeet-v2 english.sha256 parakeet-tdt-0.6b-v2-coreml "$FROM/parakeet-tdt-0.6b-v2-coreml/resolve/ee09c569f73759e6d44c9bd16766f477b2b36d39" "460 MB"
[ "${1:-}" = --model-only ] && exit 0
if [ "${1:-}" = --languages ] || [ "${1:-}" = --languages-only ]; then
    get parakeet-ultra languages.sha256 parakeet-ultra "$FROM/parakeet-ultra-coreml/resolve/95eaa59a39d4394f047a4dc5cce480388a60d1b6" "630 MB"
fi
[ "${1:-}" = --languages-only ] && { echo "Now choose 25 languages in Yapyrus > Settings."; exit 0; }

xcrun --find swift >/dev/null 2>&1 || stop "it needs Xcode 26 or later. Get it from the App Store, open it once, then run this again."
read -r MAJOR MINOR <<< "$(xcrun swift --version 2>/dev/null | sed -nE 's/.*Swift version ([0-9]+)\.([0-9]+).*/\1 \2/p' | head -1)"
[ "${MAJOR:-0}" -gt 6 ] || { [ "${MAJOR:-0}" -eq 6 ] && [ "${MINOR:-0}" -ge 2 ]; } || stop "it needs Xcode 26 or later. Update Xcode, then run this again."

echo "Building Yapyrus. The first time takes a few minutes."
pkill -x Yapyrus 2>/dev/null && sleep 1
./build.sh
open /Applications/Yapyrus.app
echo
echo "Yapyrus is installed. Its welcome will take you through the rest."
