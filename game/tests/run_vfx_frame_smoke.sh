#!/usr/bin/env bash
# The rendered emissive gate: what an effect does to a frame, measured off pixels.
#
#   game/tests/run_vfx_frame_smoke.sh                 # 320x180, needs a renderer
#   RESOLUTION=480x270 game/tests/run_vfx_frame_smoke.sh
#
# `tests/lighting_smoke.tscn` proves the authored numbers sit under their caps, and that is all it
# can prove: the muzzle flash's brightness lives in shader `intensity` uniforms the scan cannot see,
# and the part of a flash that hurts -- how much of the frame it clips or floods -- is a property of
# the rendered frame. So this runs `tools/vfx_frame_audit.tscn`, which plays every effect at the
# reference 60 fps in a dark room, a lit room and a night exterior, and fails on any frame that
# clips white, reaches peak, lifts the room's shadows, or holds the frame above its brightness band
# for longer than a flash lasts (docs/style-guide.md §3.5).
#
# On a machine with no display it reports SKIP (exit 2 counted as skipped, exit 0 overall) instead of
# failing, so the suite says out loud that the frames were not measured here. On Linux without a
# display the script brings up Xvfb first, which is how the crew's cloud machines run it.
set -uo pipefail
GODOT="${GODOT:-$(command -v godot || echo /Applications/Godot.app/Contents/MacOS/Godot)}"
cd "$(dirname "$0")/.."
LOG_DIR="${TMPDIR:-/tmp}/drop-smoke"
mkdir -p "$LOG_DIR"
RESOLUTION="${RESOLUTION:-320x180}"
status=0

if [ "$(uname)" != "Darwin" ] && [ -z "${DISPLAY:-}" ] && command -v Xvfb >/dev/null; then
	Xvfb :98 -screen 0 1280x720x24 -nolisten tcp >/tmp/vfx-frame-xvfb.log 2>&1 &
	xvfb_pid=$!
	sleep 2
	export DISPLAY=:98
fi
if [ "$(uname)" != "Darwin" ] && [ -z "${DISPLAY:-}" ]; then
	echo "== vfx frame: SKIPPED (no display and no Xvfb)"
	echo "VFX FRAME SMOKE SKIPPED"
	exit 0
fi
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp/xdg}"

echo "== vfx frame ($RESOLUTION)"
log="$LOG_DIR/vfx_frame.log"
"$GODOT" --path . --resolution "$RESOLUTION" --fixed-fps 60 res://tools/vfx_frame_audit.tscn \
	>"$log" 2>&1
code=$?
grep -E "^VFX FRAME AUDIT|CLIP|PEAK|SHADOW|BAND" "$log"
if [ $code -eq 2 ]; then
	echo "   not measured on this machine (headless)"
elif [ $code -ne 0 ]; then
	status=1
fi
[ -n "${xvfb_pid:-}" ] && kill "$xvfb_pid" 2>/dev/null
[ $status -eq 0 ] && echo "VFX FRAME SMOKE GREEN" || echo "VFX FRAME SMOKE FAILED (log in $log)"
exit $status
