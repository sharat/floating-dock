#!/bin/zsh
# Builds the app and packs it for download, into dist/. Set VERSION as for build-app.sh.
set -euo pipefail
cd "${0:A:h}/.."
./scripts/build-app.sh
app="build/Floating Dock.app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
name="Floating-Dock-$version-arm64"

rm -rf dist
mkdir -p dist
ditto -c -k --keepParent "$app" "dist/$name.zip"

staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
ditto "$app" "$staging/Floating Dock.app"
ln -s /Applications "$staging/Applications"
hdiutil create -quiet -volname "Floating Dock" -srcfolder "$staging" -format UDZO "dist/$name.dmg"

(cd dist && shasum -a 256 "$name.zip" "$name.dmg" > SHA256SUMS.txt)
ls -lh dist
