#!/usr/bin/env bash
# Frame sequence of one controller drive, on a machine with no GPU, like
# tools/audit_shots.sh.
#
# Usage:
#   tools/drive_shots.sh --out=docs/audit/drive
set -euo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
source tools/softgfx.sh

GODOT="${GODOT:-$HOME/tools/Godot_v4.7.2-stable_linux.x86_64}"

if ! pgrep -f "Xvfb ${DISPLAY}" >/dev/null 2>&1; then
	tools/softgfx.sh --start
fi

timeout "${DRIVE_SHOT_TIMEOUT:-600}" "$GODOT" --path . --resolution 960x540 \
	--position 0,0 tools/drive_shots.tscn -- "$@"
