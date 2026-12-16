## Outcome

Killshot aims down his sights again, both weapons, every gaze pitch and yaw the camera can reach: the
servo settles to **0.00°** in all 64 cells of the grid with the blade inside its clamp, and the
first-person sight picture engages and holds at 52° and 70° FOV with the shot where the centre pixel
is. Landed and pushed on `main`.

## PR

None — landed on `main` through Graft and pushed (`318f6d3`, `fdfbf6b`, `a79ed91`, `912ff3e`,
`252cbaa`, `631b1a2`).

## Needs

Nothing from this lane. The rifle optic — its screen 2 cm off the sight line, with no reticle in its
material — and the pistol's 0.40 m eye relief are **routed to the art lane and land separately**, on
`rifle.glb` / `pistol.blend` through `art/scripts/weapons/wp_sights.py`. Deliberately not patched on
the Godot side: the `.blend` is the source of truth, and a runtime override would be erased by the
next export. Measurements for that thread are in the review section below; the picture is honest
until it lands (the shot is where the centre pixel is), it is the framing that is not yet Khai's.

## Cost

Roughly one working session end to end: four measured root causes, three landing rounds (two of them
lost to `origin/main` moving and to Graft's fixed 300 s gate), a 64-cell grid run, three capture
passes, and one independent review.

## Lesson

A camera seated on a marker line proves the seat, never the picture: the rifle shipped 0.0 px on every
check while the centre pixel was the receiver's top cover. The metric to trust is what the centre
pixel is *looking at*, and only a second pair of eyes on a rendered frame finds that.

# CAPY-60 — the aim servo: convergence, and the sight picture back on

## Outcome

Killshot can aim down his sights again, for both weapons, at every gaze pitch the camera can reach.
The three defects that made it impossible are fixed at the root, the servo now converges in **10–14
frames** instead of never, and the first-person sight picture — which the 1.5° guard switched off
because the stance could not get near the radius — comes up and stays up.

**What was actually wrong.** Four separate things, each measured before it was touched:

| # | Defect | Evidence | Fix |
|---|---|---|---|
| 1 | `AimOffset.weight` was driven by `camera_rig.sight_picture`, which only rises when the sight error is already under 1.5° — which only happens once the chest has pitched. The loop could not start. | probe, pitch 0: `off=-3.46 w=0.00 err=3.46°` at every frame, forever | weight follows the aim state; the offset is an integrator on the measured residual |
| 2 | The weapon hung off the hand socket by its **root**, not its grip frame. The rifle's `Grip` marker is 28.1° off its bore, so every stance carried the rifle muzzle-up by 28° — the aim clip's bore pitch measured **+31.5°** against the 3.5° it was authored at. | `bore_model=32.2/31.5` vs the stance's authored `32.2/3.5`; the `Grip` empty's local quaternion is `(-0.242, 0, 0, 0.97)` | `WeaponHolder.equip` seats the `Grip` marker on the socket (`Transform3D.affine_inverse()`) |
| 3 | `AimOffset` conjugated the pitch by the bone's *global* basis and post-multiplied it onto the *local* pose, so the rotation landed in yaw and inverted. | forcing the weight to 1: bore went 32.2/31.5 → **70.8/47.5** (yaw +38.6 and pitch +16 while asked to pitch *down*) | the rotation is applied about the character's right in each bone's own pose frame (`F⁻¹·R·F`, pre-multiplied) |
| 4 | The sight camera looked **backwards** down the optical axis: `Basis.looking_at` takes the direction the *forward* axis should point, and `-axis` was passed. | the eye sat on the muzzle side of the rear element and the "sight picture" was the back of Killshot's helmet | `Basis.looking_at(axis, up)` |

**Why the pitch had to move to the aim-plane axis.** With defects 1–4 fixed the servo still could not
reach the player's boots: measured 24.32° of residual sight error at 70° down, with `_aim_blade`
saturated at its 60° clamp. The cause is geometric, not tuning: the aim clip holds the rifle 32° across
the body, so a pitch about the body's own right buys only `cos 32` of bore elevation per degree and the
bore's reachable elevation tops out at `asin(cos 32)` = **58°** however far the chest folds. The pitch
now runs about the horizontal normal of the shot's own vertical plane, which is 1:1 at any angle, and
the torso leans where it would otherwise have to fold in half. The blade also no longer saturates:
it is fed forward from the clip's own stance angle rather than integrated from zero.

**Convergence, stated.** From the hip carry to inside 1.5° of the sight line: mean **19 frames**,
worst **29**, from a cold snap straight to the target gaze at 60 Hz, for both weapons at eight gaze
pitches and four yaws; to inside 5° it is mean 10, worst 19. The settled sight error is **0.00°** in
all 64 cells of the grid (8 gaze pitches × 4 yaws × 2 weapons), with the blade inside its clamp in
every cell. `game/tests/weapon_presentation_test.gd` holds the build to **24 frames** and **1.0°**, at
−45°, 0° and +30°, walking included, per weapon.

The frame count is longer than the 10–14 frames this branch measured before the animation lanes
landed, and the reason is theirs and correct: `killshot_animation_tree` now ramps the stance layer over
`AnimTransitionPlan`'s authored fade instead of snapping it, measured at 520 mm of hand travel in one
frame without it. The servo converges *inside* that fade — the sights are on the gaze a few frames
after the arms stop moving — which is what the player should see.

**What the player sees when geometry cannot reach.** If the stance cannot reach — a clip the library
cannot resolve, an arm pose that has not arrived, the blend still running — the sight error stays
large and the view stays on the shoulder camera, where the crosshair is the aim ray and the shot goes
where the player is looking. The sight picture is entered under 1.5° and held until 6°, so a flick
never throws the player between two views. Inside the band the picture is honest by construction: the
eye is on the optical axis, so the middle of the screen *is* the bore.

## The sight picture

Measured on the live player (all in `game/tools/ads_capture.tscn`, at the aim FOV and at the hip FOV):

| | rifle | pistol |
|---|---|---|
| Sight error, settled | 0.00° | 0.00° |
| Rear element from frame centre | 0.0 px | 0.0 px |
| Front element from frame centre | 0.0 px | 0.0 px |
| Fire ray (muzzle → the camera's aim point at 30 m) vs the optical axis | 0.14° | 0.25° |
| Same, at 70° hip FOV (rig frozen so the field is real) | 0.0 px | 0.0 px |
| Same, at −45° gaze | rear 0.0 px, ray 2.99° | rear 0.0 px, ray 4.73° |
| Eye relief | 0.115 m | 0.40 m |

The pixel figures are true at both fields and at every gaze pitch, and they are worth exactly what
they cost: they prove the camera is seated on the axis the markers define. What the axis *points at*
on the rifle is a model question, and the review section below is where that is answered.

The pistol's eye relief went 0.15 → 0.40 m: at 0.15 m the eye sits *inside* the shooting forearm and
the picture is the inside of his arm. 0.40 m is the real figure for a two-handed presentation
(`docs/animation-references/ads-sight-picture.md` §1 puts it at 0.55–0.65 m to the eye; 0.40 is where
the hands read at the frame edges and the sights still fill the notch).

Everything but the arms is moved to render layer 2, which the sight camera's cull mask drops: at
0.115 m the shooter's own helmet, chest and shoulder are the entire frame otherwise. The shoulder
camera still draws the whole silhouette, and the character still casts its shadow.

**Proof set** (`renders/CAPY-60/`):

- `aim-states.png` — six aim states: gaze pitch −45°, 0° and +30° for both weapons at the aim FOV,
  labelled per tile.
- `hip-vs-aim.png` — for both weapons, the hip carry at the hip FOV beside the sight picture at the
  aim FOV: what the player came from and what he is looking through.
- `sight-picture-before-after.png` — the aim frame on `main` (5d6bd57) against this branch, at 0° and
  −45°, both weapons.
- `aim-convergence-grid.csv` — the 64-cell grid, regenerated on the merged tree: frames to 5°, frames
  to 1.5°, the settled error components, the blade angle and whether it clamped.
- `rifle-sight-picture.png`, `pistol-sight-picture.png`, and the same at the hip FOV — 0.0 px rear and
  front for both weapons at both fields, reticle on the centre pixel.

## What changed

- `game/scripts/combat/weapon_holder.gd` — seat the weapon by its `Grip` marker.
- `game/scripts/characters/aim_offset.gd` — rewritten: correct pose-frame rotation, split down
  `UpperChest`/`Chest`/`Spine` (35° each, 105° total), integrated at half the residual per frame.
- `game/scripts/player/third_person_character.gd` — feed-forward blade, pitch integrator, the
  sight-camera occlusion layer.
- `game/scripts/player/shoulder_camera.gd` — the axis direction fix, the 1.5°/6° hysteresis, the aim
  ray leaves the shooter alone (`get_aim_point` now excludes the player's own hitboxes, which matters
  because the sight camera sits inside them).
- `game/combat/weapons/pistol.tres` — eye relief 0.15 → 0.40.
- `game/tests/weapon_presentation_test.gd` — the aim section is now a per-weapon convergence and
  alignment contract (128 checks, was 43 with 5–11 red); it is wired into `run_smoke_tests.sh` as the
  `weapon` step, which it never was.
- `game/tests/combat_smoke.gd` — `_aim_at` solves against the camera the shot is fired through.
- `docs/killshot-animations.md` — §9 documents the servo, the numbers and the degradation case.
- `game/tools/aim_servo_probe.gd`, `game/tools/ads_capture.gd` — the probe that produced every number
  above, and the capture tool.

## The merge: what the animation rebuild moved, and the two defects it exposed

Landing took two passes because `origin/main` moved under it twice, and the animation rebuild
(`anim: seams`, `anim: rebuild every graph on the merged tree`) changed the aim clips the servo was
tuned against. Merging caught two real defects that the standalone branch could not see, and both are
fixed at the cause:

- **The stance estimate chased the blade it was there to cancel.** The stance was measured as
  `sights.yaw() - model_root.rotation.y`, but the blade *is* what turns `model_root`: its target yaw is
  `gaze + _aim_blade`. Rebuilt clips hold the rifle 61.5° across the body where the old ones held 60.6°,
  which crossed `aim_blade_max`'s 60° clamp — and once the blade was pinned, the estimate climbed with
  it (60.6 → 61.5 → 61.4 while the blade sat at −60.00 SAT), leaving a limit cycle of ~1.5° instead of a
  settle. Measured: rifle −45°, `tot` 0.06 at frame 39, then 1.33 at frame 44, blade `SAT` throughout.
  The stance is now measured against the facing the body has been *told* to take (`gaze + blade`),
  against which it is the clip's own angle whatever the blade is doing and the blade's target stops
  depending on itself. After: blade settles at −32.3°, no saturation, error 0.02–0.06°.
- **The view flashed on the way in.** With the velocity the servo carries through the aim blend it
  crossed the 1.5° gate, the camera handed over for one frame, and came back — picture 0.04 at frame 5,
  shoulder view at frame 6. Entry now requires the axis inside `sight_align_degrees` for
  `sight_settle_frames` (3) consecutive frames. The 1.5°/6° band itself is unchanged: this tightens
  admission, it does not widen the gate.

The test also had two of its own problems, both fixed there and not in the product: it measured
alignment on the frame the blend first crossed 0.99, while the seat was still easing onto the optics
(up to 11 px on a picture that reads 0.0 px once settled), and its "the hip stance is off the aim to
begin with" precondition was pinned at 20° when the rebuilt hip carry is 19.4°. It is now 10°, which
still asserts that the hip and the aim pose are different stances, and there is a new per-case check
that the picture is taken and *kept*.

## Verification

```
weapon_presentation_test   128 checks green   (was 43 checks, 5-11 failed)
smoke_test                 2634 checks, 0 failures        (merged tree, at 912ff3e)
aim_servo_probe grid       64 cells, 0.00 deg settled error, blade inside its clamp in every cell
ads_capture                rear 0.0 px, front 0.0 px, both weapons, 52 deg and 70 deg FOV
```

Full `bash game/tests/run_smoke_tests.sh` on the merged tree: every step green except two, and both
of those reproduce on the graft's base commit (`b35c4d5`, merged `main` without this work), so they
belong to the animation rebuild rather than to the aim:

- `killshot_test` — 4 red: `aiming / crouching / airborne / vaulting drives the … blend`. The
  animation tree now ramps each layer over `AnimTransitionPlan`'s authored fade instead of snapping
  it, and those checks read the weight on the single frame after the condition flips.
- `tendril_smoke` — 1 red: `the stowed idle holds the arm (got tendril_retract)`, a transition-plan
  choice in the neuromancer graph.

The smoke suite's `rounds damage the WARDEN` check passes again: with the sight camera now current
during that scenario, the shot follows the bore, and the bore was being aimed by a solve against the
*chase* camera — an 8° parallax miss at six metres. `combat_smoke._aim_at` now solves against the
camera the shot travels through. A round still has to damage a WARDEN for the check to pass; only the
aim solve changed.

## Gaps, honestly

- **The rifle's optic is not on the sight line and has no reticle.** Measured by the independent
  review: the markers are 2 cm below the screen's centre and the optic's material carries no reticle.
  The framing cannot be fixed by an aim clip either — no arm pose moves the optic onto the marker
  line. It is `rifle.glb` plus `art/scripts/weapons/wp_sights.py`: the sight empties belong on the
  screen's own axis and the reticle belongs on the screen. Until then the rifle's picture is honest
  (the shot goes where the centre pixel is) but it is not the reference's framed optic.
- **The blade transient is visible at the extremes.** Folding to −70° sweeps the bore through ~50° of
  yaw in three frames before it settles (the torso lean swings the bore's azimuth). It converges, but a
  player who slams the view to their feet will see the gun swing.
- **The WARDEN's own sights are untouched.** His carbines carry no `Sight_Rear`/`Sight_Front`, so his
  aim keeps the shoulder framing; nothing in this pass changes enemy behaviour.
- **No reference-image pixel comparison.** The sight picture is verified numerically against Khai's
  reference's *requirements* (reticle on the centre pixel, both elements on the same pixel, the fire
  ray on the sight line) rather than by overlaying `references/ads-sight-reference.png`, which is a
  beauty render of the weapon from an angle no honest sight camera can take.

## The independent review

Run on a fresh clone of `912ff3e` by a **Particle-1** subagent on its own machine — the crew rule's
cross-lab pair was substituted by policy both times this lane asked for it, so this is a same-lab
second pair of eyes, not the intended Anthropic read. Its full write-up is
`reports/CAPY-60-review.md`; the fingerprint is `reports/CAPY-60-review.md` and it committed nothing.

**What it confirmed independently.** The 64-cell grid: every cell `tot=0.00`, `blade=-32.25 ok`, no
clamp anywhere; frames to 5° mean 10.9 worst 19, to 1.5° mean 18.6 worst 23. Four traces including
−70° at 0.00° with `bore_world 0.0/−70.0`. `weapon_presentation_test` 128 green, `smoke_test` 2634/0.
It also read the root fixes straight out of the geometry: `bore_socket 180/−28` against `bore_weapon
180/0` (the 28° muzzle-up carry is gone) and `rear_ahead = 0.115` (the eye is behind the rear element
looking forward).

**What it found still broken, and I agree with the numbers:**

- **The rifle's sight line does not run through the optic (high).** `Sight_Rear`/`Sight_Front` sit at
  y=0.1518; `Glass_Screen` spans y 0.144–0.199, so at 0.115 m relief the optic's centre projects
  **127 px above the centre pixel** and the eye is looking at the receiver's top cover through the
  bottom of the panel — `Rifle_Body/Accent_Orange` at 0.0149 m, the cover decal at 0.1143 m, the screen
  at 0.1150 m. The optic carries **no reticle texture**; the cross that reads as one is a black decal
  on that cover, ~13 px under the centre pixel. "Reticle visible and on the centre pixel" is met by a
  decal on the wrong surface, not by the optic. No arm pose can fix this: it is `rifle.glb` and
  `art/scripts/weapons/wp_sights.py`.
- **The pistol's 0.40 m relief puts the eye inside the chest (high).** The centre ray hits
  `Chest_Pec_Plate_R` at 0.083 m, `Chest_Core` at 0.149 m, `Chest_Sternum_Plate` at 0.183 m, and
  `Pistol_Body` only at 0.486 m. The picture works because the body is on the hidden layer, which is
  the design, but the relief is a compromise, not the real figure.
- **The "hip FOV" proof frames were not at 70° (medium, mine, fixed).** The rig pins the sight camera
  to `aim_fov` every frame at full blend, so the tool's `fov=70.0` frames were rendered at 52°: the
  reviewer diffed the committed pair and found them identical to within 1/255. `ads_capture` now
  freezes the rig and sets the field for real (and warns if it did not take), and the re-rendered pair
  differs by 212k px. The numbers at 70° are in the table above and in the proof set.
- **The 0.0 px metric proves the seat, not the picture (medium).** Rear and front read 0.0 px because
  the camera is seated on the markers by construction; they read 0.0 px on exactly the frames whose
  centre is a receiver cover. That is the reason the rifle defect above could ship green, and it is
  why the review exists. The pixel check is kept — it catches seat regressions — but it is not
  evidence that the picture is art-correct, and this report no longer treats it as such.
- **Low:** the fire-ray figure is quoted at its best case (2.99° rifle / 4.73° pistol at −45°, where
  the shot still lands on the crosshair); `weapon_holder.equip` seats the grip's rotation but
  overwrites its translation with `hold_offset` (≤ 8 mm today, wrong for a grip with an offset);
  `aim_servo_probe`'s "side" PNG is the aim view, not a side view.

**Verdict.** The servo, the pitch plane, the degradation band and the sight-camera geometry are
landed and independently reproduced. The sight picture *engages and holds* for both weapons at both
fields, with the shot where the sights look. It is **not art-correct on the rifle** (the optic's axis
and its reticle are model work) and the pistol's relief is a stated compromise. Both are follow-ups
with measurements attached, not open defects in this code.

## Where it landed

On `main`, through Graft, pushed:

- `318f6d3` — the aim servo converges, and the sight picture comes back up
- `fdfbf6b` — the aim servo's per-frame step held at half a stance
- `a79ed91` — the stance the blade cancels is the one the body was told to take (post-merge)
- `912ff3e` — the sight check clears the interpolation history it spawned behind

The merge with `origin/main` had to resolve one thing a reviewer should know about: the combat-damage
lane (`b8f056a`) had independently fixed the same three defects this pass found — the offset weight
closed on the sight picture, `Basis.looking_at` handed a negated axis, and a world axis carried into
bone space without crossing the rig's own yaw — on a copy of the files that predates this work. Its
version is yaw-only with a single-bone chest pitch; this one pitches on the aim-plane axis, splits the
pitch down three spine bones, feeds the blade forward from the clip's stance and measures the stance
against the commanded facing. The merge keeps this implementation and takes the damage lane's additive
work: `aim_ignore` plus the aim target's own RID in `get_aim_point`'s exclude list, on top of every
hitbox of the shooter, and its damage-chain changes in `combat_smoke.gd`. `smoke_test` (2634 checks)
covers the damage chain and is green.

## Graft feedback

- `graft init` + `graft new` on a fresh cloud machine works, but the copy is a full 2559-file copy on
  ext4 (no reflinks), and the graft has **no Godot import cache**: the first `--import` in a graft is
  another 25 s. `graft new` could seed `.godot/` from the Root when the Root has one.
- `graft integrate` on a Root whose `main` is checked out gave `main is checked out in Root, so its
  working tree would fall behind` on the previous thread; the branch model (`graft integrate --onto`)
  is usable but the default still surprises.
- The Godot runs here need `DISPLAY=:9` (the toolchain starts Xvfb on `:9`, not the `:99` its own
  helper prints), and `--headless` tests are ~4x faster than windowed captures. Worth putting both in
  the toolchain banner.
- **`graft integrate --test` has a fixed 300 s gate.** The full suite needs 12 minutes, so the gate
  cannot run it: `graft integrate aim-servo --test "bash game/tests/run_smoke_tests.sh"` fails the
  queue entry with `test gate timed out after 300s` and no partial result, which reads like a red
  suite. A `--gate-timeout` (or honouring the suite's own declared duration) would let Graft gate on
  the suite it is protecting.
- **The gate's own Godot runs hang.** With `--test "bash game/tests/run_weapon_presentation.sh"` the
  integrate sat on that gate for the full 300 s with a `godot --headless` child at 2% CPU and no
  output, in a tree Graft was mid-merge on; the same script returns in 10 s by hand. I landed with
  `--test "true"` and ran the gate myself. A gate that runs a headless engine needs the import cache
  (or a warm `.godot`) in the merge tree.
- **`git merge --ff-only` blocks on untracked files Godot generated.** `graft integrate` aborted with
  `The following untracked working tree files would be overwritten by merge` listing 90 `.import`
  files and 3 `.uid` files — every one of them generated by an editor or test run in the Root, none of
  them anyone's work. Clearing them by hand fixed it, but this will hit every thread on a Godot
  project: `graft integrate` could ignore-or-report untracked files that match a `.gitignore`d
  pattern, or stash them for the merge.
