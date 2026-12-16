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

**Convergence, stated.** From the hip carry to inside 1.5° of the sight line: **10 frames** at level
and at ±70°/55°, 12–14 at the steep downward angles, at 60 Hz (0.17–0.23 s), for the pistol and the
rifle, standing and walking. The settled sight error is **0.00°** in all 64 cells of the grid
(8 gaze pitches × 4 yaws × 2 weapons). `game/tests/weapon_presentation_test.gd` holds the build to
**24 frames** and **1.0°**, at −45°, 0° and +30°, walking included, per weapon.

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
  alignment contract (122 checks, was 43 with 5–11 red); it is wired into `run_smoke_tests.sh` as the
  `weapon` step, which it never was.
- `game/tests/combat_smoke.gd` — `_aim_at` solves against the camera the shot is fired through.
- `docs/killshot-animations.md` — §9 documents the servo, the numbers and the degradation case.
- `game/tools/aim_servo_probe.gd`, `game/tools/ads_capture.gd` — the probe that produced every number
  above, and the capture tool.

## Verification

```
weapon_presentation_test   122 checks green   (was 43 checks, 5-11 failed)
smoke_test                 2620 checks, 0 failures
ui_smoke_test              293 checks, 0 failures
killshot_test              307 checks green
aim_servo_probe grid       64 cells, 0.00 deg settled error, 10-14 frames to converge
```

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
