#!/usr/bin/env bash
# Run in a graphical session on AC power. Every run closes its own window.
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-qa/native}
mkdir -p "$out"
measure() {
    local name=$1
    shift
    mkdir -p "$out/$name"
    nvidia-smi --query-gpu=timestamp,temperature.gpu,power.draw,memory.used,utilization.gpu --format=csv -l 2 >"$out/$name/device.csv" &
    local logger=$!
    trap 'kill "$logger" 2>/dev/null || true' EXIT
    local status=0
    python3 bench/run-native.py "$out/$name" "$@" || status=$?
    kill "$logger" 2>/dev/null || true
    wait "$logger" 2>/dev/null || true
    trap - EXIT
    return "$status"
}
measure verify --mode verify
measure replay --mode replay --fresh --vsync
for i in 1 2 3; do
    measure "trace$i" --mode trace --duration 90
done