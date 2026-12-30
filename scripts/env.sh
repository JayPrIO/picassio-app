# shellcheck shell=bash
# Sourced by the other scripts. Picks an SDK that can compile SwiftUI.
#
# In the macOS 27 SDK, SwiftUI's @State is a macro whose plugin ships only with
# Xcode. With just the Command Line Tools, fall back to the newest older SDK.
if [[ -z "${SDKROOT:-}" && "$(xcode-select -p)" == */CommandLineTools ]]; then
    sdk="$(find /Library/Developer/CommandLineTools/SDKs -maxdepth 1 \( -name 'MacOSX15.*.sdk' -o -name 'MacOSX26.*.sdk' \) | sort -V | tail -1)"
    if [[ -z "$sdk" ]]; then
        echo "error: no macOS 15 or 26 SDK in the Command Line Tools." >&2
        echo "Install Xcode, accept its licence, then run:" >&2
        echo "  sudo xcode-select -s /Applications/Xcode.app" >&2
        exit 1
    fi
    export SDKROOT="$sdk"
fi
