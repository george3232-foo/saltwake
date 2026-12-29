#!/usr/bin/env bash
# Reproduce only the Saltwake Blender → Godot → native Linux pipeline check.
set -eo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
if [[ -r "$HOME/gamedev-toolkit/env.sh" ]]; then
  source "$HOME/gamedev-toolkit/env.sh" >/dev/null
fi
set -u
export LC_ALL=C.UTF-8
command -v godot >/dev/null || { echo 'Requires Godot 4.7.2 and its Linux release template.' >&2; exit 1; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/saltwake-check.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/probe"
cp "$here/probe/"{project.godot,verify.gd,verify.tscn,calibration.glb,export_presets.cfg} "$tmp/probe/"
cd "$tmp"
godot --headless --path probe --import
godot --headless --path probe --export-release Linux "$tmp/check.x86_64"
if command -v prime-run >/dev/null; then
  prefix=(prime-run)
else
  prefix=(env __NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only)
fi
"${prefix[@]}" ./check.x86_64 --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy --verbose --quit-after 120 | tee run.log
grep -Fq 'SW_CHECK PASS=true' run.log