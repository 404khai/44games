#!/usr/bin/env bash
# Killshot's animation contract: the exported clip set, in-place / 30 fps guarantees, the
# AnimationTree controller mapping, the hand-grip sockets and the weapon slot's magazine.
# Kept separate from run_smoke_tests.sh (CAPY-5's harness) by design: add
#   step killshot res://tests/killshot_test.tscn
# there to fold it into the main suite.
set -uo pipefail
GODOT="${GODOT:-$(command -v godot || echo /Applications/Godot.app/Contents/MacOS/Godot)}"
cd "$(dirname "$0")/.."
LOG_DIR="${TMPDIR:-/tmp}/drop-killshot"
mkdir -p "$LOG_DIR"
"$GODOT" --headless --path . res://tests/killshot_test.tscn >"$LOG_DIR/killshot.log" 2>&1
code=$?
grep -E "^  (pass|FAIL)|^checks:|^SMOKE" "$LOG_DIR/killshot.log"
[ $code -eq 0 ] && echo "KILLSHOT GREEN" || echo "KILLSHOT FAILED (log $LOG_DIR/killshot.log)"
exit $code
