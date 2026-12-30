#!/bin/zsh
# Builds "build/Floating Dock.app".
#
# VERSION            version to stamp on the app (default: the one in Info.plist)
# CODESIGN_IDENTITY  a "Developer ID Application" identity; without it the app is signed ad hoc
set -euo pipefail
cd "${0:A:h}/.."
app="build/Floating Dock.app"
identity="${CODESIGN_IDENTITY:--}"

swift build -c release --arch arm64
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --arch arm64 --show-bin-path)/FloatingDock" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
if [[ -n "${VERSION:-}" ]]; then
  plutil -replace CFBundleShortVersionString -string "$VERSION" "$app/Contents/Info.plist"
  plutil -replace CFBundleVersion -string "$VERSION" "$app/Contents/Info.plist"
fi

signing=(--force --options runtime --entitlements Resources/FloatingDock.entitlements --sign "$identity")
[[ "$identity" == "-" ]] || signing+=(--timestamp)
codesign "${signing[@]}" "$app"
codesign --verify --strict "$app"
echo "Built $app"
