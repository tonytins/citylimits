#!/usr/bin/env bash
# Draws the game's icons from icon.svg: the logo the game and the AppImage show, icon.ico, and
# icon.icns. Run it after changing icon.svg, and commit what it writes.
# Needs macOS for iconutil, with librsvg and ImageMagick from Homebrew.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for tool in rsvg-convert magick iconutil; do
    command -v "$tool" >/dev/null || { echo "icons.sh: $tool is missing" >&2; exit 1; }
done
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

draw() { rsvg-convert --width "$2" --height "$2" "$1" --output "$3"; }

draw "$ROOT/icon.svg" 170 "$WORK/logo.png"

for size in 16 24 32 48 256; do draw "$ROOT/icon.svg" "$size" "$WORK/ico-$size.png"; done
magick "$WORK"/ico-{16,24,32,48,256}.png "$WORK/icon.ico"

# The Mac's has rounded corners.
cp "$ROOT/icon.svg" "$WORK/icon.svg"
cat > "$WORK/rounded.svg" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" width="170" height="170" viewBox="0 0 170 170">
  <clipPath id="corners"><rect width="170" height="170" rx="26.5"/></clipPath>
  <image href="icon.svg" width="170" height="170" clip-path="url(#corners)"/>
</svg>
SVG
mkdir "$WORK/icon.iconset"
for size in 16 32 128 256 512; do
    draw "$WORK/rounded.svg" "$size" "$WORK/icon.iconset/icon_${size}x${size}.png"
    draw "$WORK/rounded.svg" "$((size * 2))" "$WORK/icon.iconset/icon_${size}x${size}@2x.png"
done
iconutil --convert icns "$WORK/icon.iconset" --output "$WORK/icon.icns"

# Only once all of them are drawn.
cp "$WORK/logo.png" "$ROOT/citylimits-client/Sources/CityLimits/Resources/Assets/logo.png"
cp "$WORK/icon.ico" "$WORK/icon.icns" "$ROOT/"
