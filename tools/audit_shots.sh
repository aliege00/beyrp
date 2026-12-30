#!/usr/bin/env bash
# Named audit pictures on a machine with no GPU, like tools/shot.sh.
#
# Usage:
#   tools/audit_shots.sh --out=docs/audit/before --set=all
#   tools/audit_shots.sh --out=docs/audit/after --set=world
set -euo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
source tools/softgfx.sh

GODOT="${GODOT:-$HOME/tools/Godot_v4.7.2-stable_linux.x86_64}"

if ! pgrep -f "Xvfb ${DISPLAY}" >/dev/null 2>&1; then
	tools/softgfx.sh --start
fi

timeout "${AUDIT_SHOT_TIMEOUT:-540}" "$GODOT" --path . --resolution 1280x720 \
	--position 0,0 tools/audit_shots.tscn -- "$@"
