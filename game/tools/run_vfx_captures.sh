#!/usr/bin/env bash
# Renders the VFX proof set: every effect in the showcase, in each of the three rigs, plus the
# frame-timing battery. Low resolution and short, because a software Vulkan device on the crew's
# cloud machines renders at about one frame a second.
#
#   game/tools/run_vfx_captures.sh [out_dir] [frames]
#
# Writes <out_dir>/showcase/<rig>/<shot>/*.png and <out_dir>/timing/<effect>/ (frames + timing.txt).
# Assemble clips with ffmpeg from the PNG sequences; see reports/CAPY-56.md.
set -uo pipefail
GODOT="${GODOT:-$(command -v godot)}"
cd "$(dirname "$0")/.."
# Paths are resolved from the repository root, not from game/.
REPO="$(cd .. && pwd)"
OUT="${1:-$REPO/renders/CAPY-56}"
case "$OUT" in /*) ;; *) OUT="$REPO/$OUT" ;; esac
FRAMES="${2:-2}"
RES="${RES:-320x180}"
SHOTS="muzzle_pistol muzzle_rifle tracer impact_metal impact_concrete impact_glass impact_flesh impact_armor impact_foliage impact_dirt impact_puddle clash sword whiff blast dust slam splash"
RIGS="dark fog far"

if [ -z "${DISPLAY:-}" ] && command -v Xvfb >/dev/null; then
	Xvfb :99 -screen 0 1280x720x24 -nolisten tcp >/tmp/vfx-xvfb.log 2>&1 &
	sleep 2
	export DISPLAY=:99
fi

for rig in $RIGS; do
	for shot in $SHOTS; do
		# The blast and the sword need a longer window than a hit; everything else is short by
		# design (that is the point of the timing pass).
		len=$FRAMES
		case "$shot" in
			blast) len=$((FRAMES * 8)) ;;
			sword|whiff) len=$((FRAMES * 3)) ;;
			tracer) len=$((FRAMES * 2)) ;;
		esac
		dir="$OUT/showcase/$rig/$shot"
		mkdir -p "$dir"
		"$GODOT" --path . --audio-driver Dummy --resolution "$RES" --fixed-fps 60 \
			res://tools/vfx_shot_capture.tscn -- shot="$shot" rig="$rig" \
			frames="$len" out="$dir" >/tmp/vfx-capture.log 2>&1
		printf '%s/%s  %s frames\n' "$rig" "$shot" "$(ls "$dir" | wc -l)"
	done
done

for effect in muzzle_rifle muzzle_pistol impact_metal impact_glass clash; do
	"$GODOT" --path . --resolution 320x180 --fixed-fps 60 res://tools/vfx_timing_capture.tscn -- \
		effect="$effect" frames=24 out="$OUT/timing/$effect" pics=1 verbose=1 \
		>/tmp/vfx-timing.log 2>&1
	grep -h "VFX TIMING" /tmp/vfx-timing.log | tail -1
done
# The blast needs a long window: its smoke column is the last thing on screen.
"$GODOT" --path . --resolution 320x180 --fixed-fps 60 res://tools/vfx_timing_capture.tscn -- \
	effect=blast frames=56 out="$OUT/timing/blast" pics=1 verbose=1 >/tmp/vfx-timing.log 2>&1
grep -h "VFX TIMING" /tmp/vfx-timing.log | tail -1
echo "captures written to $OUT"
