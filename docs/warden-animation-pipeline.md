# WARDEN enemy animation pipeline

The four WARDEN archetypes — SCOUT, GUNNER (the heavy ANCHOR), MARKSMAN and the ID OFFICER — are
animated the same way Sentinel is: one generated catalogue, a Blender build that writes the Actions
and the animation `.glb`, and a Godot build that turns the `.glb` into an `AnimationLibrary` plus an
`AnimationTree` state machine. Re-running either build reproduces every clip byte for byte.

The cast differs from Sentinel in one way that shapes the whole set: each archetype holds a gun in
two hands. So the clips do not pose the arms. A clip says **where the weapon sits in chest space and
where it points**, and both hands are solved off the weapon's own grip sockets. That keeps the gun
in the fists through every clip, and it is what lets the magazine ride the left hand through a
reload instead of staying welded in the well.

## 1. Files

| Path | Role |
|---|---|
| `art/scripts/warden_anim_rig.py` | Weapon-driven rig maths: chest-carried weapon frame, hand sockets, arm IK, reach guard |
| `art/scripts/warden_anim_catalogue.py` | **Source of truth.** The four archetype profiles and every clip |
| `art/scripts/build_warden_animations.py` | Blender build: builds the cast, writes Actions, saves the .blend, exports the .glb + manifest |
| `art/scripts/validate_warden_animations.py` | Offline checks over the shipped `.glb` rest poses: reach, ground contact, muzzle, finiteness |
| `art/blender/enemies_animations.blend` | Delivery file: the four rigs in a lineup with every Action, fake-user tagged |
| `game/assets/characters/enemies/<arch>/animations/<arch>_animations.glb` | Runtime animation set per archetype (skeleton + clips, no mesh) |
| `game/assets/characters/enemies/<arch>/animations/<arch>_animations.json` | Manifest: archetype, clip, group, frames, duration, loop, events |
| `game/assets/characters/enemies/<arch>/animations/<arch>_animation_library.tres` | Godot `AnimationLibrary` with remapped track paths and baked method tracks |
| `game/scenes/enemies/<arch>_animation_tree.tres` | `AnimationNodeStateMachine` (the graph) |
| `game/scenes/enemies/<arch>.tscn` | Archetype scene: glb, AnimationPlayer, AnimationTree (this is what `combat/archetypes/*.tres` points at) |
| `game/scripts/characters/warden_model.gd` | The animation brain: AI state driving, weapon/magazine attachments, events |
| `game/scenes/test/warden_lab.tscn` | Review stage: all four archetypes, a key for every state, scripted stills |
| `game/tools/build_warden_anim_graph.gd` | Godot build: libraries + graphs from the `.glb`s + manifests |
| `game/tests/warden_animation_suite.gd` | Smoke checks: every clip loads, every state is reached, gun and magazine ride the hands |

## 2. Action naming

`<Archetype>_<Group>_<Name>[_<Variant>]`, `PascalCase`, matching `Sentinel_<Group>_<Name>`. The
prefix is the archetype as it reads in the game (`Scout`, `Gunner`, `Marksman`, `Officer`); the
asset folder is the archetype id (`scout`, `gunner`, `marksman`, `id_officer`). Direction suffixes
are `F, B, L, R, FL, FR, BL, BR`.

| Group | Clips (per archetype) |
|---|---|
| Locomotion | `Idle`, `Walk_{F,B,L,R,FL,FR,BL,BR}`, `Jog_*`, `Run_*`, `Crouch_Idle`, `Crouch_{F,B,L,R}`, `Turn_{L,R}` |
| Combat | `Aim_Idle`, `Fire`, `Fire_Burst`, `Reload`, `Reload_Empty`, `Raise`, `Lower`, `Melee_Butt` |
| Reactions | `Hit_Front`, `Hit_Back`, `Stagger`, `Flinch_Aim`, `Knockdown`, `Get_Up`, `Death_Collapse`, `Death_Blown_Back` |
| Behaviour | SCOUT `Sprint_Flank`, `Vault` · GUNNER `Suppress_Braced`, `Brace_Advance` · MARKSMAN `Crouch_Settle` · OFFICER `Alert_Call`, `Chip_Handover`, `Chip_Pull` |

That is 50 clips for the scout and gunner, 49 for the marksman and 51 for the officer (200 in
total). Every clip is **in place** (the root bone never translates; only the hips move), **30 fps**,
**root motion off**, and looping clips are marked in the catalogue and get `LOOP_LINEAR` in Godot.

## 3. The four profiles

The generators are shared; `Profile` in the catalogue is what makes each archetype its own body.

| | SCOUT | GUNNER (heavy) | MARKSMAN | OFFICER |
|---|---|---|---|---|
| Weight | quick, loose | slow, planted | precise, still | upright, commanding |
| Stance | 0.148 m | 0.195 m | 0.152 m | 0.150 m |
| Hip drop | 0.022 | 0.045 | 0.016 | 0.014 |
| Spine | +4° forward, hunched | −1.5°, heavy and set back | +1°, tall | −2°, chest up |
| Cadence (walk/jog/run frames) | 18 / 14 / 12 | 22 / 18 / 16 | 20 / 16 / 14 | 20 / 16 / 14 |
| Idle breaths per loop | 3 | 2 | 1 | 2 |
| Carry | gun loose, muzzle down 32° | gun braced high, muzzle level | muzzle up (muzzle-up carry) | low-ready, muzzle down 26° |
| Recoil | 6.5°, snappy | 8.5°, long settle | 4.5°, barely moves | 6.0°, controlled |
| Breathing | fast, small | slow, large (the gun rises) | almost none | steady |
| Turn in place | 26 frames | 34 frames | 30 frames | 30 frames |

## 4. How a clip is authored

A clip returns a **body state** per frame: hips offset and rotation, spine/chest/neck/head angles,
one ankle target per foot (position, pitch, toe roll), and the weapon as `(grip point, muzzle
direction, weapon up)` in upright-torso body space. `warden_anim_rig.apply_warden()`

- rotates the hips about the pelvis and builds the spine chain, then the neck and head;
- solves each leg with analytic two-bone IK to the ankle target and keeps the lowest sole corner on
  the ground (`ankle_height()`), so heel strike, flat foot and toe-off never sink or float;
- attaches the authored weapon to the **chest**, so leaning, breathing and recoil carry the gun the
  way a held rifle is carried;
- puts the right hand on the `Grip` socket and the left hand on the fore-end (or on the
  `Mag_Socket` during a reload), solving each arm with two-bone IK to the wrist and orienting the
  hand from the socket frame, then curling the 30 finger bones around it. The support hand sits
  0.125 m down the handguard rather than the weapon's own `Grip_Support` marker at 0.26 m: the
  WARDEN arms are 0.548 m, and a hand out at the marker is beyond the left shoulder's reach at every
  chest-height carry. The magazine socket is the marker's own position (0.055 m forward of the grip,
  0.028 m below it);
- if a pose asks for the gun further out than the arms reach, pulls it back toward the chest until
  both hands are on it, so no clip can leave a hand floating next to the fore-end. The offline
  validator reports that correction per clip (the whole set is under 3 cm).

Gait clips are parametric (`Gait`): planted stance, swing arc, hip bob and sway, spine counter-rotation,
and a small weapon pump. Action clips are pose keys blended with named eases (`smooth`, `in`, `out`,
`snap`), which is what gives the reload, the recoil and the deaths their timing.

## 5. Weapon and magazine

The weapon is a separate `.glb` with `Grip`, `Muzzle`, `Grip_Support` and `Mag_Socket` markers. In
Godot it is attached by `WeaponHolder` to the `RightHand` bone with
`WardenModel.GRIP_BASIS`/`GRIP_OFFSET` — the Blender `GRIP_R` transform re-expressed for the
exported node axes (columns are the node's +X, +Y and +Z in hand-bone space).

The magazine is a node inside the weapon scene, authored in the weapon's own axes. On the `mag_out`
event `WardenModel` places it in the left hand's frame (and re-places it every frame, from `_process`
as well as physics, so it never trails the fist), using `MAG_BASIS`/`MAG_OFFSET`: the same
re-expression of the rig's `MAG_L` socket for the exported node axes, with the magazine running down
the fingers. On `mag_in`/`mag_seat` it returns to the weapon. The reload clips animate the left hand
along the `Mag_Socket` path, so the magazine and the fist travel together; the smoke suite checks the
magazine's axis lines up with the hand's fingers, not that it is merely nearby.

The officer's ID chip (`Chip_Handover`, `Chip_Pull`) is a real prop: `WardenModel` instances
`assets/props/chip/chip.glb` into the left hand on `chip_out`/`chip_pull` and frees it on
`chip_taken` or when the clip ends, so the hand is never offered empty.

Reload events: `mag_out`, `mag_in`, `mag_seat`, plus `bolt` on the empty reload.

## 6. Rebuilding

```sh
# 0. offline checks (no Blender): reach, ground contact, muzzle above the floor, finiteness
python3 art/scripts/validate_warden_animations.py

# 1. Actions + .blend + animation .glb + manifests
blender -b --python art/scripts/build_warden_animations.py -- --validate

# 2. Godot libraries + AnimationTrees (headless)
GODOT=godot game/tools/run_tool.sh build_warden_anim_graph

# 3. Checks
GODOT=godot game/tests/run_smoke_tests.sh
```

The Blender build is re-entrant: it rebuilds every Action from the catalogue on each run. `--arch`
builds one archetype, `--only` one clip, `--no-build` re-exports from the saved `.blend`, and
`--validate` re-evaluates every Action inside Blender against the Python forward kinematics (worst
mismatch over the set: 0.00000 m).

Each archetype exports its own `.glb`; the exporter is set to `export_animation_mode=ACTIONS`, so the
build isolates one archetype's rig and Actions before exporting (all four rigs share
SkeletonProfileHumanoid bone names, and an unisolated export writes all 200 clips into every file).

## 7. The graph

```
AnimationNodeStateMachine
├── locomotion   BlendTree: speed (BlendSpace1D) -> walk / jog / run (BlendSpace2D, 8-way)
├── crouch       BlendTree: move (BlendSpace2D: crouch idle + F/B/L/R)
├── aim          Aim_Idle
└── one-shots    fire, fire_burst, reload, reload_empty, raise, lower, melee_butt,
                 hit_front, hit_back, stagger, flinch_aim, knockdown, get_up,
                 death_collapse, death_blown_back, + the archetype's behaviour states
```

Blend parameters are the same paths Sentinel uses:

| Parameter | Meaning |
|---|---|
| `parameters/locomotion/speed/blend_position` | 0 idle, `walk_speed/run_speed` walk, its mid-point jog, 1.0 run (speed ÷ archetype `run_speed`); the points come from each `combat/archetypes/*.tres`, so a WARDEN walking at its own `walk_speed` (0.48-0.53 of run) plays the walk cycle |
| `parameters/locomotion/{walk,jog,run}/blend_position` | direction, +Y forward, +X the model's left |
| `parameters/crouch/move/blend_position` | direction while crouched |

### AI wiring

`EnemyAgent` instantiates the archetype scene, so every WARDEN now carries a `WardenModel`, and
`CombatAnimation` stops applying its placeholder bone poses when a real graph is present (the
combat contract — durations, hit frames, `finished` — is unchanged). `WardenModel` then:

- maps `EnemyBrain.state` to a graph state (`guard`/`investigate`/`advance`/`flank` → locomotion,
  `hold_cover` → crouch, `peek_and_fire`/`anchor`/`gunfight`/`snipe` → aim, `call_reinforcements` →
  `alert_call`, `recover` → aim, `reassessing` → aim);
- lets the role own its beats: the GUNNER anchors into `suppress` and advances into
  `brace_advance`, the MARKSMAN snipes from `crouch_settle`, the SCOUT flanks at `sprint_flank`;
- mirrors `CombatAnimation.current_action()` into one-shots: `fire` → `fire` (a `fire_burst` every
  third shot on the gunner), `reload`/`reload_empty` → the matching reload, `hit_react` →
  `flinch_aim` when aiming and `hit_front` otherwise, `death` → `death_collapse`;
- drives the locomotion blends from the agent's velocity and crouch flag every physics frame.

## 8. Animation events

| Event | Fired by | Meaning |
|---|---|---|
| `footstep` | locomotion, turns, staggers, landings | foot plant for audio and dust |
| `fire` | `Fire`, `Fire_Burst` | muzzle frame — flare, tracer, shell |
| `recoil` | `Fire` | the frame the kick peaks |
| `mag_out` / `mag_in` / `mag_seat` | `Reload`, `Reload_Empty` | magazine detaches / seats / is slapped home |
| `bolt` | `Reload_Empty` | charging handle |
| `hit` / `impact` | melee, hit reactions, knockdowns | contact frame |
| `ground` | knockdown and deaths | body meets the floor |
| `call` | `Alert_Call` | the officer's shout |
| `chip_pull` / `chip_out` / `chip_offer` / `chip_taken` | `Chip_Handover`, `Chip_Pull` | the ID chip beats |
| `brace`, `settle`, `shoulder`, `hand`, `vault`, `land` | role beats and traversal | gameplay hooks |

## 9. Verification

- `art/scripts/validate_warden_animations.py` — all 200 clips, every frame: hands never leave the
  slots, feet never sink, the muzzle never points through the floor, nothing goes non-finite.
- `game/tests/warden_animation_suite.gd` (inside `run_smoke_tests.sh`) — per archetype: the library
  loads, every manifest clip exists with ≥20 bone tracks and its event count, the walk/run blend
  spaces carry all eight directions, the crouch space five points, a one-shot takes control and hands
  it back (the tree reports clip names, not state names, so this is the check that catches a stuck
  `_busy`), every tree state is reached, the weapon socket rides `RightHand` with the grip basis, and
  the magazine leaves the weapon for the left hand on `mag_out`, aligned down the fingers, returning
  on `mag_in`.
- `game/scenes/test/warden_lab.tscn` — the human check: pick an archetype (1-4), page states (`,` `.`
  `ENTER`), steer the blend (arrows, shift+1..3, `C`), or script a still:
  `godot --path game res://scenes/test/warden_lab.tscn -- arch=gunner state=reload at=0.45 view=left-close shot=/tmp/out.png`.

## 10. Adding clips or another archetype

Add a `Clip` to the catalogue (or extend a generator), add or copy a `Profile` in `PROFILES`, and
rebuild both passes. A new archetype also needs: an entry in `ARCHES`, `PREFIX` and `ROLE_STATES` in
`game/tools/build_warden_anim_graph.gd`, a scene in `game/scenes/enemies/`, and its id in
`game/tests/warden_animation_suite.gd`.
