#!/usr/bin/env bash
# One screenshot of a scene, on a machine with no GPU.
#
# Uses Mesa's lavapipe (CPU Vulkan) through tools/softgfx.sh and the real Mobile
# renderer, so the picture comes from the same shaders the phone runs, only
# slower. See tools/shot.gd for the options.
#
# Usage:
#   tools/shot.sh --scene=res://scenes/main.tscn --out=docs/screens/auto/main.png
set -euo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
source tools/softgfx.sh

GODOT="${GODOT:-$HOME/tools/Godot_v4.7.2-stable_linux.x86_64}"
OUT_ARG=""
for argument in "$@"; do
	case "$argument" in
	--out=*) OUT_ARG="${argument#--out=}" ;;
	esac
done
if [ -z "$OUT_ARG" ]; then
	echo "shot.sh: --out=<path> is required" >&2
	exit 2
fi
mkdir -p "$(dirname "$OUT_ARG")"

# Start the virtual display if it is not up yet.
if ! pgrep -f "Xvfb ${DISPLAY}" >/dev/null 2>&1; then
	tools/softgfx.sh --start
fi

# The software rasteriser is slow: give a still a real time budget.
timeout "${SHOT_TIMEOUT:-300}" "$GODOT" --path . --resolution 1280x720 \
	--position 0,0 tools/shot.tscn -- "$@"
