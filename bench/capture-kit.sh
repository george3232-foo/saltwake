#!/usr/bin/env bash
# Save 4K frames without changing the normal play window or player preferences.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C.UTF-8
out=${1:?Pass a new output directory}
mkdir -p "$out"
out=$(realpath "$out")
if [[ -e "$out/squad0.png" || -e "$out/portrait.txt" ]]; then echo 'Use a fresh capture directory.' >&2; exit 1; fi
stage=$(mktemp -d "$out/.export.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
cp dist/{Play.sh,Saltwake.pck,Saltwake.x86_64} "$stage/"
printf '[display]\nwindow/size/window_width_override=3840\nwindow/size/window_height_override=2160\n' > "$stage/override.cfg"
xvfb-run -a -s '-screen 0 3840x2160x24 -nolisten tcp' "$stage/Play.sh" \
    --resolution 3840x2160 --fullscreen --audio-driver Dummy --disable-vsync \
    --fixed-fps 30 --quit-after 160 -- --replay --portrait --out="$out" > "$out/portrait.txt" 2>&1
grep 'PORTRAIT ' "$out/portrait.txt"
test "$(grep -c 'PORTRAIT .* (3840, 2160) OK' "$out/portrait.txt")" = 10
