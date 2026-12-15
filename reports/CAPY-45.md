# CAPY-45 — Killshot's crouch set, and the animation tree that was not playing anything

**Outcome:** Killshot's 13 crouched states are authored, exported and wired natively; his library
resolves every clip his own animation graph names; and the tree actually plays them again, which it
had stopped doing entirely. The RIFLE_AIM reach is fixed and every stance holds its weapon at the
2 mm gate. One defect outside this lane is still open: the first-person sight picture does not
centre, because the rifle's sight markers put the sight camera on the wrong side of the rear
element. Numbers and evidence below.

**Commits on main:** `1847cd7` (crouch set, sole plane, leg-IK pairing), `b997e81` (library root,
graph drivers, scene clobber, RIFLE_AIM seat), `1d90f28` (ui smoke clip-count floor), plus the merge
of `15f9a59`. Main is at `1d90f28`.

## What shipped

### The crouch set

`art/scripts/killshot/ks_anim_crouch.py` authors the 13 states the shared state machine named and
Killshot's library lacked — crouch idle, crouch walk, the eight crouch strafes, the five combat
crouch states, the two turns and the two transitions — at 30 fps, root motion off, measured against
`docs/locomotion-standard.md`:

| | Killshot crouch | Sentinel crouch | Standard |
|---|---|---|---|
| duty factor | 0.71 | 0.73 | 0.55–0.80 |
| step length | 0.48 m | 0.50 m | — |
| planted sole travel | < 25 mm | — | < 40 mm |
| hip travel | 22 mm | 20 mm | — |
| crown height | inside 1.20 m capsule | — | — |

The crouch holds RIFLE_HIGH (`CROUCH_CARRY`) with a braced armed variant (`CROUCH_COMBAT`): with
the chest folded ~32° a low carry sat the muzzle on the floor, which the pose sheets caught.

### The gait engine underneath it

Three solver defects had been baking into every clip since the engine landed, and they are what made
the crouch unwatchable rather than the crouch itself:

1. **`leg_ik` wrote thigh, shin and foot pose matrices back to back**, so the shin solved against the
   *previous* thigh. The boot landed up to half a metre from its target (asked for an ankle at
   0.203 m, got 0.746 m; a walk whose soles never came within 50 mm of the floor, 182 mm of slip per
   step). Fixed with a depsgraph update between the three assignments.
2. **The foot pitch sign was inverted** (`radians(-foot_pitch)` → `radians(foot_pitch)`), which
   planted the boot through the floor by the roll angle.
3. **The shared standard placed ankles over a 0.23 m sole stack while Killshot's boot is 0.192 m**,
   so he skated by `(0.23−depth)·sin(pitch)` on every roll. `GaitSpec` now takes `sole_depth`, with
   `sole_for()` / `ankle_height(pitch, sole)` and a uniform sole plane. Sentinel and the rest measure
   exactly as before.

`ks_11_build_animations.py` now purges every `KS_` action before the builders run: the `.blend` was
exporting four stale pre-IK strafe actions (F/FL/B/BL) that no code rebuilt, which was the backpedal
whose feet sat 40 mm underground. All eight directions are baked now.

### The wiring, which was worse than the brief said

The brief asked for the library to resolve natively and for a per-runner "plays its own library"
assertion. Measuring the live player instead of the resources turned up a bigger defect:

- **His animation tree resolved no clips at all.** His stance clips lived in the scene's `stance`
  sub-library while the root library was the retargeted set, and `AnimationMixer.get_animation`
  only looks in the root: `get_animation("KS_Rifle_Aim")` returned null, `AnimationPlayer` never
  advanced, and Killshot stood in a static pose in game — locomotion, aim and all. His own 95-clip
  library is the scene's root library now; the retargeted set is the `shared` sub-library.
- **Two blend spaces had no writer.** `blend/aim_rifle` and `blend/crouch_loco` were never set by
  anything, so the aim clip and the crouch walk could not play however correct the graph was.
  `killshot_animation_tree.gd` drives them from the aiming condition and the speed parameter now, and
  the aim space spans its full 0..1 range (the aim clip used to sit at 0.5 with half the space
  unused).
- **`build_runner_models.gd` was overwriting `scenes/characters/killshot.tscn`** on every library
  rebuild, putting Sentinel's shared machine back over CAPY-46's own tree. It keeps an authored scene
  instead. This is the third instance of the same regression class, so it is also asserted now: the
  killshot and ui smoke suites both read the library the scene's own player carries, and the killshot
  suite resolves every clip the scene's tree names against **all** of its libraries.
- `build_runner_models.gd` also died at load on a GDScript parse error (`var path :=` inferring off
  an untyped `duplicate()`), which is very likely how the previous library went stale.

### RIFLE_AIM's reach

The lane's five presentation failures traced to this stance, and the measurement was exact: the
stock sat 20 mm too far back, buried in the chest plates, so `_hold`'s block-escape pushed the rifle
out to the arm's full stretch and the firing hand landed **30.6 mm** short of the grip with the
elbow **2.3°** from straight. Reseating the stock 20 mm closer (`ks_anim_bases.py`) gives:

```
PASS RIFLE_AIM  R elbow= 19.5deg reach=0.99 err=0.2mm  L elbow= 68.4deg err=0.2mm
                gaze_vs_bore= 15.5deg grip_z=1.58  muzzzle pitch=+10deg
VALIDATE all stances hold their weapon
```

## Review

An independent `anthropic/claude-opus-5-5` reviewer checked the poses against the standard and the
other two runners. It confirmed hands on the gun within **0.0 mm** in all 19 crouch clips, the muzzle
never below 1.035 m, duty 0.71 against Sentinel's 0.73, step 0.48 against 0.50, hip 22 mm against
20 mm, and transitions landing exactly on the idle pose. It found two defects in my own sheets
(`crouch_set.png` in reverse row order because Blender's pixel buffer is bottom-up; both creep strips
showing the same frame five times because every shot wrote one filename) and four pose defects:
gaze 15–17° below the horizon against Sentinel's −5° and Neuromancer's −7°; the left inside knee
within 9 mm of the floor in Strafe_L/Combat_L (12 of 18 frames under 80 mm) from a 0.30 m knee splay;
transitions digging the rear toe in up to −35 mm for 16 of 17 frames; and pivots hopping with both
boots off the floor and finishing 24° of yaw off idle. All six are fixed: the Head layer takes
−10°·fold, `CROUCH_KNEE_OUT` went 0.30 → 0.16, `crouch_transition` interpolates pitch per frame and
solves `ankle_height` from it, and the pivot keeps the pivot boot down, peels the drag boot 0.020 m
and windows the twist by `sin(pi·t)**0.85` so it nets to zero. The re-shot sheets show the corrected
rows and five distinct creep frames.

## Verification on main (`1d90f28`)

```
killshot_test.gd            307 checks green
ui_smoke_test.gd            293 checks, 0 failures
shipping_test.gd            104 checks, 0 errors
smoke_test.gd               2593 checks, 1 failure (see gaps)
ks_09_validate.py           VALIDATE all stances hold their weapon
build_runner_models         killshot keeps 18 of his own clips; library 100 clips
build_killshot_anim_graph   95 of 95 clips, every clip resolves against his own rig
```

## Gaps, honestly

- **The first-person sight picture does not centre, and it is not this lane's file.** With the tree
  alive the aim servo now converges instead of saturating — `the chest leads the camera onto the
  sights` passes — but `tests/run_weapon_presentation.sh` still fails six alignment checks: the rear
  element projects 12,323 px off centre while the front element is 528 px off (4.2 px apart at the
  hip FOV). Those numbers say the sight camera is seated on the wrong side of the rear element: the
  optical axis (`front − rear`) runs backwards relative to the bore, so `eye_point(relief)` puts the
  eye in front of the rear sight. The markers are authored in `art/scripts/weapons/wp_sights.py`
  (rear at body-space y −0.092, front at −0.674); one of those two ends needs swapping or the model's
  forward needs flipping. Owner: the weapon-presentation thread.
- **`rounds damage the WARDEN (100.0 -> 100.0)` fails on main, and it failed on `15f9a59` before this
  lane landed.** Reproduced in a clean worktree at `15f9a59`, so it is not this work; it sits with
  the weapon or combat thread.
- **Six locomotion findings remain on Killshot's standing set**, unchanged by this pass and all
  pre-existing: `KS_Loco_Jog` L/R foot pops 6.2 mm, `KS_Loco_Run` L foot on the ground 5% of the
  cycle (expected ≥29%) and R foot pops 8.2 mm, `KS_Loco_Sprint` L foot pops 12.5 mm,
  `KS_Loco_Crouch_Strafe_B` R foot pops 15.2 mm. All but the run contact are inside the 25 mm
  per-step gate. The run contact is a real defect — a foot that plants for 5% of a run cycle reads as
  a limp — and it is in the standing set, not the crouch set this lane owned.
- **His graph names 20 clips where the shared machine named 90-odd.** The crouch set is in the
  library and resolves, but his own blend tree only uses crouch idle and crouch walk: the eight
  crouch strafes, the five combat crouch states, the two turns and the two transitions are authored
  and unused until his tree grows the states to play them. Worth a follow-up with the thread that
  owns his tree.
- **`scenes/characters/killshot.tscn` is CAPY-46's file and I changed two lines of it** — which
  library is the root and which is the sub-library — because without that his tree resolves nothing.
  Same for `killshot_animation_tree.gd` (the two blend drivers) and `build_killshot_anim_graph.gd`
  (the space span). Flagged for their review; the alternative was landing a character who does not
  animate.

## Graft feedback

- `graft radar` → `No overlaps between live grafts.` and `graft integrate killshot-crouch` landed 18
  commits cleanly, but the first attempt failed with `landed 0 commits: main is checked out in Root,
  so its working tree would fall behind; land elsewhere with --onto, or pass --update-checkout`. The
  message is good; the default is surprising for the one obvious workflow (Root on main, landing into
  main).
- `graft integrate` reports `note: no test gate ran: set [integrate] test in graft.toml to test before
  landing`. The crew's rule is to run the animation suites on the merged tree before landing, and
  that is exactly what a gate is for — worth a default `test` key in the scaffold.
- A graft does not inherit the Root's fetched `origin/main`: after fetching in `/workspace/sector44`,
  `graft integrate` inside the graft still merged an 80-minute-old main and silently missed three
  commits, including the one that fixed an InputMap error I was about to chase. `git fetch` has to be
  run inside the graft too. `radar` and `integrate` should probably fetch first, or the docs should
  say so loudly.
- The binary `.blend` conflict on merge is unavoidable, but nothing tells you which side to take.
  Taking `origin/main`'s and rebuilding every action from the merged scripts is the only safe answer,
  and it cost an 11-minute rebuild to learn.
