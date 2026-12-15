#!/usr/bin/env bash
# The sky sheet: the day and night skies built for this world, side by side, from the lighting suite's
# sky probes (tools/lighting_suite.tscn, targets 00_sky_day and 00_sky_night).
#
#   scripts/lighting_sky_sheet.sh <frames-dir> <out-dir>
set -euo pipefail

FRAMES="${1:?frames dir}"
OUT="${2:?out dir}"
FONT="${FONT:-/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf}"
DAY="$FRAMES/after_00_sky_day.png"
NIGHT="$FRAMES/after_00_sky_night.png"
[[ -f "$DAY" && -f "$NIGHT" ]] || { echo "no sky probes in $FRAMES"; exit 0; }

ffmpeg -y -loglevel error -i "$DAY" -i "$NIGHT" -filter_complex "\
[0:v]scale=760:-1,drawtext=fontfile=${FONT}:text='EXTERIOR HAZE - day - violet banded planet, ring, atmosphere arc':x=14:y=h-30:fontsize=20:fontcolor=white:box=1:boxcolor=black@0.65:boxborderw=6[d];\
[1:v]scale=760:-1,drawtext=fontfile=${FONT}:text='DROP STORM - night - star field, dust band, moon phase':x=14:y=h-30:fontsize=20:fontcolor=0x9CF6E6:box=1:boxcolor=black@0.65:boxborderw=6[n];\
[d][n]hstack=inputs=2[out]" -map "[out]" "$OUT/board_00_sky.png"
echo "board $OUT/board_00_sky.png"
