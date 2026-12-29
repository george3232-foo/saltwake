#!/usr/bin/env bash
# Build without modifying the player's settings or starting the game.
set -eo pipefail
cd "$(dirname "$0")"
if [[ -f "$HOME/gamedev-toolkit/env.sh" ]]; then source "$HOME/gamedev-toolkit/env.sh" >/dev/null; fi
set -u
export LC_ALL=C.UTF-8
mkdir -p dist
if ! godot --version | grep -q '^4\.7\.2'; then echo 'Use Godot 4.7.2 stable with the matching Linux templates.' >&2; exit 1; fi
cp mission.json game/sim/mission.json
godot --headless --path game --import
godot --headless --path game --export-release Linux "$PWD/dist/Saltwake.x86_64"
test -s dist/Saltwake.x86_64 && test -s dist/Saltwake.pck
install -m 755 native-launch.sh dist/Play.sh
cp game/credits.txt game/ui/*.LICENSE.txt dist/
for f in art/ENGINE*.txt PLAY.txt; do if [[ -s "$f" ]]; then cp "$f" dist/; fi; done
