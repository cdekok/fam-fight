#!/bin/sh
# Makes the app icons in assets/ui/icon/ from tools/art/icon.svg. Needs rsvg-convert, ImageMagick and
# (for the .icns) macOS. Run it after changing the SVG, then open the project once to import.
set -e
cd "$(dirname "$0")/../.."
svg=tools/art/icon.svg
out=assets/ui/icon
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$out" "$tmp/icon.iconset"

# The project icon: game window, browser tab, Steam Deck.
rsvg-convert -w 512 -h 512 "$svg" -o "$out/icon.png"

# Windows: every size drawn on its own, so the small ones stay sharp.
for s in 16 24 32 48 64 128 256; do rsvg-convert -w $s -h $s "$svg" -o "$tmp/$s.png"; done
magick "$tmp/16.png" "$tmp/24.png" "$tmp/32.png" "$tmp/48.png" "$tmp/64.png" "$tmp/128.png" "$tmp/256.png" "$out/icon.ico"

# macOS: Apple's icon grid leaves an empty margin around the tile (824 of 1024).
mac() { # <pixels> <name>
	inner=$(($1 * 824 / 1024 / 2 * 2))
	rsvg-convert -w $inner -h $inner "$svg" -o "$tmp/inner.png"
	magick "$tmp/inner.png" -background none -gravity center -extent "$1x$1" "PNG32:$tmp/icon.iconset/icon_$2.png"
}
for s in 16 32 128 256 512; do
	mac $s "${s}x${s}"
	mac $((s * 2)) "${s}x${s}@2x"
done
iconutil -c icns "$tmp/icon.iconset" -o "$out/icon.icns"
