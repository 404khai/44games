#!/usr/bin/env bash
# Builds the CAPY-16 render set: copies the 1080p captures, encodes the character-select switch clip
# and composes the style-guide side-by-sides (reference still | DROP screen).
set -uo pipefail
CODE=CAPY-16
SRC="${1:-/tmp/ui-shots}"
REPO="$(cd "$(dirname "$0")/../../.." && pwd)"
REF="$REPO/docs/style-refs"
OUT="$REPO/renders/$CODE"
ART="$HOME/.capy/artifacts/captain-andre/renders/$CODE"
mkdir -p "$OUT" "$ART"

cp "$SRC"/*.png "$OUT"/ 2>/dev/null

# --- switch clip: PNG sequence -> 30 fps H.264, 1080p -------------------------------------------
if [ -d "$SRC/frames" ]; then
	ffmpeg -y -loglevel error -framerate 30 -i "$SRC/frames/f%04d.png" \
		-c:v libx264 -pix_fmt yuv420p -crf 18 -movflags +faststart \
		"$OUT/character_select_switch_1080p.mp4"
	echo "clip: $(du -h "$OUT/character_select_switch_1080p.mp4" | cut -f1)"
fi

# --- side-by-sides: reference still (left) | DROP screen (right) at 960x540 each ------------------
pair() {
	local ref="$1" shot="$2" name="$3"
	[ -f "$REF/$ref" ] && [ -f "$OUT/$shot" ] || { echo "skip $name"; return; }
	ffmpeg -y -loglevel error -i "$REF/$ref" -i "$OUT/$shot" \
		-filter_complex "[0:v]scale=960:540:force_original_aspect_ratio=decrease,pad=960:540:(ow-iw)/2:(oh-ih)/2:color=0x0a0b0d[a];[1:v]scale=960:540[b];[a][b]hstack=inputs=2" \
		"$OUT/sbs_$name.png" && echo "sbs_$name.png"
}

pair lobby-runner-select.jpg character_select_killshot.png runner_select
pair effects-hud-states.jpg hud_combat_sentinel.png hud_states
pair graphic-realism-card.jpg main_menu.png shell_type
pair waterline-cyan-signal.jpg hud_contained_killshot.png hud_over_world
pair palette-accent-bars.jpg settings_accessibility.png palette
pair lobby-runner-select.jpg character_select_neuromancer.png netrunner_stage

cp "$OUT"/*.png "$ART"/ 2>/dev/null
[ -f "$OUT/character_select_switch_1080p.mp4" ] && cp "$OUT/character_select_switch_1080p.mp4" "$ART"/
echo "wrote $(ls "$OUT" | wc -l) files to renders/$CODE"
