#!/usr/bin/env bash
# Native release, 60 Hz fixed simulation time, private X11 and original audio.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C.UTF-8
out=${1:-recordings/Saltwake-0.6.0-Crosswind.mp4}
mkdir -p "$(dirname "$out")"
out=$(realpath -m "$out")
if [[ -e "$out" ]]; then echo "Choose an unused path: $out" >&2; exit 1; fi
stage=$(mktemp -d "$(dirname "$out")/.crosswind.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
cp dist/{Play.sh,Saltwake.pck,Saltwake.x86_64} "$stage/"
printf '[display]\nwindow/size/window_width_override=1920\nwindow/size/window_height_override=1080\n' > "$stage/override.cfg"
export XDG_DATA_HOME="$stage/userdata" XDG_CACHE_HOME="$stage/cache"
xvfb-run -a -s '-screen 0 1920x1080x24 -nolisten tcp' "$stage/Play.sh" \
    --resolution 1920x1080 --fullscreen --disable-vsync --write-movie "$stage/live.avi" \
    --fixed-fps 60 --quit-after 1540 -- --replay --day-film --out="$stage" > "$stage/film.log" 2>&1 || { tail -25 "$stage/film.log"; exit 1; }
grep -E 'STANCE |PANEL |FIRE |IMPACT |END sampling' "$stage/film.log"
if grep -Eq 'ERROR:|FAILED|leaked' "$stage/film.log"; then tail -25 "$stage/film.log"; exit 1; fi
grep -q 'END sampling=false frames=183 valid=true' "$stage/film.log"
python3 bench/edit-daylight.py "$stage" "$out"
if [[ -n ${SW_RECORD_LOGS:-} ]]; then
    mkdir -p "$SW_RECORD_LOGS"
    sed "s|$stage|[staging]|g" "$stage/film.log" > "$SW_RECORD_LOGS/movie.txt"
    cp "$stage/motion.json" "$SW_RECORD_LOGS/fall.json"
    (cd "$stage" && sha256sum Saltwake.pck) > "$SW_RECORD_LOGS/film-pck.sha256"
fi
