#!/usr/bin/env bash
# The landing readability gate: the headless rig checks, then the frame itself.
#
#   game/tests/run_landing_smoke.sh          # 960x540, needs a renderer
#   RESOLUTION=1280x720 game/tests/run_landing_smoke.sh
#
# The rig half (`landing_light_test`) runs headless and gates the build on its own. The frame half
# (`landing_readability`) renders the mission's first seconds and holds every frame to the stated
# floor; on a machine with no display it reports SKIP (exit 2) instead of failing, so the suite says
# out loud that the frame was not measured here. On Linux without a display the script brings up
# Xvfb first, which is how the crew's cloud machines run it.
set -uo pipefail
GODOT="${GODOT:-$(command -v godot || echo /Applications/Godot.app/Contents/MacOS/Godot)}"
cd "$(dirname "$0")/.."
LOG_DIR="${TMPDIR:-/tmp}/drop-smoke"
mkdir -p "$LOG_DIR"
RESOLUTION="${RESOLUTION:-960x540}"
status=0

echo "== landing rig (headless)"
"$GODOT" --headless --path . res://tests/landing_light_test.tscn \
	>"$LOG_DIR/landing_light.log" 2>&1 || status=1
grep -E "^  FAIL|^checks:|^LANDING LIGHT" "$LOG_DIR/landing_light.log"

if [ "$(uname)" != "Darwin" ] && [ -z "${DISPLAY:-}" ] && command -v Xvfb >/dev/null; then
	Xvfb :99 -screen 0 1280x720x24 -nolisten tcp >/tmp/landing-xvfb.log 2>&1 &
	xvfb_pid=$!
	sleep 2
	export DISPLAY=:99
fi
if [ "$(uname)" != "Darwin" ] && [ -z "${DISPLAY:-}" ]; then
	echo "== landing frame: SKIPPED (no display and no Xvfb)"
	[ $status -eq 0 ] && echo "LANDING SMOKE GREEN (rig only)" || echo "LANDING SMOKE FAILED"
	exit $status
fi

# Two windows, because the defect had two frames: the fall's touchdown (where the runner used to
# land inside the apron's footing) and the mission's first seconds at the apron (what control
# actually returns to).
for mode in dive ground; do
	echo "== landing frame, mode=$mode ($RESOLUTION)"
	log="$LOG_DIR/landing_readability_$mode.log"
	"$GODOT" --path . --resolution "$RESOLUTION" res://tests/landing_readability.tscn -- mode=$mode \
		>"$log" 2>&1
	code=$?
	# A software renderer that loses its display there will die before it measures anything: retry
	# once rather than report a failure that says nothing about the frame.
	if [ $code -ne 0 ] && ! grep -qa "landing readability:" "$log"; then
		sleep 2
		"$GODOT" --path . --resolution "$RESOLUTION" res://tests/landing_readability.tscn \
			-- mode=$mode >"$log" 2>&1
		code=$?
	fi
	grep -E "^  FAIL|^landing readability|^  blank|^LANDING READABILITY" "$log"
	if [ $code -eq 2 ]; then
		echo "   not measured on this machine (headless)"
	elif [ $code -ne 0 ]; then
		status=1
	fi
done
[ -n "${xvfb_pid:-}" ] && kill "$xvfb_pid" 2>/dev/null
[ $status -eq 0 ] && echo "LANDING SMOKE GREEN" || echo "LANDING SMOKE FAILED (logs in $LOG_DIR)"
exit $status
