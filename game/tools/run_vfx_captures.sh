#!/usr/bin/env bash
# Renders the VFX proof set: every effect in the showcase, in each of the three rigs, then the
# frame-timing battery. Low resolution and short, because a software Vulkan device on the crew's
# cloud machines renders at about one frame a second and every Godot launch costs half a minute.
#
#   game/tools/run_vfx_captures.sh [out_dir] [frames_per_shot]
#
# Writes <out_dir>/<rig>/<shot>/*.png and <out_dir>/timing/<effect>/{f*.png,timing.txt}.
# Build the contact sheets with art/scripts/vfx_contact_sheet.py <out_dir>.
set -uo pipefail
GODOT="${GODOT:-$(command -v godot)}"
cd "$(dirname "$0")/.."
# Paths are resolved from the repository root, not from game/.
REPO="$(cd .. && pwd)"
OUT="${1:-$REPO/renders/CAPY-56}"
case "$OUT" in /*) ;; *) OUT="$REPO/$OUT" ;; esac
FRAMES="${2:-2}"
RES="${RES:-320x180}"

if [ -z "${DISPLAY:-}" ] && command -v Xvfb >/dev/null; then
	Xvfb :99 -screen 0 1280x720x24 -nolisten tcp >/tmp/vfx-xvfb.log 2>&1 &
	sleep 2
	export DISPLAY=:99
fi

echo "== showcase: 18 effects x dark / fog / far at $RES, $FRAMES frames each"
"$GODOT" --path . --audio-driver Dummy --resolution "$RES" --fixed-fps 60 \
	res://tools/vfx_shot_capture.tscn -- shots=all rigs=dark,fog,far frames="$FRAMES" out="$OUT" \
	2>&1 | grep -E "^dark/|^fog/|^far/" | tail -54

echo "== timing battery"
for effect in muzzle_rifle muzzle_pistol impact_metal impact_glass clash tracer; do
	"$GODOT" --path . --audio-driver Dummy --resolution "$RES" --fixed-fps 60 \
		res://tools/vfx_timing_capture.tscn -- effect="$effect" frames=24 \
		out="$OUT/timing/$effect" pics=1 verbose=1 >/tmp/vfx-timing.log 2>&1
	grep -h "VFX TIMING" /tmp/vfx-timing.log | tail -1
done
# The blast needs a long window: its smoke column is the last thing on screen.
"$GODOT" --path . --audio-driver Dummy --resolution "$RES" --fixed-fps 60 \
	res://tools/vfx_timing_capture.tscn -- effect=blast frames=56 out="$OUT/timing/blast" pics=1 \
	verbose=1 >/tmp/vfx-timing.log 2>&1
grep -h "VFX TIMING" /tmp/vfx-timing.log | tail -1
echo "captures written to $OUT"
