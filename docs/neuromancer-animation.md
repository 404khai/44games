# Neuromancer animation pipeline

The third runner's animation set, built the same way as Sentinel's
([animation-pipeline.md](animation-pipeline.md)): a Python catalogue is the source of truth, a
Blender build turns it into Actions and an animation `.glb`, and a Godot tool turns that into an
`AnimationLibrary` plus the `AnimationTree` state machine. Re-running either build reproduces every
clip.

What differs is what the animation has to respect. He has no gun and no cloth: his set is about
**devices** (a cyberdeck on a forearm cradle, a tablet on the hip) and **stealth** (cloak, cyber
sight, a dagger with a backstab). So instead of a cape simulation, the rig module carries device
frames, and the hands are posed *onto* the kit rather than near it.

## 1. Files

| Path | Role |
|---|---|
| `art/scripts/neuromancer_anim_rig.py` | Rig maths: FK, two-bone IK, foot roll, hand frames, **device holds** (deck dock ↔ chest station, tablet, dagger) |
| `art/scripts/neuromancer_anim_catalogue.py` | **Source of truth.** Every clip, its frames, looping, events and pose keys |
| `art/scripts/build_neuromancer_animations.py` | Blender build: Actions, `.blend`, `.glb`, manifest, `--validate` |
| `art/scripts/neuromancer_attachments.py` | Prints the `BoneAttachment3D` child transforms for the scene, and measures how far the stow clips miss their mounts |
| `art/scripts/render_neuromancer_animations.py` | EEVEE pose sheets **with the kit in hand**, at the lowest sample count that reads |
| `art/blender/neuromancer_animations.blend` | Delivery file: the rig with every Action, fake-user tagged |
| `game/assets/characters/neuromancer/animations/neuromancer_animations.glb` | Runtime animation set (skeleton + 102 clips, no mesh) |
| `game/assets/characters/neuromancer/animations/neuromancer_animations.json` | Manifest: clip name, group, frames, duration, loop flag, event track |
| `game/assets/characters/neuromancer/animations/neuromancer_animation_library.tres` | Godot `AnimationLibrary`, remapped tracks + baked method tracks |
| `game/scenes/characters/neuromancer_animation_tree.tres` | `AnimationNodeStateMachine` (48 states) |
| `game/scenes/characters/neuromancer.tscn` | Model scene: glb, AnimationPlayer/Tree, seven kit mounts |
| `game/scripts/characters/neuromancer_model.gd` | The animation brain: state driving, kit swaps, trigger consumption, event signals |
| `game/tools/build_neuromancer_anim_graph.gd` | Godot build: library + graph from the `.glb` + manifest |
| `game/scenes/test/nm_anim_lab.tscn` | Review stage: runner, orbit camera, a key for every state, live kit toggles |
| `game/tests/neuromancer_anim_suite.gd` | Smoke checks: every clip, every state, the parameter contract, the grips |

## 2. Action naming

`Neuromancer_<Group>_<Name>[_<Variant>][_<Direction>]`, PascalCase. Direction suffixes are
`F, B, L, R, FL, FR, BL, BR`; variants are `_Soft`, `_Hard`, `_Idle`, `_Hip`, `_Forearm`.

| Group | Clips |
|---|---|
| Locomotion | `Neuromancer_Idle`, `Walk_{F,B,L,R,FL,FR,BL,BR}`, `Jog_*`, `Run_*`, `Sprint_*`, `Crouch_Idle`, `Crouch_{F,B,L,R}`, `Turn_{L,R}`, `Start`, `Stop`, `Stop_Hard` |
| Traversal | `Jump_Start`, `Airborne`, `Land_Soft`, `Land_Hard`, `Vault`, `Mantle`, `Ledge_Hang_Idle`, `Climb_Up`, `Sprint_Slide`, `Freefall_Spread`, `Freefall_Dive`, `Thruster_Burst` |
| Devices | `Deck_Deploy`, `Deck_Work`, `Deck_Flinch`, `Deck_Stow`, `Tablet_Open`, `Tablet_Idle`, `Tablet_Walk`, `Tablet_Run`, `Tablet_Close` |
| Cyber sight | `Sight_Activate`, `Sight_Scan`, `Sight_Cast`, `Sight_Release`, `Sight_Lower` |
| Cloak | `Cloak_Activate`, `Cloak_Move`, `Cloak_Break`, `Cloak_Stun` |
| Dagger | `Dagger_Draw`, `Dagger_Idle`, `Dagger_{Walk,Jog}_{F,B,L,R}`, `Dagger_Slash`, `Dagger_Backhand`, `Dagger_Stab`, `Dagger_Block`, `Dagger_Block_Impact`, `Dagger_Backstab`, `Dagger_Stow_Hip`, `Dagger_Stow_Forearm` |
| Tendril lash | `Tendril_React`, `Tendril_Fire`, `Tendril_Retract`, `Tendril_Idle` |
| Reactions | `Hit_Front`, `Hit_Back`, `Stagger`, `Knockdown`, `Get_Up`, `Death_Front`, `Death_Back` |

Every clip is **in place** (the root bone never translates), **30 fps**, **root motion off**, and
authored against the shared `SkeletonProfileHumanoid` skeleton, so the set retargets onto the other
runners the way theirs retargets onto him.

### His gait

Killshot is the heavy end of the cast and Sentinel is the armoured end; the Neuromancer is the
quiet one. Against Sentinel's tables: shorter strides, quicker cadence (walk 2.0 m/s over 20 frames,
jog 3.0 over 16, run 4.5 over 14, sprint 7.2 over 11 — his own `CharacterDefinition` speeds, so the
graph's blend points land on the pace each clip was authored at and the feet do not skate), a lower
bob (18 mm at a walk versus 26 mm), less arm swing (85 mm versus 110 mm), and **toe-first contacts** — the stance phase starts at a +6°
ball contact instead of a heel strike, which is what makes him sound different in the world. His
weight sits forward: +2.5° hips pitch and +3.4° spine pitch in the idle, and the left forearm is
carried up around the deck cradle so his hands are on his kit even at rest.

## 3. How a clip is authored

A clip returns a **body state** per frame: hips, spine/chest/neck/head, one ankle target per foot,
one wrist target per hand (finger direction + palm normal), finger curl, and four device scalars:
`deck_pos` (forearm cradle 0 → chest station 1), `deck_hl` / `deck_hr` (how much each hand is on the
deck's grip bars), `deck_tap` (the right hand off the bar, on the key field), `tab_blend` (hip
holster 0 → off hand 1).

`solve_devices()` is a second pass after the body is posed, and it is the reason the hands land
exactly:

- the deck's world frame this frame is `blend(dock_world, station_world, deck_pos)`, where the two
  ends come from the `Deck_Dock` and `Deck_Deploy` bones' *current* world transforms, so a deck on
  the chest follows a pitching chest;
- each engaged hand is solved onto its grip bar taken from that frame (`hand_on_deck`), blending its
  IK target and orientation by the engagement amount, so a hand leaving the deck for the keys
  (`tap_frame`) is one continuous blend rather than a pop;
- the tablet and the dagger are posed *the other way round*: `tablet_hand()` and `dagger_hand()`
  place the hand so the device's own frame lands where it should, which keeps the runtime
  `BoneAttachment3D` transforms valid by construction.

`--validate` re-evaluates every Action inside Blender and compares nine bone heads against the
Python FK; the current set matches to 0.00000 m.

## 4. Rebuilding

```sh
scripts/setup-cloud-toolchain.sh                                       # once per machine
blender --python art/scripts/build_neuromancer_animations.py -- --validate \
    --report game/assets/characters/neuromancer/animations/neuromancer_animations.json
blender -b --factory-startup -P art/scripts/neuromancer_attachments.py  # attachment numbers
game/tools/run_tool.sh build_neuromancer_anim_graph
game/tests/run_smoke_tests.sh
```

`--report` is not optional when the clip set changes: the manifest is what the Godot graph build
reads for each clip's loop flag and event track, so a build without it exports the clips but leaves
the manifest (and therefore every new clip's loop mode and events) stale.

The Blender build writes one `.glb` with the armature and all 102 Actions, no mesh, 10.9 MB. Every
bone is keyed on every frame, which is what keeps the baked IK and device holds exact.

## 5. The graph

```
AnimationNodeStateMachine (48 states)
├── locomotion    BlendTree: speed (BlendSpace1D) -> walk/jog/run/sprint (BlendSpace2D, 8-way)
├── crouch        BlendTree: move (BlendSpace2D: crouch idle + F/B/L/R)
├── tablet        BlendTree: speed (idle / walk / run with the slab in the off hand)
├── dagger_move   BlendTree: speed -> dagger walk/jog (4-way each)
├── dagger_block  loop
├── deck          Deck_Work loop (the two-handed working pose)
├── sight         Sight_Scan loop
├── cloak         Cloak_Move loop
├── tendril_fire  Tendril_Fire loop (the wires are out; the port is open)
├── tendril_idle  Tendril_Idle loop (stowed: the device is home and the arm has settled)
├── melee         BlendTree: variant (AnimationNodeTransition, 4 cuts)
└── one-shots     jump, land_soft, land_hard, vault, mantle, slide, hang, climb, thruster,
                  deck_deploy, deck_flinch, deck_stow, tablet_open, tablet_close,
                  sight_activate, sight_cast, sight_release, sight_lower,
                  cloak_activate, cloak_break, cloak_stun, dagger_draw, dagger_slash,
                  dagger_block_impact, dagger_stow_hip, dagger_stow_forearm,
                  hit_front, hit_back, stagger, knockdown, get_up, death_front, death_back,
                  tendril_react, tendril_retract
```

The two tendril one-shots and the two tendril loops are what the lash drives: `Tendril_React` is the
outreach that presents the open port, `Tendril_Fire` the live hold while the cables are out,
`Tendril_Retract` the recoil as they reel in, and `Tendril_Idle` the stowed idle the arm settles
into. The device itself (the port opening, the wires) is solved geometry, not clips: see
[neuromancer-tendrils.md](neuromancer-tendrils.md).

Blend spaces are driven with `blend_position`; directions are unit vectors where **+Y is forward and
+X is his left** (`left_sign` is measured off the skeleton at runtime). Blend speeds are
`speed / sprint_speed`: idle 0.0, walk 0.278, jog 0.417, run 0.625, sprint 1.0 (and the tablet
blend uses the same walk and run points).

### Parameter contract

The same locomotion hook as the other runners (`ThirdPersonCharacter.anim_param_speed`) plus the
parameters the hacking layer already writes (`docs/hacking-contracts.md` §5):

| Parameter | Type | Meaning |
|---|---|---|
| `parameters/locomotion/speed/blend_position` | float | 0 idle → 1 sprint (the controller writes it) |
| `parameters/locomotion/{walk,jog,run,sprint}/blend_position` | Vector2 | 8-way direction, +X his left, +Y forward |
| `parameters/crouch/move/blend_position` | Vector2 | crouch 4-way |
| `parameters/tablet/speed/blend_position` | float | tablet locomotion speed |
| `parameters/dagger_move/speed/blend_position` | float | dagger locomotion speed |
| `parameters/dagger_move/{dagger_walk,dagger_jog}/blend_position` | Vector2 | dagger 4-way |
| `parameters/air/blend_position` | float | airborne → takeoff |
| `parameters/freefall/blend_position` | float | spread → dive |
| `parameters/conditions/melee` | bool | the dagger swing (consumed, then cleared) |
| `parameters/conditions/block` | bool | raise the guard |
| `parameters/conditions/dagger_draw`, `…/dagger_stow` | bool | blade out / away |
| `parameters/conditions/cyber_sight`, `…/cyberdeck`, `…/tablet`, `…/cloak`, `…/tendril` | bool | enter that ability's stance |
| `parameters/melee/variant/transition_request` | String | the cut: `slash`, `stab`, `backstab`, `backhand` |

`parameters/conditions/*` are real advance-condition parameters on the state machine's transitions,
so writing one moves the graph even if nothing else is listening; `NeuromancerModel` also consumes
each one (acts, then clears it) so the state is driven once, not latched. Godot nests advance
conditions under `conditions/` and rejects `/` inside a condition name, which is why the flat names
above are exactly the paths the hacking layer uses.

`weapons/dagger.gd` writes `parameters/melee/variant` (int) for gun-rigs; for this rig it also
writes `parameters/melee/variant/transition_request` when the tree has it, because an
`AnimationNodeTransition` takes its input by name.

### Controller hook

### One-shots versus held states

`play()` is for clips that finish: it takes the model busy and hands control back on
`animation_finished`. A **looping** clip never emits that signal, so the held states — `slide`,
`hang`, `dagger_block` — are travelled to like a base state and left by whatever turns them off
(`is_sliding`, `parkour.hanging()`, a lowered guard, a swing). `melee` is a one-shot *chapter*: one
state, four cuts, and its `animation_finished` returns the model to the dagger stance. The smoke
suite asserts both halves ("a one-shot hands control back", "the sprint slide is a held state, not a
busy one-shot"), because a looping clip behind `play()` wedges the whole brain.

`NeuromancerModel._ready()` points the controller's `anim_param_speed` export at
`parameters/locomotion/speed/blend_position`, then drives state travel from the controller's own
floor / crouch / vault / thruster signals and from the kit toggles. The level or the hacking layer
can either call the model's methods (`set_decked`, `set_tablet`, `set_sight`, `set_cloak`,
`draw_dagger`, `stow_dagger`, `melee`, `backstab`, `hack_traced`) or write the trigger parameters —
both land in the same place.

## 6. Animation events

| Event | Fired by | Meaning |
|---|---|---|
| `footstep` | locomotion, starts/stops, landings | foot plant for audio |
| `deck_release` / `deck_station` | `Deck_Deploy` | the clamp lets go / the deck is on the chest station |
| `deck_dock` | `Deck_Stow` | the deck is home on the forearm |
| `deck_work` | `Deck_Work` | the working loop starts |
| `trace` | `Deck_Flinch` | a hack was traced — the flinch beat |
| `tablet_hand` / `tablet_hip` | `Tablet_Open` / `Tablet_Close` | the slab is in the hand / back on the hip |
| `dagger_hand` | `Dagger_Draw` | the blade is out of the scabbard |
| `dagger_hip` / `dagger_forearm` | the two stows | the blade is home |
| `hit` / `block` / `takedown` | the cuts, block impact, backstab | blade contact frame (`blade_hit(phase)`) |
| `impact` | hit / knockdown reactions | body impact frame |
| `sight_on` / `sight_off` / `charge` / `discharge` | the sight clips | the optical mode's beats |
| `shimmer` / `cloak_on` / `collapse` | the cloak clips | shell on, steady, broken |
| `thruster` | `Thruster_Burst` | the burst flares |
| `tendril_port` / `tendril_fire` / `tendril_retract` / `tendril_stow` | the tendril clips | the port opens / the cables leave / they reel in / the device is home |
| `plant` | vault / mantle / climb | hand plant |

`blade_hit`, `device_event` and `state_changed` are the model's signals; gameplay, VFX and AI listen
there rather than to clip names.

## 7. Kit mounts

Seven `BoneAttachment3D`s under `Model/NM_Rig/Skeleton3D`, exactly one of each kind visible:

| Node | Bone | Child | Numbers from |
|---|---|---|---|
| `DeckDock` | `Deck_Dock` | `cyberdeck.glb` | `deck_rel()[0]` |
| `DeckStation` | `Deck_Deploy` | `cyberdeck.glb` | `deck_rel()[1]` |
| `TabletHip` | `Tablet_Holster` | `tablet.glb` | `tablet_rel()[0]` |
| `TabletHand` | `LeftHand` | `tablet.glb` | `tablet_rel()[1]` |
| `DaggerHand` | `RightHand` | `dagger.glb` | `dagger_grip("R")` |
| `DaggerHip` | `Hips` | `dagger.glb` | the modelled scabbard |
| `DaggerForearm` | `Deck_Dock` | `dagger.glb` | derived from the stow clip's own event frame |

The transforms are the **relative** frame of the device in bone space, computed
`inv(bone_rest) @ device_world_rest`. Because the glTF axis conversion is applied to both terms, the
same numbers work unchanged inside Godot. `art/scripts/neuromancer_attachments.py` prints them
ready to paste, and prints the misses: the hip stow lands the blade 7 mm from the modelled scabbard,
and the forearm mount is derived from the stow clip so the swap has nothing to pop.

## 8. Verification

- `game/tests/run_smoke_tests.sh` runs `neuromancer_anim_suite.gd` from `smoke_test.gd`: all 102 clips
  load with >20 bone tracks, lengths and loop modes match the manifest, every clip carries exactly
  its event tracks, all 48 tree states are reached in order, the `BoneAttachment3D`s move the kit on
  the event frames, the trigger parameters exist and land in their states (and are cleared), and —
  the end-to-end check — **both hands sit within 10 cm of the deck's real grip markers** while the
  deck is at the chest station.
- `game/scenes/test/nm_anim_lab.tscn` is the human check: orbit camera, a key for every state, live
  kit toggles (deck / tablet / sight / cloak / dagger), and a status line that prints which mounts
  are out.
- Renders: `blender -b --factory-startup -P art/scripts/render_neuromancer_animations.py -- --clips
  Neuromancer_Deck_Work --frames 4 --views 3q,side,pov --out /tmp/nm-sheets`. The renderer instances
  the shipped prop GLBs at the pose's own device frames, so the sheets show the kit in hand. On the
  crew's GPU-less cloud machine an EEVEE frame costs **4.5 s at 360×500 with 6 samples** and
  **7.6 s at 460×640 with 8 samples**; render a handful of frames per check, never a reel.
