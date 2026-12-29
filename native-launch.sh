#!/bin/sh
# Per-application offload. No system graphics settings are changed.
set -eu
cd "$(dirname "$0")"
export LC_ALL=C.UTF-8
if command -v prime-run >/dev/null 2>&1; then
    exec prime-run ./Saltwake.x86_64 --rendering-method forward_plus --rendering-driver vulkan "$@"
fi
export __NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only
exec ./Saltwake.x86_64 --rendering-method forward_plus --rendering-driver vulkan "$@"
