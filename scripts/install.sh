#!/bin/bash
# Builds Picassio and installs it in /Applications (or the folder you name).
set -euo pipefail
cd "$(dirname "$0")/.."
target="${1:-/Applications}/Picassio.app"

if pgrep -xq Picassio; then
    echo "Picassio is open. Close it first, so unsaved edits aren't lost." >&2
    exit 1
fi
scripts/build.sh
if [[ -e "$target" ]]; then
    id="$(defaults read "$target/Contents/Info" CFBundleIdentifier 2>/dev/null || true)"
    if [[ "$id" != com.picassio.Picassio ]]; then
        echo "error: $target is a different app, so it was left alone." >&2
        exit 1
    fi
    rm -rf "$target"
fi
ditto build/Picassio.app "$target"
# Adds Picassio to Finder's Open With menu right away.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$target"
echo "Installed $target"
