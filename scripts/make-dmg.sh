#!/bin/zsh
# Builds Pulse and packs it into dist/Pulse-<version>.dmg, ready to drag into Applications.
set -euo pipefail
cd "${0:A:h}/.."

xcodebuild -project Pulse.xcodeproj -scheme Pulse -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath build -quiet build
app=build/Build/Products/Release/Pulse.app
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto "$app" "$staging/Pulse.app"
ln -s /Applications "$staging/Applications"

mkdir -p dist
image="dist/Pulse-$version.dmg"
hdiutil create -volname "Pulse" -srcfolder "$staging" -format UDZO -ov -quiet "$image"
hdiutil verify -quiet "$image"
echo "Created $image ($(du -h "$image" | cut -f1 | tr -d ' '), $(lipo -archs "$app/Contents/MacOS/Pulse"))"
