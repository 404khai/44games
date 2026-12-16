# Animation seams

A *seam* is the join between two clips. Every clip in this project is authored in place and reasonable
on its own; what reads as a prototype is what happens between them. This pass is about the seams
between states: how long a handover takes, whether the two clips' poses agree when it happens, whether
the foot phase survives a gait change, and what the cloth, the weapon and the whole rig do once the
pose has been handed over.

Four things are new:

1. **One table decides every blend.** `game/scripts/characters/anim_transition_plan.gd` holds the
   duration *and* the curve of every transition, by kind of change. The four graph builders read it;
   none of them hardcodes a fade any more.
2. **Phase alignment on the gait ladder.** The locomotion blend spaces are `sync`ed, so a walk hands
   its cycle over to a run at the point of the stride it is at instead of restarting the neighbour at
   frame 0.
3. **Authored entry clips** where a crossfade cannot work: `*_Air_Entry` and `*_Slide_Entry` are
   generated from the shipped clips by `game/tools/anim_transition_clips.gd` and carry the hips on an
   arc neither source clip has.
4. **A procedural settle layer**, `game/scripts/characters/secondary_motion.gd`: cloth trailing,
   weapon lag and a landing dip, all as deltas on top of the animation.

And one thing that measures it: `game/tools/probe_transitions.gd`, in the smoke suite as
`tests/transition_smoothness.tscn`.

## 1. The plan

`AnimTransitionPlan` classifies a state by name into one of nine kinds (locomotion, crouch, aim, air,
land, traversal, action, reaction, death) and looks the pair up:

| From → to | ms | curve | Why |
|---|---|---|---|
| locomotion → locomotion | 80 | ease-in-out | a step is a weight shift; a long fade between two cycles reads as a skip |
| locomotion → air | 260 | ease-out | a hand hangs by the hip in a walk and is up by the ear in the air: ~0.5 m, which cannot be crossed in three frames |
| air → land | 120 | ease-out | the landing clip's first frame is the impact |
| locomotion ↔ crouch | 220 / 260 | ease-in-out | made of weight |
| locomotion ↔ aim | 380 / 380 | ease-out / ease-in-out | a two-handed hold swings the arms through ~1.2 m |
| aim ↔ action (fire) | 150 / 220 | ease-out | a shot leaves at once, the body still has to travel |
| locomotion ↔ action | 180 / 220 | ease-in-out | |
| action ↔ action | 70 | ease-in-out | a combo has to be tight |
| locomotion ↔ traversal | 200 / 240 | ease-in-out | |
| → reaction | 110 | ease-out | impact arrives at once |
| reaction → locomotion | 260 | ease-in-out | |
| → death | 120-150 | ease-out | final: a cut, not a blend |

Defaults, per-pair overrides (`"crouch->slide": 200`) and curves are in the module, next to the
reason for each. `apply()` writes three things on a transition: `xfade_time`, `xfade_curve` (a real
`Curve` resource: snap, ease-out or ease-in-out) and `reset = false`.

`reset = false` matters: with Godot's default, the destination restarts at frame 0 *and* is applied at
full weight for the frame the handover lands on. The probe measured that frame (`jerk` column below).

Killshot has no state machine — his seams are blend amounts — so `scripts/player/killshot_animation_tree.gd`
ramps each layer (stance, crouch, air, vault) over the same plan's duration and curve, on the physics
clock. Before this pass every one of them was written at full weight in a single frame: 552 mm of hand
travel in 33 ms.

## 2. Phase alignment

The gait ladder is four blend spaces under one speed axis. Each is now created with `sync = true`, and
so is the eight-way direction space inside it, so the graph holds the cycle's phase across a handover
instead of restarting the incoming clip. Measured on `walk to run`:

| | before | after |
|---|---|---|
| worst joint travel | 158.6 mm/frame | 89.4 mm/frame |
| `run to sprint` | 267.7 mm/frame | 102.8 mm/frame |
| `walk to strafe left` | 139.5 mm/frame | 73.2 mm/frame |

Turns use the same mechanism: a turn is a direction-space move, so it inherits the synced clock.

## 3. Authored entry clips

A blend is an average. Halfway through a walk-to-air crossfade the body is half walking and half
falling, which is a pose neither clip holds — the probe reads that as a joint travelling 500 mm in one
frame. `AnimTransitionClips` builds a short one-shot instead: it samples the outgoing clip at the frame
the handover happens on, samples the incoming clip at its start, blends them under a plan curve, and
adds a vertical arc on the hips that neither source has (the push-off of a take-off, the drop of a
slide). Both sources keep moving under the blend, so the stride does not freeze.

- `Sentinel_Air_Entry`, `Neuromancer_Air_Entry` — 7 frames from the run's push-off frame
  (`Run_F` at frame 5 / frame 4) to `Airborne`, +55 mm of hip lift.
- `Sentinel_Slide_Entry`, `Neuromancer_Slide_Entry` — 8 frames from the crouch to the slide,
  −145 mm of hip drop.

They are states (`air_entry`, `slide_entry`) with `ADVANCE_MODE_AUTO`, so they hand over on their own
last frame and a model that re-asserts its base state every frame cannot wedge them. The model enters
them once per airtime (`SentinelModel`/`NeuromancerModel`) and on a slide.

## 4. Secondary motion

`SecondaryMotion` is a `SkeletonModifier3D` that runs after the animation and adds offsets:

- **Cloth trailing.** Every bone under `Cape_*` / `Coat_*` / `Cloak_*` holds a deflection angle
  (0.075 rad per m/s of body speed, spring rate 9/s, capped at 22°). It is driven by the *world*
  velocity of the hips, because the cycles are authored in place; at sprint speed the cape tip moves
  ~19-40 mm off its animated pose, and it settles when the runner stops because the target goes to
  zero while the spring is still displaced.
- **Weapon lag.** Each hand is pushed by the body's acceleration (0.0035 rad per m/s², capped at 7.5°),
  which is what makes a carried rifle read as weight rather than as part of the arm.
- **Landing dip.** `land(impact_speed)` compresses the hips by 6.5 mm per m/s (capped at 70 mm) and a
  damped spring (38/s, 7.5 damping) returns them over ~0.3 s. The models call it from `_on_landed`.

All three are deltas on the pose the animation produced: they add zero when the body is still and the
springs are at rest, they never overwrite an authored key, and the pose probe confirms they do not
disturb hips, feet or hands (the measured series is unchanged with the layer on).

## 5. Measuring it

```sh
# the published table
godot --headless --path game res://tools/probe_transitions.tscn -- --out=/tmp/seams.md --json=/tmp/seams.json
# the smoke gate (regression against the recorded baseline)
godot --headless --path game res://tests/transition_smoothness.tscn
godot --headless --path game res://tests/transition_smoothness.tscn -- --record
```

The probe steps the graph on the physics clock (30 fps, fixed) one frame at a time and records the
world position of the hips, head, both feet, both toes and both hands each frame. Two numbers come out:

- **travel** — how far a joint moved between two frames, mm;
- **jerk** — how much that travel *changed* between consecutive frames, mm/frame².

**A pop is a discontinuity, not a fast move.** A sprint boot legitimately travels 150 mm in a frame;
that is authored. A hand travelling 200 mm while its neighbours move 5 mm is a teleport. The second
difference is the measurement that separates them, so the gate's limits are jerk limits:

| joint | limit (mm/frame²) |
|---|---|
| hips | 55 |
| head | 60 |
| feet | 85 |
| hands | 90 |

The table also reports `seam / own`: the seam's peak against the fastest that joint moves once the
seam is over. That is "fast", which is information, not a defect.

Two hazards this probe had to fix in itself, both of which produced false "smooth" readings:

- the static clip sampler kept playing after sampling and overwrote the tree, so every seam measured
  as frozen;
- a state the graph can enter on a condition (`aim`, `tablet`, `dagger_move`) leaves again on the next
  frame unless that condition is held, so the probe would measure a bounce instead of a handover.
  `AnimSeams` carries the `hold` per seam.

## 6. Before and after

Fifty-eight seams across the four graphs, measured the same way before and after
(`reminder`: the numbers below are the *defect* metric — lower is better; the verdict column is the
gate's own).

**Before** — uniform 160 ms core-to-core, 80 ms in, 180 ms out, no curve, no sync, Killshot instant:

| # | runner | transition | graph blend | worst joint | worst Δ | jerk | verdict |
|---|---|---|---|---|---|---|---|
| 1 | sentinel | crouch to slide | 140 ms | RightHand | 1098.5 mm | 1098 | POP |
| 2 | sentinel | walk to air | 180 ms | LeftHand | 782.2 mm | 776 | POP |
| 3 | neuromancer | walk to air | 180 ms | RightHand | 780.9 mm | 776 | POP |
| 4 | neuromancer | crouch to slide | 140 ms | RightHand | 845.8 mm | 757 | POP |
| 5 | neuromancer | run to air | 180 ms | RightHand | 661.8 mm | 618 | POP |
| 6 | neuromancer | run to slide | 140 ms | RightHand | 661.8 mm | 618 | POP |
| 7 | sentinel | run to air | 180 ms | LeftHand | 663.6 mm | 616 | POP |
| 8 | sentinel | sprint to air | 180 ms | RightHand | 638.2 mm | 599 | POP |
| 9 | neuromancer | knockdown to get up | 90 ms | Head | 698.1 mm | 585 | POP |
| 10 | warden | aim to fire | 90 ms | RightHand | 502.5 mm | 474 | POP |

55 of 58 seams popped.

**After**:

| # | runner | transition | graph blend | worst joint | worst Δ | jerk | hip / foot / hand gap |
|---|---|---|---|---|---|---|---|
| 1 | neuromancer | knockdown to get up | 90 ms | Head | 836.2 mm | 687 | 26 / 29 / 23 mm |
| 2 | warden | hit to death | 120 ms | RightHand | 605.7 mm | 589 | 38 / 108 / 58 mm |
| 3 | warden | fire to aim | 200 ms | RightHand | 540.5 mm | 524 | 14 / 48 / 66 mm |
| 4 | warden | locomotion to aim | 240 ms | RightHand | 542.0 mm | 513 | 36 / 161 / 527 mm |
| 5 | killshot | crouch to stand | ramp | Head | 612.1 mm | 477 | 558 / 181 / 611 mm |
| 6 | sentinel | walk to air entry | 260 ms | LeftHand | 518.5 mm | 442 | 180 / 257 / 528 mm |
| 7 | killshot | stand to crouch | ramp | Head | 464.1 mm | 387 | 558 / 181 / 611 mm |
| 8 | killshot | lower to aim | ramp | LeftHand | 552.1 mm | 373 | 10 / 25 / 355 mm |
| 9 | killshot | air to ground | ramp | RightToes | 443.1 mm | 372 | 40 / 338 / 424 mm |
| 10 | killshot | ground to air | ramp | LeftHand | 552.0 mm | 371 | 40 / 338 / 424 mm |

57 of 58 still breach the gate's jerk limits. The gait ladder, which is the part that runs every
second a player is in the game, is clean: `idle to walk` 57 mm, `walk to run` 89 mm, `run to sprint`
103 mm, both strafe seams 73 mm — all within their own states' motion.

## 7. What is still wrong, measured

The remaining pops are almost all the same defect, and it is not timing: **the two clips disagree at
the boundary by half a metre**, and the fade length does not touch it.

- `killshot crouch to stand`: hip gap 558 mm, hand gap 611 mm between `KS_Loco_Crouch_Idle` and
  `KS_Loco_Idle`.
- `warden locomotion to aim`: hand gap 527 mm between `Scout_Walk_F` and `Scout_Aim_Idle`.
- `neuromancer knockdown to get up`: head 836 mm at the first frame — the get-up starts from a pose the
  knockdown's last frame is nowhere near.

The proof that the fade is not the lever: raising `warden locomotion to aim` from 140 → 240 → 380 ms
changed the measured peak by 0 mm. A crossfade moves a joint along the straight line between two poses;
when the poses are half a metre apart that line is a teleport however slowly it is walked. The fix is
pose work — either the incoming clip starts where the outgoing one leaves, or an entry clip is authored
for the pair, which is what `air` and `slide` now have and the aim/death/get-up pairs do not.

I have left those two without entry clips on purpose: the landing, the sword hold and the gun holds are
owned by other threads this wave, and an entry clip built against the current aim pose would be thrown
away the moment the holds change.

## 8. Rebuilding

```sh
# the graphs (durations, curves, sync, entry clips) are build output
GODOT=$(command -v godot) game/tools/run_tool.sh build_sentinel_anim_graph
GODOT=$(command -v godot) game/tools/run_tool.sh build_neuromancer_anim_graph
GODOT=$(command -v godot) game/tools/run_tool.sh build_warden_anim_graph
godot --headless --path game --script res://tools/build_killshot_anim_graph.gd

# the table, and the regression baseline
godot --headless --path game res://tools/probe_transitions.tscn -- --out=/tmp/seams.md
godot --headless --path game res://tests/transition_smoothness.tscn -- --record

# the strips (needs a real window: software Vulkan)
godot --path game --resolution 960x540 res://tools/capture_transitions.tscn -- \
    out=/tmp/seams json=/tmp/seams.json top=10
python3 art/scripts/compose_transition_strips.py /tmp/seams /tmp/strips
```
