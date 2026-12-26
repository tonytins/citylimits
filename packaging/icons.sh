#!/usr/bin/env bash
# Draws the game's icons from icon.svg, and icon-small.svg at 24 pixels and under: icon.png
# for the AppImage, icon.ico, and icon.icns. The tower on its own, for the main menu, comes
# from icon.svg too, and FNN's helicopter from docs/design/fnn-helicopter.svg. Run it after changing any of them, and commit what it writes.
# Needs macOS for iconutil, with librsvg and ImageMagick from Homebrew.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for tool in rsvg-convert magick iconutil; do
    command -v "$tool" >/dev/null || { echo "icons.sh: $tool is missing" >&2; exit 1; }
done
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

draw() { rsvg-convert --width "$2" --height "$2" "$1" --output "$3"; }

# The drawing for a size: "" or "-small", as their files end.
drawing() { if (( $1 <= 24 )); then echo "-small"; fi; }

draw "$ROOT/icon.svg" 256 "$WORK/icon.png"
# Tall enough for the menu on a 4K screen, and cut out of the sky and the skyline.
rsvg-convert --export-id tower --height 2000 --keep-aspect-ratio "$ROOT/icon.svg" --output "$WORK/tower.png"
rsvg-convert --width 880 --keep-aspect-ratio "$ROOT/docs/design/fnn-helicopter.svg" --output "$WORK/fnn-helicopter.png"

for size in 16 24 32 48 256; do draw "$ROOT/icon$(drawing "$size").svg" "$size" "$WORK/ico-$size.png"; done
magick "$WORK"/ico-{16,24,32,48,256}.png "$WORK/icon.ico"

# The Mac's has rounded corners.
for which in "" -small; do
    cp "$ROOT/icon$which.svg" "$WORK/icon$which.svg"
    cat > "$WORK/rounded$which.svg" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" width="170" height="170" viewBox="0 0 170 170">
  <clipPath id="corners"><rect width="170" height="170" rx="26.5"/></clipPath>
  <image href="icon$which.svg" width="170" height="170" clip-path="url(#corners)"/>
</svg>
SVG
done
mkdir "$WORK/icon.iconset"
for size in 16 32 128 256 512; do
    draw "$WORK/rounded$(drawing "$size").svg" "$size" "$WORK/icon.iconset/icon_${size}x${size}.png"
    draw "$WORK/rounded.svg" "$((size * 2))" "$WORK/icon.iconset/icon_${size}x${size}@2x.png"
done
iconutil --convert icns "$WORK/icon.iconset" --output "$WORK/icon.icns"

# Only once all of them are drawn.
cp "$WORK/tower.png" "$WORK/fnn-helicopter.png" "$ROOT/src/citylimits-client/Sources/CityLimits/Resources/Assets/"
cp "$WORK/icon.png" "$WORK/icon.ico" "$WORK/icon.icns" "$ROOT/"
