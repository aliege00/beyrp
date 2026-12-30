#!/usr/bin/env bash
# The garment x body grid on a machine with no GPU, like tools/shot.sh.
#
# Usage:
#   tools/char_grid.sh --out=docs/audit/after
set -euo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
source tools/softgfx.sh

GODOT="${GODOT:-$HOME/tools/Godot_v4.7.2-stable_linux.x86_64}"

if ! pgrep -f "Xvfb ${DISPLAY}" >/dev/null 2>&1; then
	tools/softgfx.sh --start
fi

timeout "${CHAR_GRID_TIMEOUT:-540}" "$GODOT" --path . --resolution 640x480 \
	--position 0,0 tools/char_grid.tscn -- "$@"
