#!/bin/bash
# Draws the README's pictures into docs/ from scripts/readme-art/art.html. Needs Google Chrome, and the
# network to fetch the Nunito font.
set -euo pipefail
cd "$(dirname "$0")/.."
chrome="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
page="file://$PWD/scripts/readme-art/art.html"

shot() { # name height
  "$chrome" --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=2 \
    --default-background-color=00000000 --virtual-time-budget=8000 --window-size="1280,$2" \
    --screenshot="$PWD/docs/$1.png" "$page#$1" >/dev/null 2>&1
  echo "docs/$1.png"
}

shot hero 640
shot bricks 330
shot powerups 330
shot palette 286
