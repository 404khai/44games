#!/usr/bin/env bash
# The weapon presentation contract: the intro's carry states hold their weapon for every runner, and
# aiming is a first-person sight picture whose sights land on the middle of the screen.
set -uo pipefail
GODOT="${GODOT:-$(command -v godot || echo /Applications/Godot.app/Contents/MacOS/Godot)}"
cd "$(dirname "$0")/.."
LOG_DIR="${TMPDIR:-/tmp}/drop-weapon"
mkdir -p "$LOG_DIR"
"$GODOT" --headless --path . res://tests/weapon_presentation_test.tscn >"$LOG_DIR/weapon.log" 2>&1
code=$?
grep -E "^  (pass|FAIL)|^checks:|^SMOKE" "$LOG_DIR/weapon.log"
[ $code -eq 0 ] && echo "WEAPON PRESENTATION GREEN" || echo "WEAPON PRESENTATION FAILED (log $LOG_DIR/weapon.log)"
exit $code
