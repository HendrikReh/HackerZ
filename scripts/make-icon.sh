#!/bin/bash
# Draws the app icon with Blender and packs it as Branding/HackerZ.icns.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
"${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}" -b --factory-startup --python-exit-code 1 \
  -P blender/create_icon.py -- "$work/icon.png" > /dev/null
mkdir "$work/HackerZ.iconset" 
for size in 16 32 128 256 512; do
  sips -z $size $size "$work/icon.png" --out "$work/HackerZ.iconset/icon_${size}x${size}.png" > /dev/null
  sips -z $((size * 2)) $((size * 2)) "$work/icon.png" --out "$work/HackerZ.iconset/icon_${size}x${size}@2x.png" > /dev/null
done
mkdir -p Branding
iconutil -c icns "$work/HackerZ.iconset" -o Branding/HackerZ.icns
