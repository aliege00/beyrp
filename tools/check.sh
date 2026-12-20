#!/usr/bin/env bash
# One-shot quality gate: lint, format check, GUT tests, headless editor open.
# Usage: tools/check.sh   (GODOT=/path/to/godot overrides the binary)
set -euo pipefail
GODOT="${GODOT:-godot}"
export PATH="$HOME/.local/bin:$PATH"
gdlint scripts test
gdformat --check scripts test
"$GODOT" --headless --path . -s addons/gut/gut_cmdln.gd -gexit
"$GODOT" --headless --path . --editor --quit
echo "check.sh: all steps passed"
