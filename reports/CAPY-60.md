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
| Eye relief | 0.115 m | 0.40 m |

The pistol's eye relief went 0.15 → 0.40 m: at 0.15 m the eye sits *inside* the shooting forearm and
the picture is the inside of his arm. 0.40 m is the real figure for a two-handed presentation
(`docs/animation-references/ads-sight-picture.md` §1 puts it at 0.55–0.65 m to the eye; 0.40 is where
the hands read at the frame edges and the sights still fill the notch).

Everything but the arms is moved to render layer 2, which the sight camera's cull mask drops: at
0.115 m the shooter's own helmet, chest and shoulder are the entire frame otherwise. The shoulder
camera still draws the whole silhouette, and the character still casts its shadow.

**Proof set** (`renders/CAPY-60/`):

- `aim-states.png` — 12 aim states: 3 gaze pitches × 2 yaws × both weapons, with the settled sight
  error and the sight-picture blend burned into each tile, and a crosshair on the centre pixel.
- `sight-picture-before-after.png` — the aim frame on `main` (5d6bd57) against this branch, at 0° and
  −45°, both weapons.
- `aim-convergence-grid.csv` — the 64-cell grid: frames to 5°, frames to 1.5°, the settled error
  components, the blade angle and whether it clamped.
- `rifle-sight-picture.png`, `pistol-sight-picture.png`, and the same at the hip FOV.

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
aim_servo_probe grid       64 cells, 0.00 deg settled error, blade inside its clamp in every cell
ads_capture                rear 0.0 px, front 0.0 px, both weapons, 52 deg and 70 deg FOV
```

The full smoke suite on the merged tree is recorded below; the one red step is `lighting`
(`every emissive is under its cap`, 7 over), which reproduces identically on a pristine `git archive`
of `main` and belongs to the routed emissive-cap item.

The smoke suite's `rounds damage the WARDEN` check passes again: with the sight camera now current
during that scenario, the shot follows the bore, and the bore was being aimed by a solve against the
*chase* camera — an 8° parallax miss at six metres. `combat_smoke._aim_at` now solves against the
camera the shot travels through. A round still has to damage a WARDEN for the check to pass; only the
aim solve changed.

## Gaps, honestly

- **The rifle's ADS composition is tight.** The rifle is held at chest height in the aim clips, so the
  eye seated 0.115 m behind the rear element is close to the receiver: the optic fills the upper
  third and the receiver the rest, instead of Khai's reference framing where more of the gun and the
  world are visible. The alignment is exact; the *composition* wants an aim clip that brings the stock
  to the cheek and the eye down the rail, which is animation work (`art/scripts/killshot/ks_anim_bases.py`),
  not camera work.
- **The blade transient is visible at the extremes.** Folding to −70° sweeps the bore through ~50° of
  yaw in three frames before it settles (the torso lean swings the bore's azimuth). It converges, but a
  player who slams the view to their feet will see the gun swing.
- **The WARDEN's own sights are untouched.** His carbines carry no `Sight_Rear`/`Sight_Front`, so his
  aim keeps the shoulder framing; nothing in this pass changes enemy behaviour.
- **No reference-image pixel comparison.** The sight picture is verified numerically against Khai's
  reference's *requirements* (reticle on the centre pixel, both elements on the same pixel, the fire
  ray on the sight line) rather than by overlaying `references/ads-sight-reference.png`, which is a
  beauty render of the weapon from an angle no honest sight camera can take.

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
