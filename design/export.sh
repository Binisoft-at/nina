#!/usr/bin/env bash
# Regenerates the NinaMark image set from design/mark.svg (the round-6 glyph on transparent).
# The app icons (App and Watch AppIcon sets) are NOT generated any more: since 1.7.0 they are the
# original render from the Unison App Icons package (Nina, the buddy), used as delivered – see
# design/README.md. The SVG icons in this folder are kept for reference only.
# Usage (from the repo root):  bash design/export.sh
# Needs node with Playwright (headless Chromium) and ImageMagick (magick or convert).
set -euo pipefail

DESIGN="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$DESIGN")"
MARK="$ROOT/App/Resources/Assets.xcassets/NinaMark.imageset"
IM="$(command -v magick || command -v convert || true)"
[ -n "$IM" ] || { echo "ImageMagick (magick or convert) is required" >&2; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 1. The mark -> PNG with headless Chromium.
node "$DESIGN/render.js" \
  "$DESIGN/mark.svg" "$TMP/mark-120.png" 120 \
  "$DESIGN/mark.svg" "$TMP/mark-240.png" 240 \
  "$DESIGN/mark.svg" "$TMP/mark-360.png" 360

# 2. In-app mark (transparent): 120 / 240 / 360 px for @1x / @2x / @3x.
mkdir -p "$MARK"
"$IM" "$TMP/mark-120.png" -strip "PNG32:$MARK/NinaMark.png"
"$IM" "$TMP/mark-240.png" -strip "PNG32:$MARK/NinaMark@2x.png"
"$IM" "$TMP/mark-360.png" -strip "PNG32:$MARK/NinaMark@3x.png"

echo "mark exported (app icons come from the Unison package, see design/README.md)"
