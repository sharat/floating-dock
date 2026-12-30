#!/bin/zsh
# Builds Floating Dock on this Mac and installs it.
#
#   ./install.sh              installs to /Applications (or ~/Applications if that isn't writable)
#   ./install.sh some/folder  installs there instead
#
# Run it again to update. Your settings are kept.
set -euo pipefail
cd "${0:A:h}"

fail() { print -u2 -- "$1"; exit 1; }

[[ "$(uname -m)" == arm64 ]] || fail "Floating Dock needs a Mac with Apple silicon."
autoload -Uz is-at-least
is-at-least 27 "$(sw_vers -productVersion)" || fail "Floating Dock needs macOS 27 or later. This Mac has $(sw_vers -productVersion)."
# The command line tools alone can't build SwiftUI apps.
if [[ -z "${DEVELOPER_DIR:-}" && "$(xcode-select -p 2>/dev/null)" != *.app/* && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
[[ "${DEVELOPER_DIR:-$(xcode-select -p 2>/dev/null)}" == *.app/* ]] || fail "Building needs Xcode 27.3 or later, not only the command line tools. Install it from the App Store, open it once, then run this again."
swift_version="$(xcrun swift --version 2>/dev/null | sed -nE 's/.*Swift version ([0-9.]+).*/\1/p' | head -1)"
is-at-least 6.4 "${swift_version:-0}" || fail "Building needs Xcode 27.3 or later. Install it from the App Store, open it once, then run this again."

if [[ -n "${1:-}" ]]; then folder="${1:A}"
elif [[ -w /Applications ]]; then folder=/Applications
else folder="$HOME/Applications"
fi
app="$folder/Floating Dock.app"
bundle_id="$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)"

# Never replace something that only shares the name.
if [[ -e "$app" ]]; then
  found="$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null || true)"
  [[ "$found" == "$bundle_id" ]] || fail "\"$app\" is a different app, so it was left alone. Move it, or choose another folder."
fi

./scripts/build-app.sh

mkdir -p "$folder"
staging="$(mktemp -d "$folder/.floating-dock.XXXXXX")"
trap 'rm -rf "$staging"' EXIT
ditto "build/Floating Dock.app" "$staging/new.app"

if pkill -x FloatingDock; then
  while pgrep -x FloatingDock >/dev/null; do sleep 0.1; done
fi
[[ ! -e "$app" ]] || mv "$app" "$staging/old.app"
mv "$staging/new.app" "$app"
open "$app"
print -- "Installed and opened $app"
print -r -- 'Press Command-Shift-\ to search.'
