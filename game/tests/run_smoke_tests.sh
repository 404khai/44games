#!/usr/bin/env bash
# CI-style check: import, open the project in the editor, then run the smoke + controller suite.
# Fails on any ERROR / WARNING line from Godot or on a failed check.
set -uo pipefail
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.."
LOG_DIR="${TMPDIR:-/tmp}/drop-smoke"
mkdir -p "$LOG_DIR"
status=0

# The import pass is ungated: on a cold cache Godot loads the project theme before its fonts have
# finished importing, which logs errors that are gone on the next run. The smoke step gated below
# reloads every resource and fails on any remaining error, so it is the real proof the cache is
# complete.
step() {
	local name="$1"; gate="${2:-gate}"; shift; shift
	echo "== $name"
	"$GODOT" --headless --path . "$@" >"$LOG_DIR/$name.log" 2>&1
	local code=$?
	if [ $code -ne 0 ]; then
		echo "   exit code $code"; status=1
	fi
	if [ "$gate" = "gate" ] && grep -E "^(ERROR|WARNING|SCRIPT ERROR|USER ERROR|USER WARNING)" "$LOG_DIR/$name.log" >/dev/null; then
		grep -E -A2 "^(ERROR|WARNING|SCRIPT ERROR|USER ERROR|USER WARNING)" "$LOG_DIR/$name.log" | head -40
		status=1
	fi
}

step import no-gate --import
step editor gate --editor --quit
step smoke gate res://tests/smoke_test.tscn
step levels gate res://levels/tests/level_smoke.tscn
grep -E "^  (pass|FAIL)|^checks:|^SMOKE" "$LOG_DIR/smoke.log"
grep -E "^  FAIL|^checks:|^LEVEL SMOKE" "$LOG_DIR/levels.log"
step mission gate res://tests/mission_test.tscn
grep -E "^  (pass|FAIL)|^checks:|^MISSION" "$LOG_DIR/mission.log"
[ $status -eq 0 ] && echo "ALL GREEN" || echo "FAILED (logs in $LOG_DIR)"
exit $status
