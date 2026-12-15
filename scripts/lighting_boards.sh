#!/usr/bin/env bash
# Builds the lighting consistency proof: one board per proof scene with the before frame, the after
# frame and the Marathon still that scene is measured against, each labelled and height-matched.
#
#   scripts/lighting_boards.sh <before-dir> <after-dir> <out-dir>
#
# The frames come from `tools/lighting_suite.tscn` (see docs/style-guide.md §3.5):
#   godot --path game --resolution 1600x900 res://tools/lighting_suite.tscn -- out=<dir> tag=<name>
# Boards are 1600x900 panels at 0.42 scale, so one board is 2016x~420 with its label strip.
set -euo pipefail

BEFORE="${1:?before dir}"
AFTER="${2:?after dir}"
OUT="${3:?out dir}"
REFS="$(cd "$(dirname "$0")/.." && pwd)/docs/style-refs"
FONT="${FONT:-/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf}"
mkdir -p "$OUT"

# scene | after frame | reference still | caption
BOARDS=(
	"01_island_drop_zone|marsh-exterior-teal-fog.jpg|DROP ZONE - exterior_haze - the planet over the drop sightline"
	"02_marsh_crossing|marsh-runners-haze.jpg|MARSH CROSSING - exterior_haze - foggy island, teal water, banded planet"
	"03_facility_approach|exterior-seal-band-haze.jpg|FACILITY APPROACH - exterior_haze - the landmark has to read through haze"
	"04_facility_tower_interior|interior-cobalt-floor.jpg|FACILITY TOWER INTERIOR - interior_facility - dark voids, hard practicals"
	"05_oil_platform_deck|waterline-cyan-signal.jpg|OIL PLATFORM DECK - drop_storm - night steel, cyan practicals"
	"06_derelict_tower_floor|interior-dark-signage.jpg|DERELICT TOWER FLOOR - drop_storm - one warm practical in a dark room"
	"07_character_select|lobby-runner-select.jpg|CHARACTER SELECT - menu - single runner under a key light"
)

FILTER=""
INPUTS=()
for entry in "${BOARDS[@]}"; do
	IFS='|' read -r name ref caption <<<"$entry"
	before="$BEFORE/before_${name}.png"
	after="$AFTER/after_${name}.png"
	[[ -f "$before" && -f "$after" ]] || { echo "missing $before or $after"; continue; }
	inputs=(-i "$before" -i "$after")
	[[ -f "$REFS/$ref" ]] && inputs+=(-i "$REFS/$ref")
	board="$OUT/board_${name}.png"
	# Three panels at 0.42 scale of 1600x900 = 672x378 each, 12 px gutters, label strip on top.
	filter="[0:v]scale=672:-1,drawtext=fontfile=${FONT}:text='BEFORE':x=14:y=h-30:fontsize=22:fontcolor=white:box=1:boxcolor=black@0.65:boxborderw=6[b];"
	filter+="[1:v]scale=672:-1,drawtext=fontfile=${FONT}:text='AFTER':x=14:y=h-30:fontsize=22:fontcolor=0x9CF6E6:box=1:boxcolor=black@0.65:boxborderw=6[a];"
	if [[ ${#inputs[@]} -eq 6 ]]; then
		filter+="[2:v]scale=672:-1:force_original_aspect_ratio=decrease,pad=672:ih:(ow-iw)/2:0:black,drawtext=fontfile=${FONT}:text='MARATHON REF':x=14:y=h-30:fontsize=22:fontcolor=0xFFD21F:box=1:boxcolor=black@0.65:boxborderw=6[r];"
		filter+="[b][a][r]hstack=inputs=3[stack]"
	else
		filter+="[b][a]hstack=inputs=2[stack]"
	fi
	filter+=";[stack]drawtext=fontfile=${FONT}:text='${caption}':x=16:y=16:fontsize=24:fontcolor=0xE6E8E3:box=1:boxcolor=black@0.72:boxborderw=10[out]"
	ffmpeg -y -loglevel error "${inputs[@]}" -filter_complex "$filter" -map "[out]" "$board"
	echo "board $board"
done

# The sky sheet: the two skies the world hangs under, side by side.
"$(dirname "$0")/lighting_sky_sheet.sh" "$AFTER" "$OUT"
