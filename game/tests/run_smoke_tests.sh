#!/usr/bin/env bash
# CI-style check: import, open the project in the editor, then run the smoke + controller suite,
# the movement (parkour) suite, the level smoke, the flow suite and the audio suite.
# Fails on any ERROR / WARNING line from Godot or on a failed check.
set -uo pipefail
GODOT="${GODOT:-$(command -v godot || echo /Applications/Godot.app/Contents/MacOS/Godot)}"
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
	# Godot's own exit report names engine-level artefacts when the process quits with the mixer
	# open (the dummy audio driver keeps playbacks alive past shutdown): "N resources still in use
	# at exit", "N ObjectDB instances were leaked at exit", and the RID companion the dummy
	# renderer prints for the same leaked objects ("15 RID allocations of type ... were leaked at
	# exit", first seen on 1644f62 and present ever since). The audio suite proves a clean stop
	# before quitting, so only those exact lines are filtered; anything else fails. The logs are
	# read with -a because a run can leave NUL padding after the last line, which made grep treat
	# the whole file as binary and the gate fire on "Binary file matches".
	if [ "$gate" = "gate" ] && grep -a -E "^(ERROR|WARNING|SCRIPT ERROR|USER ERROR|USER WARNING)" "$LOG_DIR/$name.log" \
		| grep -v -E "resources still in use at exit|ObjectDB instances were leaked at exit|RID allocations of type .* were leaked at exit" >/dev/null; then
		grep -a -E -A2 "^(ERROR|WARNING|SCRIPT ERROR|USER ERROR|USER WARNING)" "$LOG_DIR/$name.log" \
			| grep -v -E "resources still in use at exit|ObjectDB instances were leaked at exit|RID allocations of type .* were leaked at exit" | head -40
		status=1
	fi
}

step import no-gate --import
step editor gate --editor --quit
step ui gate res://tests/ui_smoke_test.tscn
# The weapon presentation contract: the intro's carry states hold their weapon for every runner, and
# aiming converges onto the sight line inside 24 frames for the pistol and the rifle, at every gaze
# pitch the camera can reach, with both sight elements on the middle pixel and the shot leaving the
# muzzle down that line.
step weapon gate res://tests/weapon_presentation_test.tscn
# Persistence across a real restart: one process writes the profile, a second reads it back.
step settings_write gate res://tests/settings_restart_test.tscn -- phase=write
step settings_read gate res://tests/settings_restart_test.tscn -- phase=read
step smoke gate res://tests/smoke_test.tscn
step movement gate res://tests/movement_test.tscn
step hacking gate res://tests/hacking_smoke.tscn
step levels gate res://levels/tests/level_smoke.tscn
step facility gate res://levels/tests/facility_smoke.tscn
step structures gate res://levels/tests/structures_smoke.tscn
step lighting gate res://tests/lighting_smoke.tscn
# The frame's shadow multiplier: how many shadow-casting lights a view is allowed to pay for, over
# every scene the player renders (the campaign, the opening and the bay showcases).
step shadow gate res://tests/shadow_budget_test.tscn
step mission gate res://tests/mission_test.tscn
# The gunner's ammunition economy: magazine pickups feed the right reserve and the HUD, the pouch cap
# holds, gunshot kills drop magazines (melee kills do not), and the dry butt-stroke still hurts.
step ammo gate res://tests/ammo_economy_test.tscn
# The damage chain itself: a round is a real ray, the ray lands on a zone box that carries the zone's
# multiplier and the WARDEN's health, armour absorbs it and breaks, the frame underneath takes the
# listed amount, a headshot is worth more than a body shot, and the target dies. Every archetype is
# walked with both guns and the blade, plus the butt-stroke and the takedown.
step damage gate res://tests/combat_damage_test.tscn
# The visor: the heat pass's layers and occlusion, the intensifier's gain model, the pulse's
# detection through walls and its cooldown/cell gates, and the HUD receiving all three signals.
step vision gate res://tests/vision_test.tscn
# The path a capture rig or a tester drives the game through: a scripted press has to reach the visor
# and the facility sheet in the real level (a held action alone must not), and the action map has to
# carry the actions the HUD prints.
step input_reach gate res://tests/input_reach_test.tscn
step flow gate res://tests/flow_test.tscn
# The release sweep: settings persistence and application, interact spam, the med-kit economy, a dry
# gun, the charge under fire, death with the charge, the kill floor, pause at any moment, the opening
# abandoned midway, a played session's console, teardown orphans and the menu focus ring.
step shipping gate res://tests/shipping_test.tscn
step audio gate res://tests/audio_test.tscn
step vegetation gate res://tests/vegetation_test.tscn
step killshot gate res://tests/killshot_test.tscn
# The seams: every animation transition in the four graphs is stepped through and each joint's travel
# per frame compared with the recorded baseline (tests/data/transition_baseline.json). A pop is a
# discontinuity in that series, not a fast move; the gate fails on a regression against the table
# published in docs/animation-seams.md.
step transitions gate res://tests/transition_smoothness.tscn
# Every clip every runner graph can ask for has to resolve against the library that runner plays: a
# miss is silently filled with a stand-in and reads as a limb freezing mid-step, so it is swept here
# rather than sampled from one character.
step clip_resolution gate --script res://tools/audit_clip_resolution.gd

# The VFX library: every shader and scene loads and plays clean, the per-effect particle budget holds,
# and the frame staging is exactly what docs/vfx-references/frame-studies.md promises (a two-frame
# muzzle flash stays two frames, the blast's shockwave outlives its fireball, wet sparks die sooner).
step vfx gate res://tests/vfx_smoke.tscn
step vfx_timing gate res://tests/vfx_timing_test.tscn
# The interface's own geometry: every HUD cluster at both supported resolutions and all five UI
# scales, and the facility map against the level it draws (rooms, marker, gates, checkpointed fog).
step landing_pose gate res://tests/landing_pose_test.tscn
step hud_layout gate res://tests/hud_layout_test.tscn
step facility_map gate res://tests/facility_map_test.tscn

# The rendered half of the same contract: every effect played in a dark room, a lit room and a night
# exterior, every frame of it measured for white clipping, peak, shadow lift and duration. Needs a
# renderer, so it brings up Xvfb itself and skips (green) on a machine without a display.
echo "== vfx frame"
tests/run_vfx_frame_smoke.sh | tee "$LOG_DIR/vfx_frame.log"
[ "${PIPESTATUS[0]}" -eq 0 ] || status=1

# The locomotion gate: every gait of every character, measured off the exported .glb - stride
# against the speed the controller plays it at, foot contact time, how far a planted sole corner
# slips while it is on the floor, and the crouch crown against the capsule. Pure stdlib, ~4 s.
# All seven characters gate the build at the standard's 25 mm per step, over the full matrix: walk,
# jog, run and sprint in eight directions, the crouch walk, the armed variants and the turns in
# place. A clip that skates fails here instead of shipping.
echo "== locomotion"
python3 ../art/scripts/validate_locomotion.py --md "$LOG_DIR/locomotion.md" \
	>"$LOG_DIR/locomotion.log" 2>&1
if [ $? -ne 0 ]; then
	echo "   locomotion: a clip is outside the standard (see $LOG_DIR/locomotion.log)"; status=1
fi
grep -aE "^[a-z]+ +[A-Z]|FAILURES|within the standard" "$LOG_DIR/locomotion.log" | head -140
step tendril gate res://tests/tendril_smoke.tscn
grep -E "^  FAIL|^checks:|^UI SMOKE" "$LOG_DIR/ui.log"
grep -E "^  FAIL|^checks:|^SETTINGS RESTART" "$LOG_DIR/settings_write.log" "$LOG_DIR/settings_read.log"
grep -E "^  FAIL|^COMBAT DAMAGE" "$LOG_DIR/damage.log"
grep -E "^  (pass|FAIL)|^checks:|^SMOKE" "$LOG_DIR/smoke.log"
grep -E "^  FAIL|^movement checks:|^MOVEMENT" "$LOG_DIR/movement.log"
grep -E "^  FAIL|^checks:|^HACKING SMOKE" "$LOG_DIR/hacking.log"
grep -E "^  FAIL|^checks:|^LEVEL SMOKE" "$LOG_DIR/levels.log"
grep -E "^  FAIL|^checks:|^FACILITY SMOKE|^works |^Compound|^SubLevels" "$LOG_DIR/facility.log"
grep -E "^  FAIL|^checks:|^STRUCTURES SMOKE" "$LOG_DIR/structures.log"
grep -E "^  FAIL|^LIGHTING SMOKE" "$LOG_DIR/lighting.log"
grep -E "^  FAIL|^checks:|^SHADOW BUDGET" "$LOG_DIR/shadow.log"
grep -E "^  (pass|FAIL)|^checks:|^MISSION" "$LOG_DIR/mission.log"
grep -E "^  FAIL|^AMMO ECONOMY" "$LOG_DIR/ammo.log"
grep -E "^  FAIL|^checks:|^VISION" "$LOG_DIR/vision.log"
grep -E "^  FAIL|^checks:|^INPUT REACH" "$LOG_DIR/input_reach.log"
grep -E "^  FAIL|^checks:|^FLOW TESTS" "$LOG_DIR/flow.log"
grep -E "^  FAIL|^checks:|^SHIPPING TESTS" "$LOG_DIR/shipping.log"
grep -E "^  FAIL|^checks:|^AUDIO TESTS|audio on disk|catalogue:" "$LOG_DIR/audio.log"
grep -E "^  FAIL|^checks:|^VEGETATION TESTS|^  buffer:" "$LOG_DIR/vegetation.log"
grep -E "^  FAIL|^checks:|^SMOKE killshot" "$LOG_DIR/killshot.log"
grep -E "^  FAIL|^checks:|^TENDRIL SMOKE" "$LOG_DIR/tendril.log"
grep -E "^  FAIL|^LANDING POSE" "$LOG_DIR/landing_pose.log"
grep -E "^  FAIL|^checks:|^HUD LAYOUT" "$LOG_DIR/hud_layout.log"
grep -E "^  FAIL|^checks:|^FACILITY MAP" "$LOG_DIR/facility_map.log"

# The landing frame itself: mean luminance over the touchdown and the seconds after it, measured off
# the real renderer. Reported, not gated, when this machine has no display to render into.
echo "== landing readability"
tests/run_landing_smoke.sh >"$LOG_DIR/landing_readability.log" 2>&1
lr=$?
grep -E "^  FAIL|^landing readability|^LANDING READABILITY|SKIP" "$LOG_DIR/landing_readability.log"
[ $lr -ne 0 ] && [ $lr -ne 2 ] && status=1
[ $status -eq 0 ] && echo "ALL GREEN" || echo "FAILED (logs in $LOG_DIR)"
exit $status
