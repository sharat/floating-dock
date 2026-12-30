#!/bin/zsh
# Re-renders the logo and app icon. Needs Blender 5.
# The other pictures are screenshots of the real app, taken by hand.
set -euo pipefail
cd "${0:A:h}/.."
blender --background --factory-startup --python-exit-code 1 --python assets/blender/render.py -- assets/logo.png 1024
swift scripts/make-icon.swift assets/logo.png Resources/AppIcon.icns
