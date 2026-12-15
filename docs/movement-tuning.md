# Movement tuning (`game/movement/default_tuning.tres`)

Every number the parkour system reads lives in one `MovementTuning` resource. Change the value in
the inspector (or in the `.tres`), not in code. The runner duplicates the resource at spawn, so two
players — or a designer and the game — can hold different copies of the same file.

- **Shared file:** `game/movement/default_tuning.tres` (the defaults below).
- **Per-runner override:** `CharacterDefinition.tuning`. If a runner leaves it empty the shared file
  is used. The runner's own gait caps (`walk_speed`, `run_speed`, `sprint_speed`, `crouch_speed`,
  `aim_speed`, `jump_velocity`, capsule size) always win over the tuning's, because those are
  character stats rather than feel.
- **Thruster tier:** `CharacterDefinition.thruster_tier` — `STANDARD`, `HEAVY` (Killshot) or `LIGHT`
  (the Neuromancer). The tier scales the burst's upward impulse, forward push, recharge time and
  exhaust length using `tier_heavy` / `tier_light` below.

Units: metres, seconds, m/s, m/s², radians per second. `1/s` values are exponential smoothing
constants — bigger is snappier.

## Body

| Key | Value | Meaning |
|---|---|---|
| `stand_height` | 1.85 | Standing capsule height |
| `crouch_height` | 1.15 | Crouched capsule height |
| `capsule_radius` | 0.35 | Capsule radius; every probe is sized from it |

## Gait caps

| Key | Value | Meaning |
|---|---|---|
| `walk_speed` | 1.9 | Walk cap (walk-lock gait) |
| `run_speed` | 4.4 | Run cap, the default gait |
| `sprint_speed` | 7.0 | Sprint cap at full ramp |
| `crouch_speed` | 1.8 | Crouch-walk cap |
| `aim_speed` | 2.6 | Aiming cap |

## Locomotion response

| Key | Value | Meaning |
|---|---|---|
| `accel_walk` / `accel_run` / `accel_sprint` / `accel_crouch` / `accel_aim` | 18 / 24 / 13 / 12 / 16 | Acceleration per gait, m/s². Sprint accelerates slowest: it has to be earned |
| `decel_walk` / `decel_run` / `decel_sprint` / `decel_crouch` / `decel_aim` | 26 / 24 / 9 / 22 / 20 | Braking per gait when the target is below the current speed. Sprint is the loose one |
| `decel_release` | 25 | Braking when the stick is released. Higher than any gait: a released stick means stop |
| `accel_air` | 6.5 | Air control, m/s² |
| `decel_air` | 1.6 | Drag with no air input, so a jump is not a glide |
| `sprint_ramp_time` | 0.25 | Time constant for the run → sprint ramp (top speed in ≈ 0.7 s) |
| `strafe_factor` | 0.82 | Speed share when the stick is perpendicular to facing |
| `backpedal_factor` | 0.68 | Speed share walking backwards |
| `turn_speed_loss` | 0.35 | Share of the sprint's excess over run speed lost on a turn past 90° |
| `turn_ground` / `turn_sprint` / `turn_air` / `turn_aim` | 14 / 9.5 / 5 / 22 | Facing smoothing per gait, 1/s |
| `turn_lead_degrees` | 65 | How far the camera may lead the heading before facing follows |

## Stamina

| Key | Value | Meaning |
|---|---|---|
| `stamina_max` | 100 | Meter size |
| `sprint_drain` | 17 | Points per second at full sprint (≈ 5.9 s of sprint) |
| `climb_drain` / `hang_drain` | 6 / 2.5 | Drain while climbing / hanging |
| `stamina_regen` | 24 | Points per second after the delay |
| `regen_delay` | 0.85 | Quiet time before regen starts |
| `sprint_unlock` | 18 | Meter level that re-arms sprint after exhaustion |
| `sprint_floor` | 12 | Meter level needed to start a sprint |

## Jump and fall

| Key | Value | Meaning |
|---|---|---|
| `jump_velocity` | 5.0 | Jump impulse (apex ≈ 1.27 m) |
| `jump_cut` | 0.45 | Share of upward velocity kept when jump is released early |
| `fall_gravity_scale` | 1.6 | Gravity multiplier while falling |
| `apex_float_scale` / `apex_threshold` | 0.82 / 1.1 | Slightly lighter gravity at the top of a jump |
| `coyote_time` / `jump_buffer_time` | 0.12 / 0.15 | Late-jump and early-jump windows |
| `terminal_velocity` | 45 | Fall speed cap |
| `hard_landing_speed` | 12 | Landing speed that counts as hard (camera dip, heavier audio) |
| `fall_damage_speed` | 16 | Landing speed a burst landing is protected from |

## Slide

| Key | Value | Meaning |
|---|---|---|
| `slide_min_speed` | 4.0 | Minimum speed to enter a slide (below: a crouch) |
| `slide_boost` | 0.8 | Extra launch on entry, m/s |
| `slide_friction` | 1.9 | Flat-ground friction while sliding |
| `slide_slope_gain` | 11 | Downhill acceleration per unit of gradient |
| `slide_steer` | 0.3 | Share of ground turn available while sliding |
| `slide_min_slope` | 3° | Slope that counts as downhill |
| `slide_max_time` | 1.6 | Longest slide |
| `slide_crouch_handoff` | 2.8 | Speed at which the slide hands off to a crouch walk |

## Hurdle and vault

| Key | Value | Meaning |
|---|---|---|
| `traverse_min_height` | 0.3 | Shortest obstacle the traversal will take (below: a step) |
| `hurdle_max_height` | 1.05 | Low hurdle band, feet-first over a thin rail |
| `speed_vault_max_height` | 1.3 | Speed-vault band (one hand, needs run speed) |
| `crate_vault_max_height` | 1.45 | Two-handed crate vault band |
| `mantle_max_height` | 2.35 | Highest top the runner can pull onto |
| `vault_reach` / `vault_reach_per_speed` | 0.85 / 0.1 | Probe reach past the capsule, plus per m/s |
| `vault_landing_depth` | 0.62 | Standing room needed past the far edge |
| `vault_max_depth` | 1.5 | Deeper than this is a wall, not a vault |
| `vault_head_clearance` | 0.85 | Head room needed over the top |
| `hurdle_speed` / `speed_vault_speed` / `crate_vault_speed` / `dive_speed` | 5.4 / 6.2 / 4.4 / 7.6 | Travel speed through the move |
| `vault_travel_speed` | 5.6 | Horizontal speed through a mantle |
| `mantle_climb_speed` / `dive_climb_speed` | 2.1 / 3.4 | Vertical speed up the face / through a window |
| `mantle_settle` | 0.12 | Settle time at the end of a mantle |
| `hurdle_exit_retain` / `speed_vault_exit_retain` / `crate_vault_exit_retain` / `dive_exit_retain` / `mantle_exit_retain` | 0.78 / 0.95 / 0.62 / 0.85 / 0.35 | Share of entry speed kept on the way out |
| `vault_cancel_time` | 0.12 | A jump press inside this window takes the move back |
| `dive_burn_time` | 0.24 | Ignition half of a dive |

## Dive window

| Key | Value | Meaning |
|---|---|---|
| `window_sill_min` / `window_sill_max` | 0.55 / 1.5 | Sill heights that read as a window |
| `window_head_max` | 2.6 | Highest head of an opening the fan looks at |
| `dive_capsule_height` | 1.0 | Capsule height while diving |
| `dive_burn_time` | 0.24 | Ignition phase |

## Ledges

| Key | Value | Meaning |
|---|---|---|
| `ledge_min_height` / `ledge_max_height` | 1.5 / 2.55 | Catchable lip band, measured from the feet |
| `ledge_reach` / `ledge_reach_per_speed` | 0.62 / 0.06 | Hand reach past the capsule, plus per m/s |
| `ledge_hang_drop` | 1.5 | Feet sit this far under the lip while hanging |
| `ledge_hang_offset` | 0.42 | Gap between body and wall while hanging |
| `ledge_shimmy_speed` | 1.15 | Sideways hang speed |
| `ledge_pull_up_time` / `ledge_vault_up_time` | 0.46 / 0.34 | Durations of the two ways off a hang |
| `ledge_coyote` | 0.16 | Forgiveness window after leaving a surface |
| `ledge_cooldown` | 0.4 | Ledges ignored for this long after dropping one |
| `hang_max_time` | 14 | The arms give out |

## Climbing

| Key | Value | Meaning |
|---|---|---|
| `climb_speed` / `climb_side_speed` | 1.45 / 0.9 | Free-climb speed up / sideways |
| `climb_start_min` | 0.9 | Minimum height a climb must offer to start |
| `climb_max_height` | 3.4 | Longest free climb from one attach |
| `climb_max_surface_angle` | 18° | Overhang past this stops the climb |
| `climb_detach_push` / `climb_detach_up` | 2.4 / 3.0 | Push-off when jumping away from a climb |
| `ladder_speed` / `ladder_descend_speed` | 1.9 / 2.6 | Ladder up / down |
| `ladder_attach_snap` | 0.22 | Attach snap time |
| `ladder_grab_reach` | 0.55 | Extra attach reach for a ladder |
| `ladder_top_mantle` | 1.0 | Distance below the top at which the ladder hands off to a mantle |

## Wall slide and wall jump

| Key | Value | Meaning |
|---|---|---|
| `wall_slide_speed` | 2.2 | Capped fall speed against a wall |
| `wall_slide_min_fall` | 1.2 | Fall speed needed before a slide engages |
| `wall_probe_reach` | 0.42 | Wall probe reach past the capsule |
| `wall_jump_up` / `wall_jump_push` | 5.4 / 3.8 | Wall jump up / away |
| `wall_jump_lockout` | 0.16 | Delay before another wall jump |
| `wall_jump_max_count` | 2 | Wall jumps per airtime |

## Thruster

| Key | Value | Meaning |
|---|---|---|
| `thruster_up` | 7.2 | Upward impulse (adds ≈ 1.6 m over a flat jump) |
| `thruster_sprint_multiplier` | 1.18 | Extra up impulse when used out of a sprint jump |
| `thruster_forward_push` | 1.6 | Forward push along the facing, so a burst crosses a gap |
| `thruster_charges` | 1 | Charges per airtime |
| `thruster_recharge` | 4.5 | Seconds on the ground to refill (≈ 1.4 extra metres of gap per burst) |
| `thruster_exhaust_time` | 0.3 | Exhaust plume duration (drives VFX/audio) |
| `thruster_burn_gravity` / `thruster_coast_gravity` | 0.25 / 0.85 | Gravity multiplier during the burn / the coast |
| `thruster_coast_time` | 0.35 | Length of the coast window |
| `safe_land_window` | 1.6 | A landing inside this window after a burst is safe |
| `tier_heavy` | 0.9, 1.2, 1.35, 1.15 | Killshot: up ×0.9, push ×1.2, recharge ×1.35, exhaust ×1.15 |
| `tier_light` | 1.18, 0.9, 0.8, 0.85 | Neuromancer: up ×1.18, push ×0.9, recharge ×0.8, exhaust ×0.85 |

## Feel

| Key | Value | Meaning |
|---|---|---|
| `fov_walk` / `fov_run` / `fov_sprint` / `fov_aim` | 70 / 73 / 80 / 52 | Camera FOV per gait |
| `fov_burst_kick` | 9 | Degrees added for a burst, decaying |
| `fov_sharpness` | 6 | FOV smoothing |
| `bob_enabled` | true | Head bob on/off (also `ShoulderCamera.bob_enabled`) |
| `bob_vertical` / `bob_lateral` | 0.035 / 0.022 | Bob amplitude at the reference speed |
| `bob_frequency` / `bob_speed_reference` | 1.75 / 4.4 | Strides per second, and the speed the amplitude is scaled to |
| `landing_dip` / `landing_dip_sharpness` | 0.26 / 9 | Camera dip on a hard landing |
| `sprint_camera_lag` / `sprint_shoulder_shift` | 0.06 / 0.09 | Camera sway at sprint |
| `input_buffer` | 0.18 | Shared action buffer window |
| `traversal_buffer` | 0.22 | How long a traversal press is remembered |
| `traversal_timeout` | 2.6 | Hard cap on any scripted move (the anti-wedge watchdog) |

## Move matrix

Which move the one-button traversal picks, given what the probe measured. Height is the obstacle's
top above the runner's feet; depth is how far the top runs away from the approach.

| Geometry | Move | State reported |
|---|---|---|
| top ≤ 1.05 m and depth ≤ 0.42 m (a railing) | `hurdle` | `vault` |
| top ≤ 1.3 m, depth ≤ 0.55 m, approach ≥ 0.75 × run | `speed_vault` | `vault` |
| top ≤ 1.45 m, otherwise (a crate) | `crate_vault` | `vault` |
| top ≤ 2.35 m with standing room past the far edge | `mantle` | `mantle` |
| free band with a 0.55–1.5 m sill and a wall above | `dive` | `dive` |
| top 1.5–2.55 m above the feet while airborne | ledge grab | `hang` |
| a collider or `ClimbSurface` flagged climbable | `climb` / `ladder` | `climb` / `ladder` |

Everything else is refused: too tall, no landing space, no head clearance, or a landing the body
would clip. A refusal never spends the jump press — the controller falls through to a normal jump.

## Publishing these numbers

If you change a value in the resource, change its row here. `game/tests/movement_test.tscn` asserts
the behaviour that matters (which move fires on which geometry, the burst's height and distance
gain, stamina exhaustion, the watchdog), not the individual numbers, so tuning stays free.
