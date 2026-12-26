#!/usr/bin/env bash
# One-shot quality gate: lint, format check, GUT tests, headless editor open,
# the world statistics budget gate and the headless world checks.
# Usage: tools/check.sh   (GODOT=/path/to/godot overrides the binary)
set -euo pipefail
GODOT="${GODOT:-godot}"
export PATH="$HOME/.local/bin:$PATH"
gdlint scripts test tools
gdformat --check scripts test tools
# Bake first: the GUT suite has a baked-world test and the start gate needs it.
"$GODOT" --headless --path . tools/bake_world.tscn -- --verify
"$GODOT" --headless --path . -s addons/gut/gut_cmdln.gd -gexit
"$GODOT" --headless --path . --editor --quit
# Baked cold start target (3 s on this VM).
"$GODOT" --headless --path . tools/baked_start.tscn
# Phone budget gate at LOW quality: average of 3 runs, +20 % window.
"$GODOT" --headless --path . tools/world_stats.tscn -- --check
"$GODOT" --headless --path . tools/world_checks.tscn
# Every texture import must keep its PBR flags, or a set loses its normals.
"$GODOT" --headless --path . -s tools/texture_audit.gd
# Roofs must be there and must face up, or a top-down camera sees an open box.
"$GODOT" --headless --path . tools/roof_check.tscn
echo "check.sh: all steps passed"
