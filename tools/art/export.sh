#!/usr/bin/env bash
# Exports every art/*.aseprite to assets/sprites/<name>.png (horizontal strip) + <name>.json
# (frame rects, durations, tags). Run after editing sprites in Aseprite.
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p assets/sprites
for f in art/*.aseprite; do
  n=$(basename "$f" .aseprite)
  aseprite -b "$f" --sheet "assets/sprites/$n.png" --sheet-type horizontal \
    --data "assets/sprites/$n.json" --format json-array --list-tags >/dev/null
  echo "exported $n"
done
