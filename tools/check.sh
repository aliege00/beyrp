#!/usr/bin/env bash
# One-shot quality gate: lint, format check, GUT tests, headless editor open,
# the world statistics budget gate and the headless world checks.
# Usage: tools/check.sh   (GODOT=/path/to/godot overrides the binary)
set -euo pipefail
GODOT="${GODOT:-godot}"
export PATH="$HOME/.local/bin:$PATH"
gdlint scripts test tools
gdformat --check scripts test tools
"$GODOT" --headless --path . -s addons/gut/gut_cmdln.gd -gexit
"$GODOT" --headless --path . --editor --quit
# Phone budget gate at LOW quality, then the floor, mesh and material checks.
"$GODOT" --headless --path . tools/world_stats.tscn -- --check
"$GODOT" --headless --path . tools/world_checks.tscn
echo "check.sh: all steps passed"
