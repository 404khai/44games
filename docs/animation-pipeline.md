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

## 8. Sword attachment

The sword is instanced twice under `sentinel.tscn`; exactly one is visible:

| Attachment | Bone | Sword child transform (bone space) |
|---|---|---|
| `Model/Sentinel_Armature/Skeleton3D/SwordHand/Sword` | `RightHand` | `Basis(-0.373,-0.744,-0.554, -0.092,-0.565,0.820, -0.923,0.357,0.143)`, origin `(-0.331, -0.203, -0.068)` |
| `Model/Sentinel_Armature/Skeleton3D/SwordHip/Sword` | `Hips` | `Basis(-0.026,0.521,-0.853, 0.043,-0.852,-0.522, -0.999,-0.050,0)`, origin `(-0.17, 0.656, -0.30)` |

The transform goes on the **sword child**, not on the `BoneAttachment3D`: an attachment without
`override_pose` copies the bone pose into its own transform every frame, so anything authored on it
is discarded (the sword then stands straight up out of the hips and crosses the fist
perpendicular to the blade). The attachment stays at identity and only names its bone.

The hand transform is the **Grip**: sword `+Y` (blade) along the fist's index side, sword `+X`
(thickness) along the palm normal, origin in the palm. The hip transform is the **Sheath**: hilt
above the right shoulder, blade down across the back outside the cape. The draw clip reaches the hip
transform exactly on its `sword_hand` frame, so the swap is invisible. `SentinelModel.active_sword()`
returns the live sword for trail attachment. To recompute both transforms after a rig change, use
`sentinel_anim_rig.grip_transform()` and the `SHEATH_*` constants, then convert to Godot with
`P * inv(bone_rest) * M` where `P` is the -90 deg X turn between Blender's Z-up and Godot's Y-up
export frame. The sword mesh itself is authored blade along local `+Z`; the renders bridge that to
the `+Y` grip convention with `sentinel_anim_rig.SWORD_AXIS_FIX`.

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
