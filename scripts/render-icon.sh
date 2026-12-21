#!/bin/bash
# Claude Generated
# Render the app icon from docs/icon/harbour-sailorAI.svg to the installed
# PNG sizes (icons/<n>x<n>/harbour-sailorAI.png) and the 911 px master
# sailorAI.png in the repo root. Needs only rsvg-convert (librsvg); no network.
# Usage: scripts/render-icon.sh
set -euo pipefail

SRC="$(cd "$(dirname "$0")/.." && pwd)"
SVG="$SRC/docs/icon/harbour-sailorAI.svg"

command -v rsvg-convert >/dev/null || { echo "rsvg-convert fehlt (Manjaro: sudo pacman -S librsvg)" >&2; exit 1; }
[ -f "$SVG" ] || { echo "SVG fehlt: $SVG" >&2; exit 1; }

for n in 86 108 128 172; do
    mkdir -p "$SRC/icons/${n}x${n}"
    rsvg-convert -f png -w "$n" -h "$n" "$SVG" -o "$SRC/icons/${n}x${n}/harbour-sailorAI.png"
    echo "icons/${n}x${n}/harbour-sailorAI.png"
done

rsvg-convert -f png -w 911 -h 911 "$SVG" -o "$SRC/sailorAI.png"
echo "sailorAI.png (911 px master)"
