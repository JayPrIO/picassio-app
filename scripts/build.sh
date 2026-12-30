#!/bin/bash
# Builds build/Picassio.app. Optional settings, as environment variables:
#   CONFIG=debug            builds faster but runs slower
#   ARCHS="arm64 x86_64"    which Macs it runs on (default: this one)
#   VERSION, BUILD_NUMBER   what the About window shows (default: the VERSION file, 1)
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh

flags=(-c "${CONFIG:-release}")
for arch in ${ARCHS:-$(uname -m)}; do flags+=(--arch "$arch"); done
swift build "${flags[@]}" --product Picassio

app=build/Picassio.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build "${flags[@]}" --show-bin-path)/Picassio" "$app/Contents/MacOS/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/"
plutil -replace CFBundleShortVersionString -string "${VERSION:-$(<VERSION)}" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "${BUILD_NUMBER:-1}" "$app/Contents/Info.plist"
# "-" signs without a certificate, so macOS blocks downloaded copies until the
# person allows it in System Settings.
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$app"
echo "Built $app"
