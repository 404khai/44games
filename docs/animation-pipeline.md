# Sentinel animation pipeline

Sentinel's animation set is generated from code, not hand-keyed: the catalogue is the source of
truth, a Blender build turns it into Actions and an animation `.glb`, and a Godot build turns that
`.glb` into an `AnimationLibrary` plus the `AnimationTree` state machine. Re-running either build
reproduces every clip byte for byte.

## 1. Files

| Path | Role |
|---|---|
| `art/scripts/sentinel_anim_rig.py` | Rig maths: FK, two-bone IK, foot roll, cape simulation, pose → bone basis |
| `art/scripts/sentinel_anim_catalogue.py` | **Source of truth.** Every clip, its frames, looping, events and pose keys |
| `art/scripts/build_sentinel_animations.py` | Blender build: writes the Actions, saves the .blend, exports the .glb and manifest |
| `art/scripts/render_sentinel_animations.py` | EEVEE pose sheets and silhouettes for review |
| `art/blender/sentinel_animations.blend` | Delivery file: the rig with every Action, fake-user tagged |
| `game/assets/characters/sentinel/animations/sentinel_animations.glb` | Runtime animation set (skeleton + 87 clips, no mesh) |
| `game/assets/characters/sentinel/animations/sentinel_animations.json` | Manifest: clip name, frames, duration, loop flag, event track |
| `game/assets/characters/sentinel/animations/sentinel_animation_library.tres` | Godot `AnimationLibrary` with remapped track paths and baked method tracks |
| `game/scenes/characters/sentinel_animation_tree.tres` | `AnimationNodeStateMachine` (the graph) |
| `game/scenes/characters/sentinel.tscn` | Sentinel model scene: glb, AnimationPlayer, AnimationTree, sword attachments |
| `game/scripts/characters/sentinel_model.gd` | The animation brain: state driving, sword swap, event signals |
| `game/scenes/test/anim_lab.tscn` | Review stage: character, orbit camera, a key for every state |
| `game/tools/build_sentinel_anim_graph.gd` | Godot build: library + graph from the .glb + manifest |
| `game/tools/capture_animations.gd` | In-engine reel recorder (PNG frames → MP4) |
| `game/tests/animation_suite.gd` | Smoke checks: every clip loads, every state is reached, events fire |

## 2. Action naming

`Sentinel_<Name>[_<Variant>][_<Direction>]`, `PascalCase`, no spaces — the manifest's `group` field
(locomotion, traversal, combat, reactions) is the machine-readable grouping, and the table below is
how those names read by purpose in Blender's Action list and in the graph builder. Direction suffixes
are `F, B, L, R, FL, FR, BL, BR`; variants are things like `_L1`, `_Hard`, `_Idle`, `_Start`:

| Group | Clips |
|---|---|
| Locomotion | `Sentinel_Idle`, `Sentinel_Walk_{F,B,L,R,FL,FR,BL,BR}`, `Sentinel_Jog_*`, `Sentinel_Run_*`, `Sentinel_Sprint_*` |
| Stance | `Sentinel_Crouch_Idle`, `Sentinel_Crouch_{F,B,L,R}`, `Sentinel_Turn_{L,R}`, `Sentinel_Start`, `Sentinel_Stop`, `Sentinel_Stop_Hard` |
| Traversal | `Sentinel_Jump_Start`, `Sentinel_Airborne`, `Sentinel_Land_Soft`, `Sentinel_Land_Hard`, `Sentinel_Vault`, `Sentinel_Mantle`, `Sentinel_Ledge_Hang_Idle`, `Sentinel_Climb_Up`, `Sentinel_Sprint_Slide`, `Sentinel_Freefall_Spread`, `Sentinel_Freefall_Dive` |
| Sword | `Sentinel_Draw`, `Sentinel_Sheathe`, `Sentinel_Combat_Idle`, `Sentinel_Combat_{Walk,Jog,Run}_{F,B,L,R}`, `Sentinel_Attack_L1..L3`, `Sentinel_Attack_Heavy_Overhead`, `Sentinel_Attack_Heavy_Thrust`, `Sentinel_Block_Idle`, `Sentinel_Block_Impact`, `Sentinel_Parry`, `Sentinel_Riposte`, `Sentinel_Dodge_Roll`, `Sentinel_Backstep`, `Sentinel_Takedown_Front`, `Sentinel_Takedown_Back` |
| Reactions | `Sentinel_Hit_Front`, `Sentinel_Hit_Back`, `Sentinel_Stagger`, `Sentinel_Knockdown`, `Sentinel_Get_Up` |

Every clip is **in place** (the root bone never translates; only the hips move), **30 fps**, and
**root motion off**. Looping clips are marked in the catalogue and get `loop=true` in the manifest,
`LOOP_LINEAR` in Godot; one-shots are `LOOP_NONE` and hand control back when they finish.

## 3. How a clip is authored

A clip returns a **body state** per frame: hips offset and rotation, spine/chest/neck/head angles,
one ankle target per foot (position, pitch, toe roll), one wrist target per hand (position, finger
direction, palm normal), finger curl, and the cape's wind. `sentinel_anim_rig.apply_body()`

- rotates the hips about the pelvis and builds the spine chain,
- solves each leg with analytic **two-bone IK** to the ankle target, knee pole forward and out,
- sets the foot's world orientation from `yaw/pitch/roll` and keeps the lowest **sole corner** on
  the ground (`ankle_height()`), so heel strike, flat foot and toe-off never sink or float,
- solves each arm with two-bone IK to the wrist and orients the hand from its finger direction and
  palm normal, so the sword hand is posed by the blade, not by guesswork,
- curls the 30 finger bones from a per-hand grip amount,
- runs the **cape simulation**: four 4-bone particle chains (Verlet, distance constraints, gravity,
  wind, torso/head collision) whose result is baked into `Cape_*` bone keys. Looping clips simulate
  three passes and keep the last, so the cloth loops with the walk.

Keyed clips are lists of complete body states blended with named eases (`smooth`, `in`, `out`,
`snap`), which is what gives the attacks their anticipation → contact → follow-through timing.

The sword is not part of the animation: the hand is posed so that the sword's `Grip` sits in the
fist, and the hip mount is a fixed bone attachment (see §7).

## 4. Rebuilding

```sh
# 1. Actions + .blend + animation .glb + manifest (visible Blender 5.3 session)
blender --python art/scripts/build_sentinel_animations.py -- --validate

# 2. Godot library + AnimationTree (headless, no editor needed)
game/tools/run_tool.sh build_sentinel_anim_graph

# 3. Checks
game/tests/run_smoke_tests.sh
```

`--validate` re-evaluates every Action inside Blender and compares nine bone heads against the
Python forward kinematics; a convention slip shows up as a metre-scale mismatch instead of a
subtle drift.

The Blender build writes one `.glb` holding the armature and all 87 Actions, no mesh, 11 MB — every
bone is keyed on every frame, which is what keeps the baked IK and cape simulation exact; turning on
`export_optimize_animation_size` would shrink it to a few MB at the cost of dropped keys. The
exporter is configured with `export_animation_mode=ACTIONS`, `export_force_sampling=True`,
`export_anim_slide_to_zero=True`, `export_yup=True`, 30 fps.

## 4b. The landing, as a standard

A landing is not a jump played backwards. The one thing that must not move is the feet: the boots are
planted on the frame the runner arrives and they stay there while the pelvis drops and the knees fold
above them. That is what makes it read as weight arriving rather than as a body falling over.

`game/scripts/cinematic/landing_stance.gd` is the intro's version of that rule, and the clip landings
follow the same three constraints:

| Constraint | The number | Where it comes from |
|---|---|---|
| Pelvis drop scales with impact speed | 0.17 m flared to 0.44 m burst-free (cinematic); 0.145 m soft / 0.27 m hard (clips) | The crouch geometry in [locomotion-breakdown.md](animation-references/locomotion-breakdown.md) §7: knee flexion is twice the thigh angle, so a 0.27 m drop is a 90° knee — the deepest landing that still reads as controlled |
| Feet planted and apart | 1.3× hip width on a soft landing, 1.7× on a hard one; 9 cm stagger soft, 26 cm hard | The same crouch section's base of support, and the contact poses: a landing has to be wider than the stance it lands out of |
| Torso forward, head up | spine folds 17° soft / 27° hard, chest takes another 40 % of that, and the neck and head pitch back 0.8× and 0.5× of it so the sight line stays on the ground ahead | The runner has to look where they are going; the sight line is the anchor the whole pose hangs off (§4 of the breakdown) |

The doors out of it are two: **the weapon comes in against the chest** with both hands solved onto it
(never flung wide, and never let go of), and **the recovery ends on the pose the idle clip stands in**,
so locomotion continues from the last frame of the landing without a pop.

## 5. Godot import

The `.glb` is imported by Godot 4.7 as a `PackedScene` with an `AnimationPlayer` whose clips are
named exactly like the Actions. `game/tools/build_sentinel_anim_graph.gd` then:

1. rewrites every bone track path from the imported skeleton to the character scene's skeleton
   (`Model/Sentinel_Armature/Skeleton3D:<Bone>`), so the library drives the model that is actually
   instanced in `sentinel.tscn`;
2. adds one **method track** per manifest event (calling `_anim_event(label)` on the model root);
3. sets `step = 1/30`, loop mode, and continuous update mode on position/rotation tracks;
4. saves the `AnimationLibrary` and builds the `AnimationTree` graph.

Re-run the tool after any animation rebuild; both `.tres` files are build output, not hand edits.

## 6. The graph

```
AnimationNodeStateMachine
├── locomotion        BlendTree: speed (BlendSpace1D) -> walk/jog/run/sprint (BlendSpace2D, 8-way)
├── crouch            BlendTree: move (BlendSpace2D: crouch idle + F/B/L/R)
├── air               BlendSpace1D: airborne (0.0) -> jump takeoff (1.0)
├── freefall          BlendSpace1D: spread (0.0) -> dive (1.0)
├── combat_move       BlendTree: idle + combat walk/jog/run, 4-way each
└── one-shots         jump, land_soft, land_hard, vault, mantle, slide, hang, climb, draw, sheathe,
                      attack_l1..l3, heavy_overhead, heavy_thrust, block, block_impact, parry,
                      riposte, dodge_roll, backstep, takedown_front, takedown_back, hit_front,
                      hit_back, stagger, knockdown, get_up
```

Blend spaces are driven with `blend_position`. Directions are unit vectors where **+Y is forward and
+X is Sentinel's left**; the eight-way clips sit on the compass points (diagonals at ±1, ±1). The
model measures whether the rig's left is +X (`left_sign`) from the skeleton itself, so the mapping
survives any axis-convention change in the exporter.

### Controller hook

`ThirdPersonCharacter` writes its speed into `parameters/locomotion/speed/blend_position`.
`SentinelModel._ready()` points the controller's `anim_param_speed` export at that path, so the
existing hook drives the graph with no controller change; speed 0 = idle, 0.27 = walk, 0.42 = jog,
0.62 = run, 1.0 = sprint (speed ÷ `sprint_speed`). Direction comes from the controller's velocity
projected into the model's basis; crouch and combat have their own blend spaces.

State travel is driven from `SentinelModel`: it reads the controller's floor/crouch/vault state each
physics frame, plays one-shots through `play()` (with a light-combo queue), and returns to the base
state on `animation_finished`.

## 7. Animation events

| Event | Fired by | Meaning |
|---|---|---|
| `hit` | attacks, riposte, takedowns | blade contact frame — `sword_hit(phase)` |
| `parry` | `Sentinel_Parry` | deflect frame — `sword_hit(&"parry")` |
| `block` | `Sentinel_Block_Impact` | guard contact — `sword_hit(&"block")` |
| `impact` | hit / knockdown reactions | body impact frame |
| `footstep` | locomotion, starts/stops, landings | foot plant for audio/VFX |
| `sword_hand` | `Sentinel_Draw` | the hand has the hilt: sword moves to the hand |
| `sword_hip` | `Sentinel_Sheathe` | the sword is home: sword returns to the hip |
| `settle` | `Sentinel_Idle` | cape settle beat |

`sword_hit(phase)` and `sword_event(event)` are what gameplay code listens to for hits, sword trails
and sparks (style guide §7: a 0.12 s arc ribbon, no sparkles).

## 8. Sword attachment and the grip contract

A hand is not a hook. The sword is held because four fingers wrap its cross-section and a thumb
opposes them, so the rig solves the fingers onto the hilt instead of bolting the weapon to a fist.
`art/scripts/grip_solve.py` owns that contract, and the animation, the render bridge and the engine
all read the same numbers:

| Quantity | Where |
|---|---|
| The hilt frame in the hand (X across the palm, Y the knuckle-bow side, Z up the hilt) | `grip_solve.hilt_in_hand()` |
| Grip stations on the weapon (`Grip`, `Grip_Support`, `Grip_Blade`, `Sheathe`, `Tip`) | `grip_solve.MARKERS`, and the empties in `sword.glb` |
| The finger wrap | `grip_solve.grasp()` |
| The section a hand at a given station closes on (hilt, or the blade past the ricasso) | `grip_solve.section_at_station()` |
| The weapon's collision volume (hilt, guard disc, bow, wing, hilt block, blade) | `grip_solve.weapon_depth()` |
| The sword root in hand-bone space, for Godot | `grip_solve.sword_in_hand()` |

A clip authors the **hilt** — where it sits, which way the blade points, which way the edge faces —
and the hand follows it, so the sword cannot drift out of the fist between keys. A two-handed key
places the hilt in the dominant hand *and* then puts the rear hand on it (`two_hand()`); placing only
the rear hand leaves the sword where the previous key left it.

The rear hand closes on whatever section its station gives it. On the pommel that is the 22 × 25 mm
hilt; at the half-sword station (`Grip_Blade`, 0.520 m from the `Grip`) it is the 19 × 47 mm blade,
so the fist opens to the flats and the thumb presses on one. That section, and the blade itself in
the collision volume, are what keep a half-sword grip from being solved as if the blade were a hilt. The grip contract's
reasoning and sources are in `docs/animation-references/sword-grip.md`.

The sword is instanced twice under `sentinel.tscn`; exactly one is visible:

| Attachment | Bone | Sword child transform (bone space) |
|---|---|---|
| `Model/Sentinel_Armature/Skeleton3D/SwordHand/Sword` | `RightHand` | `Basis(0.34202,0.939693,0, -0.939693,0.34202,0, 0,0,1)`, origin `(0.028191, 0.044739, -0.038)` |
| `Model/Sentinel_Armature/Skeleton3D/SwordHip/Sword` | `Hips` | `Basis(-0.853434,-0.520301,-0.030606, 0,0.058722,-0.998274, 0.5212,-0.851962,-0.050115)`, origin `(-0.185424, 0.630295, -0.144343)` |

The transform goes on the **sword child**, not on the `BoneAttachment3D`: an attachment without
`override_pose` copies the bone pose into its own transform every frame, so anything authored on it
is discarded (the sword then stands straight up out of the hips and crosses the fist perpendicular
to the blade). The attachment stays at identity and only names its bone.

Both numbers are `grip_solve.sword_in_hand("R")` and `inv(rest Hips) @ sheathed_frame()` printed with
`art/scripts/print_sword_attachments.py` — never hand-typed. The hip mount is the back sling (hilt
above the right shoulder, blade raked down across the mantle and outside it); a blade longer than the
arm cannot be drawn from a closed back scabbard, which is why the draw is authored as an
over-the-shoulder pull and why the corpus records the hip alternative it cannot use without a
scabbard mesh.

`SentinelModel.active_sword()` returns the live sword for trail attachment. The sword mesh itself is
authored blade along local `+Z`; the renders bridge that to the `+Y` grip convention with
`sentinel_anim_rig.SWORD_AXIS_FIX`.

### The weapon gate

`art/scripts/validate_sentinel_animations.py` fails the clip if, on any frame:

- either hand is more than **2 mm** off the marker it is holding — for the dominant hand that is the
  authored grip pose, not the hilt the hand itself derives (comparing those two is an identity), so
  an arm that cannot reach shows up instead of silently dragging the weapon with it,
- any finger bone is more than **1 mm** inside the weapon's collision volume,
- the guard disc, wing web or hilt block is inside the wrist or forearm,
- the blade comes within **2 mm** of the body capsules or the cape — carried or sheathed.

Known open item (16 Dec): the drawn-sword carry's hilt sits at the edge of the right arm's reach, so
the fist lands 3–15 mm short of its grip pose on a handful of frames of the `Combat_Walk_*` cycles.

The cape is simulated with the sword as a collider (`CapeSim.sword_capsules`), so the mantle lies over
the blade instead of through it; the check would be meaningless otherwise.

## 9. Cape

Four chains — `Cape_L_*`, `Cape_R_*`, `Cape_OuterL_*`, `Cape_OuterR_*` — are simulated in the build
(Verlet with gravity, per-clip wind, torso and head collision, ground clamp) and baked. Godot
therefore needs no spring bones for the cape, and its motion is deterministic and loop-safe. The
sheathed sword sits outside the cape on the back; the hip mount keeps the blade clear of the cape
and the left leg.

## 10. Verification

- `game/tests/run_smoke_tests.sh` runs `tests/animation_suite.gd`: every clip loads with >20 bone
  tracks, length matches the manifest, method tracks match the event list, every state in the tree
  is reached, the sword rides the right bones, and the sword swap responds to its events.
- `game/scenes/test/anim_lab.tscn` is the human check: orbit camera, a key for every state, live
  blend direction and speed (see the header of `anim_lab.gd`).
- Recordings: `godot --path game --resolution 1280x720 res://tools/capture_animations.tscn -- out=/tmp/reel reel=<locomotion|traversal|combat|reactions>`
  writes PNG frames per reel (needs a real window, not `--headless`); `art/scripts/compose_animation_sheets.py movie`
  muxes them into an MP4, because this machine's ffmpeg build has a broken libx265.

## 11. Adding clips or another runner

Add a `Clip` to the catalogue (or extend a generator), rebuild. For Killshot: build the same body
states against his rig — `rig_from_armature()` needs `SkeletonProfileHumanoid` bone names, which the
design brief already requires — export his own animations `.glb`, point
`build_sentinel_anim_graph.gd`'s constants at it (or copy the tool), and the same state machine
applies; only the sword/weapon attachments and clip prefixes differ.
