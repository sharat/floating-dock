#!/bin/zsh
# Builds the app and packs it for download, into dist/.
#
# Takes VERSION and CODESIGN_IDENTITY like build-app.sh. With NOTARY_KEY_PATH, NOTARY_KEY_ID and
# NOTARY_ISSUER_ID as well, it has Apple notarise the result. See docs/signing.md.
set -euo pipefail
cd "${0:A:h}/.."

notarise() { # file to send, then the thing to attach Apple's ticket to
  [[ -n "${NOTARY_KEY_PATH:-}" ]] || return 0
  xcrun notarytool submit "$1" --wait \
    --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID"
  xcrun stapler staple "$2" # Fails if Apple turned it down.
}

./scripts/build-app.sh
app="build/Floating Dock.app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
name="Floating-Dock-$version-arm64"
[[ -n "${CODESIGN_IDENTITY:-}" ]] || name+="-unsigned" # Ad hoc only, so macOS will block the first launch.
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT

ditto -c -k --keepParent "$app" "$staging/app.zip"
notarise "$staging/app.zip" "$app"

rm -rf dist
mkdir -p dist "$staging/disk"
ditto -c -k --keepParent "$app" "dist/$name.zip"
ditto "$app" "$staging/disk/Floating Dock.app"
ln -s /Applications "$staging/disk/Applications"
hdiutil create -quiet -volname "Floating Dock" -srcfolder "$staging/disk" -format UDZO "dist/$name.dmg"
[[ -z "${CODESIGN_IDENTITY:-}" ]] || codesign --sign "$CODESIGN_IDENTITY" --timestamp "dist/$name.dmg"
notarise "dist/$name.dmg" "dist/$name.dmg"

(cd dist && shasum -a 256 "$name.zip" "$name.dmg" > SHA256SUMS.txt)
ls -lh dist
