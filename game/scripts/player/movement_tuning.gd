## Every number the movement system reads. Designers tune the shipped copy in
## `game/movement/default_tuning.tres`; nothing here needs a code change.
##
## The table in `docs/movement-tuning.md` is generated from these values, so if you change one,
## change the row too. Units: metres, seconds, m/s, m/s², radians per second.
##
## `ThirdPersonCharacter` duplicates this resource per player at spawn (so two players can share
## one .tres), then layers the runner's `CharacterDefinition` stats on top: gait caps and the
## thruster tier are per-character, everything else is universal.
class_name MovementTuning
extends Resource

enum ThrusterTier {
	STANDARD,  ## the base burst: one charge, 7.2 m/s
	HEAVY,     ## Killshot: heavier, shorter, slower to recharge, more forward push
	LIGHT,     ## Neuromancer: lighter, higher, recharges fast
}

@export_group("Gait caps")
## Fallbacks used when a CharacterDefinition leaves its gait caps at 0.
@export var walk_speed := 1.9
@export var run_speed := 4.4
@export var sprint_speed := 7.0
@export var crouch_speed := 1.8
@export var aim_speed := 2.6

@export_group("Body")
## Copied from the CharacterDefinition at spawn; here so probes can size themselves.
@export var stand_height := 1.85
@export var crouch_height := 1.15
@export var capsule_radius := 0.35

@export_group("Locomotion response")
## Acceleration per gait, m/s². Sprint accelerates slower than run: it has to be earned.
@export var accel_walk := 18.0
@export var accel_run := 24.0
@export var accel_sprint := 13.0
@export var accel_crouch := 12.0
@export var accel_aim := 16.0
## Deceleration when you release the stick, per gait. Sprint is the loose one: momentum carries.
@export var decel_walk := 26.0
@export var decel_run := 24.0
@export var decel_sprint := 9.0
@export var decel_crouch := 22.0
@export var decel_aim := 20.0
## Air control: how hard the stick bends a jump. Low enough that a jump is a commitment.
@export var accel_air := 6.5
## Extra drag applied in the air with no input, so a jump does not float forever.
@export var decel_air := 1.6
## Braking when the stick is released. Higher than any gait's decel: a released stick means stop.
@export var decel_release := 25.0
## Time constants for the sprint ramp: 0 -> full sprint speed in about 3 x this.
@export var sprint_ramp_time := 0.25
## Lateral speed factor when strafing (input perpendicular to facing).
@export var strafe_factor := 0.82
## Speed factor walking backwards.
@export var backpedal_factor := 0.68
## How much of the target speed survives a hard turn, per radian of heading change past 90 deg.
@export var turn_speed_loss := 0.35
@export_group("Turning")
## Facing sharpness per gait, 1/s (a lerp constant, higher is snappier).
@export var turn_ground := 14.0
@export var turn_sprint := 9.5
@export var turn_air := 5.0
@export var turn_aim := 22.0
## Player may swing the camera up to this far off their velocity before facing follows it.
@export var turn_lead_degrees := 65.0

@export_group("Stamina")
@export var stamina_max := 100.0
## Drain per second at full sprint, scaled by how far past run speed you are.
@export var sprint_drain := 17.0
## Drain per second while free climbing or hanging.
@export var climb_drain := 6.0
@export var hang_drain := 2.5
@export var stamina_regen := 24.0
## Seconds after the last drain before regen starts.
@export var regen_delay := 0.85
## Sprint unlocks again once stamina is back above this.
@export var sprint_unlock := 18.0
## Below this you cannot start a sprint.
@export var sprint_floor := 12.0
## Once drained to zero, the runner is winded and cannot sprint until sprint_unlock.
@export var exhaustion_penalty := 0.0

@export_group("Jump and fall")
@export var jump_velocity := 5.0
## Releasing jump while rising keeps this share of the upward velocity (variable jump height).
@export var jump_cut := 0.45
## Gravity multiplier while falling. The base gravity is the project's.
@export var fall_gravity_scale := 1.6
## Gravity multiplier at the apex, so the top of a jump hangs a beat.
@export var apex_float_scale := 0.82
@export var apex_threshold := 1.1
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.15
@export var terminal_velocity := 45.0
## Landing speed that reads as a hard landing (camera dip, heavier audio).
@export var hard_landing_speed := 12.0
## Landing speed above which a burst-free fall hurts; a burst landing below this is always safe.
@export var fall_damage_speed := 16.0

@export_group("Slide")
## Minimum speed to enter a slide; below this crouch just crouches.
@export var slide_min_speed := 4.0
## Extra launch on entering a slide, m/s.
@export var slide_boost := 0.8
## Flat-ground friction while sliding.
@export var slide_friction := 1.9
## Slope acceleration while sliding, m/s² per unit of downhill gradient.
@export var slide_slope_gain := 11.0
## Turn rate while sliding as a share of ground turn.
@export var slide_steer := 0.3
## Slope angle below which a slide is downhill.
@export var slide_min_slope := deg_to_rad(3.0)
@export var slide_max_time := 1.6
## Leaving the slide below this speed drops you into a crouch walk.
@export var slide_crouch_handoff := 2.8

@export_group("Hurdle and vault")
## Anything the one-button traversal will treat as an obstacle, at its top edge.
@export var traverse_min_height := 0.3
## Low hurdle: feet-first over a railing, fastest and cheapest.
@export var hurdle_max_height := 1.05
## Speed vault: one hand, carries sprint momentum forward.
@export var speed_vault_max_height := 1.3
## Two-handed vault: waist-high crate, both hands plant, small momentum loss.
@export var crate_vault_max_height := 1.45
## Mantle: hands on top, pull the body up.
@export var mantle_max_height := 2.35
## How far past the capsule the probe looks, plus a bonus per m/s of approach speed.
@export var vault_reach := 0.85
@export var vault_reach_per_speed := 0.1
## The body must fit this deep on the far side of the obstacle to take a vault.
@export var vault_landing_depth := 0.62
## Obstacle deeper than this is a wall to mantle, not something to vault over.
@export var vault_max_depth := 1.5
## Head clearance needed over the top for a vault to be honest.
@export var vault_head_clearance := 0.85
## Travel speeds through the move, m/s. The exit speed is a share of the entry speed.
@export var hurdle_speed := 5.4
@export var speed_vault_speed := 6.2
@export var crate_vault_speed := 4.4
@export var dive_speed := 7.6
## Vertical speed of the dive's pull-through, so the body rises into the opening before crossing.
@export var dive_climb_speed := 3.4
@export var mantle_climb_speed := 2.1
## Horizontal speed carried through a mantle path.
@export var vault_travel_speed := 5.6
## A jump press inside this window aborts a vault back into a normal jump, so a press is never eaten.
@export var vault_cancel_time := 0.12
## Gravity scale during the burn half of a dive: the dive is a leap, not a float.
@export var dive_burn_time := 0.24
@export var mantle_settle := 0.12
@export var hurdle_exit_retain := 0.78
@export var speed_vault_exit_retain := 0.95
@export var crate_vault_exit_retain := 0.62
@export var dive_exit_retain := 0.85
@export var mantle_exit_retain := 0.35

@export_group("Dive window")
## A gap whose sill is between these heights over a solid wall reads as a window to dive through.
@export var window_sill_min := 0.55
@export var window_sill_max := 1.5
@export var window_head_max := 2.6
## Capsule height while diving, so a 1.15 m sitting sill is reachable.
@export var dive_capsule_height := 1.0

@export_group("Ledges")
## Ledge top heights, measured from the feet, that a falling runner can catch.
@export var ledge_min_height := 1.5
@export var ledge_max_height := 2.55
## How far ahead of the capsule the hand probes reach, plus speed.
@export var ledge_reach := 0.62
@export var ledge_reach_per_speed := 0.06
## The capsule settles with its base this far below the ledge lip.
@export var ledge_hang_drop := 1.5
## Gap between the body and the wall while hanging.
@export var ledge_hang_offset := 0.42
@export var ledge_shimmy_speed := 1.15
@export var ledge_pull_up_time := 0.46
@export var ledge_vault_up_time := 0.34
## Time after leaving a surface during which a ledge can still be caught.
@export var ledge_coyote := 0.16
## Ignore ledges for this long after dropping off one.
@export var ledge_cooldown := 0.4
## A hang ends on its own after this long (the arms give out).
@export var hang_max_time := 14.0

@export_group("Climbing")
## Free climb on a climbable surface: speed, and how far above the grab the climb runs.
@export var climb_speed := 1.45
@export var climb_start_min := 0.9
@export var climb_max_height := 3.4
## Reaching above this overhang angle stops the climb.
@export var climb_max_surface_angle := deg_to_rad(18.0)
@export var climb_side_speed := 0.9
## Push off the wall with jump while climbing.
@export var climb_detach_push := 2.4
@export var climb_detach_up := 3.0
@export_group("Ladders")
@export var ladder_speed := 1.9
@export var ladder_descend_speed := 2.6
@export var ladder_attach_snap := 0.22
@export var ladder_grab_reach := 0.55
@export var ladder_top_mantle := 1.0
@export_group("Wall slide and wall jump")
@export var wall_slide_speed := 2.2
@export var wall_slide_min_fall := 1.2
@export var wall_probe_reach := 0.42
@export var wall_jump_up := 5.4
@export var wall_jump_push := 3.8
@export var wall_jump_lockout := 0.16
@export var wall_jump_max_count := 2

@export_group("Thruster")
@export var thruster_up := 7.2
## A burst used out of a sprint jump is stronger: this multiplies the upward impulse.
@export var thruster_sprint_multiplier := 1.18
## Forward push added in the facing direction, so a burst crosses a gap instead of just rising.
@export var thruster_forward_push := 1.6
@export var thruster_charges := 1
@export var thruster_recharge := 4.5
## The exhaust plume runs this long after ignition.
@export var thruster_exhaust_time := 0.3
## Gravity multiplier during the burn, then this again while coasting for burst_coast_time.
@export var thruster_burn_gravity := 0.25
@export var thruster_coast_gravity := 0.85
@export var thruster_coast_time := 0.35
## Landing within this window after a burst is a controlled landing: no fall damage.
@export var safe_land_window := 1.6
## Per-tier multipliers on up / forward / recharge / exhaust time.
@export var tier_heavy := Vector4(0.9, 1.2, 1.35, 1.15)
@export var tier_light := Vector4(1.18, 0.9, 0.8, 0.85)

@export_group("Feel")
@export var fov_walk := 70.0
@export var fov_run := 73.0
@export var fov_sprint := 80.0
@export var fov_aim := 52.0
## Added to the FOV for the length of a burst.
@export var fov_burst_kick := 9.0
@export var fov_sharpness := 6.0
## Head bob: vertical metres and lateral metres at a full run, and strides per second.
@export var bob_enabled := true
@export var bob_vertical := 0.035
@export var bob_lateral := 0.022
@export var bob_frequency := 1.75
@export var bob_speed_reference := 4.4
## Camera dip on a hard landing, metres.
@export var landing_dip := 0.26
@export var landing_dip_sharpness := 9.0
## Camera lag behind the body at sprint, in metres of shoulder sway.
@export var sprint_camera_lag := 0.06
## Extra shoulder offset while sprinting, so the body rolls into frame.
@export var sprint_shoulder_shift := 0.09

@export_group("Buffers")
## All actions share this buffer window; each move can shorten it.
@export var input_buffer := 0.18
## A traversal press remembered this long while the geometry is not yet in reach.
@export var traversal_buffer := 0.22
## Guard rail: no traversal state may outlive this, so the controller can never wedge.
@export var traversal_timeout := 2.6


func tier_scale(tier: ThrusterTier) -> Vector4:
	match tier:
		ThrusterTier.HEAVY:
			return tier_heavy
		ThrusterTier.LIGHT:
			return tier_light
	return Vector4.ONE
