#!/bin/zsh
# Re-renders the logo, app icon and GitHub preview image. Needs Blender 5.
set -euo pipefail
cd "${0:A:h}/.."
render() {
  blender --background --factory-startup --python-exit-code 1 --python assets/blender/render.py -- "$@"
}
render icon assets/logo.png 1024
render social assets/social-preview.png 1280
swift scripts/make-icon.swift assets/logo.png Resources/AppIcon.icns
