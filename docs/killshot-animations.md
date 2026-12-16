# Killshot animation pipeline

Killshot's clips are generated from code, like Sentinel's: a base stance is solved once, every clip
is built from those stances plus per-frame body state, and the whole set is exported as one animated
`.glb` that Godot turns into an `AnimationPlayer` plus the `AnimationTree` graph. Re-running the
build reproduces every clip.

## 1. Files

| Path | Role |
|---|---|
| `art/scripts/killshot/ks_anim_lib.py` | Pose primitives: `apply()`, `merge()`, `bump()`, `clip()`, the finger poses |
| `art/scripts/killshot/ks_anim_bases.py` | **Source of truth for the hold.** The six base stances: weapon seated in world space, both hands solved onto the grip markers |
| `art/scripts/killshot/ks_anim_build.py` | Locomotion: walk/jog/run/sprint, 8-way strafes, idle, turns, starts and stops |
| `art/scripts/killshot/ks_anim_crouch.py` | The crouch set: idle, eight creep directions, the armed crouch, the two pivots, the two transitions |
| `art/scripts/killshot/ks_anim_legs.py` | Leg IK from an ankle target, and the ankle height a pitched boot needs for *this* rig's sole depth |
| `art/scripts/killshot/ks_anim_build2.py` | Traversal, weapon handling (draw, aim, fire, reload, melee, stow, swap) |
| `art/scripts/killshot/ks_anim_build3.py` | Reactions, deaths and takedowns |
| `art/scripts/killshot/ks_11_build_animations.py` | The rebuild entry point: helpers, the three clip builders, the GLB export |
| `art/scripts/killshot/ks_09_validate.py` | Holds the stances to account: every hand within 2 mm of its marker, or the build fails |
| `art/scripts/killshot/ks_10_stance_sheets.py` | Cycles (CPU) stance contact sheets for review |
| `art/scripts/killshot/ks_13_crouch_sheets.py` | Cycles (CPU) pose sheets for the crouch set: three views per clip, the transitions and the creep from the side |
| `game/assets/characters/killshot/killshot.glb` | Runtime character: mesh, 55-bone rig, hand grip sockets, 95 clips |
| `game/characters/killshot/killshot.tscn` | Character scene: glb instance, `AnimationTree` |
| `game/characters/killshot/killshot_animation.tres` | `AnimationNodeBlendTree`: the graph |
| `game/scripts/player/killshot_animation_tree.gd` | Maps the shared controller's parameters onto the graph |
| `game/scripts/player/killshot_weapon_rig.gd` | Weapon slot on the hand socket, magazine follow-through on reload |
| `game/tests/killshot_test.gd` | The contract: clip set, in-place/30 fps, graph mapping, sockets, magazine |

## 2. Action naming

`KS_<Group>_<Name>[_<Variant>][_<Direction>]`, `PascalCase`, no spaces. Directions are
`F, B, L, R, FL, FR, BL, BR`.

| Group | Clips |
|---|---|
| `KS_Loco_*` | `Idle`, `Walk`, `Jog`, `Run`, `Sprint`, `*_Pistol`, `Strafe_{Walk,Run}_<Dir>`, `Start_*`, `Stop_*`, `Turn_{L,R}`, `Idle_Aim_{Rifle,Pistol}` |
| `KS_Loco_Crouch_*` | `Idle`, `Walk`, `Strafe_{F,B,L,R,FL,FR,BL,BR}`, `Combat_Idle`, `Combat_{F,B,L,R}`, `Turn_{L,R}`, and `KS_Loco_Stand_To_Crouch` / `KS_Loco_Crouch_To_Stand` |
| `KS_Trav_*` | `Jump_Takeoff`, `Airborne`, `Land_Soft`, `Land_Hard`, `Vault`, `Mantle`, `Ledge_Hang`, `Ledge_Climb`, `Slide`, `Freefall_Spread`, `Freefall_Dive` |
| `KS_{Rifle,Pistol}_*` | `Draw`, `Idle_Low`, `Idle_High`, `Aim`, `Fire`, `Fire_Burst` (rifle), `Reload`, `Melee`, `Stow` |
| `KS_Swap_*` | `Pistol_to_Rifle`, `Rifle_to_Pistol` |
| `KS_React_*` | `Hit_Front`, `Hit_Back`, `Stagger`, `Knockdown`, `Get_Up`, `Death_Head`, `Death_Body` |
| `KS_Takedown_*`, `KS_Execution` | `Takedown_Behind`, `Takedown_Front`, `Execution` |

Every clip is **in place** (the root bone never translates; the hips carry the bob), **30 fps**, and
keys every bone on every keyframe so the solved IK survives the glTF round trip.

## 3. How a stance is authored

Killshot's arm is 0.494 m (upper 0.278 + lower 0.216) from a shoulder joint at x ±0.301, z 1.553, and
the rifle's `Grip` → `Grip_Support` span is 0.126 m. A weapon placed by eye therefore lands outside
reach: the two-bone IK clamps, the elbow locks straight and the hand stops short of the grip. That was
the first pass's defect (arms out sideways, no hand on the gun) and it is what the seating step
prevents.

`ks_anim_bases._hold()` builds each stance in three steps:

1. **Torso first.** Spine/chest yaw blades the body (the left shoulder forward for a rifle hold) and
   `LeftShoulder` protraction brings the support shoulder to the handguard. The head yaws back to the
   line of the barrel.
2. **Seat the weapon in world space.** `_orient()` builds the weapon root rotation from the muzzle
   direction and the rail-up hint, and `_seat()` puts the chosen marker (the grip for a ready pose, the
   stock for an aim) at the anchor point.
3. **Prove it is holdable.** `_fit()` pattern-searches the weapon translation for the placement nearest
   the anchor that both grip markers can be reached from, and `_residual()` measures each hand's grip
   socket against its marker through the bone-parented socket empty. `ks_09_validate.py` repeats that
   measurement on a fresh build and fails on more than 2 mm.

Hands are then solved with `hand_for_socket()` + `arm_ik()` — the same helpers `ks_04_weapons.py`
uses for the weapon-aim render poses — and the fingers close with `RIFLE_GRIP` / `PISTOL_GRIP`. The
solve captures bone quaternions, so a clip can layer a counter-swing or recoil on top with
`bump(spec, bone, axis, degrees)` without flattening the solved rotation.

The result, per stance (from `ks_09_validate.py`):

| Stance | Elbows (R/L) | Muzzle | Rail below eye |
|---|---|---|---|
| `RIFLE_LOW` | 17° / 60° | down-forward across the body, −38° pitch | 32 cm |
| `RIFLE_AIM` | 42° / 33° | forward, −6° pitch | 17 cm |
| `RIFLE_HIGH` | 41° / 21° | up, +59° pitch | 2 cm |
| `PISTOL_LOW` | 56° / 80° | down-forward, −21° | 43 cm |
| `PISTOL_AIM` | 77° / 78° | forward, +8° | 23 cm |
| `PISTOL_HIGH` | 30° / 63° | up, +71° | 31 cm |


## 4. The crouch set

The crouch is the one part of the set that is **authored, not retargeted**. Killshot plays under the
shared Sentinel state machine, and the shared machine names eighteen crouched states; Sentinel's clips
cannot stand in for them, because his crouch holds a sword and these are the states where the hands
matter most. `ks_anim_crouch.py` builds all eighteen from the same standard every other crouched
runner folds into:

| Part | What it is |
|---|---|
| `CROUCH_STANCE` | `locomotion_standard.crouch_stance()` at **his** personality drop: pelvis 0.575 m down and 55 mm back, spine folded 30°, head pitched back onto the sight line, boots staggered (0.175 m ahead, 0.135 m behind) with the weight on the balls and the knees splayed 0.30 m out of the hip line |
| `Crouch_Idle` / `Crouch_Combat_Idle` | 60 frames of the stance breathing twice, shifting its weight over the leading boot and scanning the head, on the low carry and on the raised, braced hold |
| `Crouch_Walk`, `Crouch_Strafe_<Dir>` | the shared gait engine at 1.7 m/s in eight directions, so a diagonal creep is the same cycle turned a quarter, not a shorter one |
| `Crouch_Combat_<Dir>` | the same creep under the sights-up hold |
| `Crouch_Turn_{L,R}` | 26 frames pivoting on the ball of the turning boot while the head leads the pelvis by a quarter cycle |
| `Stand_To_Crouch` / `Crouch_To_Stand` | 18 and 22 frames, the pelvis leading and the boots re-staggering behind it, starting and ending on exactly the poses the graph hands over to |

Three things make the poses hold up rather than merely exist:

* **The hold survives the fold.** The rifle is not re-posed per clip: the stance solved in
  `ks_anim_bases.py` carries the hands, and the crouch only folds the spine, hips and legs around it, so
  both hands stay on the gun through every crouched state and the muzzle keeps pointing where the
  stance pointed it.
* **The feet are solved against his boot, not the shared one.** `ks_anim_legs.ankle_for()` takes the
  rig's own 0.192 m ankle height instead of the standard's 0.23 m sole stack. With the shared constant
  an ankle is correct only with the boot flat and digs in by `(0.23 − 0.192)·cos(pitch)` everywhere
  else — 10 mm at a 44° toe-off.
* **The IK is evaluated, not assumed.** `leg_ik` updates the view layer between the thigh, shin and
  foot assignments. Without that the shin solves against the previous thigh and the boot lands half a
  metre from its target — the defect that had the whole gait set 50 mm off the floor and 182 mm of
  slip per step before this pass.

Measured off the exported `.glb` (`art/scripts/validate_locomotion.py`): the creep holds 0.71–0.73
duty at the 1.7 m/s the controller plays it at, with the planted sole moving under 14 mm across a
stance, and the pelvis travels 22 mm. The reported crouch crown stays inside his 1.20 m capsule.

The clip the level actually plays is not this `.glb`: `game/scenes/characters/killshot.tscn` builds his
library by retargeting Sentinel's set (`game/tools/build_runner_models.gd`), and that tool's `NATIVE`
table folds these eighteen clips in under the shared names. `game/tests/killshot_test.gd` asserts the
shared machine resolves every clip from his library with nothing stood in — the alias table this pass
deleted had thirteen lines in it, and an alias is invisible in the graph.

## 4b. The landings are solved, not posed

`KS_Trav_Land_Soft` and `KS_Trav_Land_Hard` live in `ks_anim_landings.py` and are authored with
`planted()`: every key pins the sole target and `leg_ik` puts the leg on it, rather than `legs()` FK
plus a hips offset. The distinction is not stylistic. A landing is the one clip where the **feet do
not move** and everything else does — the boots stay where the runner arrived while the pelvis drops,
the knees fold and the torso comes over them. FK legs cannot express that: the hips offset moves the
whole leg with the pelvis, so the boots went through the plate. His hard landing sank them 12 cm at the
absorb frame, which `game/tests/landing_pose_test.gd` now measures.

| Clip | Pelvis at the absorb | Boots (planted, both) | What the torso does |
|---|---|---|---|
| `KS_Trav_Land_Soft` | −0.145 m | ±0.152 m (0.304 m apart), 9 cm stagger | spine 17°, neck back up |
| `KS_Trav_Land_Hard` | −0.270 m, 30 mm back | ±0.188 m (0.376 m apart), 26 cm stagger | spine 27°, chest 8°, neck −14° |

Both end on `idle_stand_key()`: the idle clip's own first frame, read off `KS_Loco_Idle` at build time
rather than authored by hand. The graph hands over to locomotion from exactly that pose, so nothing
snaps at the end of a landing — a hand-authored "standing" pose is a few degrees away from the idle
on the shoulders and the support elbow, and that is the pop.

`ks_anim_landings_rebuild.py` rebuilds just these two Actions and re-exports the GLB in about a
minute, for iterating on the landing without baking every gait.

## 5. Rebuilding

```sh
# Actions + GLB + saved .blend (Cycles-free; the export needs a real window, so no -b)
KS_REPO="$PWD" blender art/blender/killshot.blend \
  --python art/scripts/killshot/ks_11_build_animations.py

# Checks: the stances first, then Godot's contract
KS_REPO="$PWD" blender -b art/blender/killshot.blend --python art/scripts/killshot/ks_09_validate.py
GODOT=$(command -v godot) game/tests/run_killshot_tests.sh

# The crouch pose sheets (CPU Cycles, single frames)
KS_REPO="$PWD" KS_RENDERS=renders/CAPY-45 blender -b art/blender/killshot.blend \
  --python art/scripts/killshot/ks_13_crouch_sheets.py
```

`ks_11_build_animations.py` exits non-zero unless exactly 95 Actions exist, so a missing clip fails the
build instead of shipping a gap. `KS_REPO`, `KS_RENDERS`, `KS_WORK` and `KS_SAMPLES` override the repo
root, the render folder, the scratch folder and the Cycles sample count.

## 6. The weapon and the magazine

The weapon is not part of the animation: the hand is posed so that the weapon's `Grip` frame sits in
`RightHand_Grip`, and `KillshotWeaponRig` seats it with `weapon.transform = grip.transform.affine_inverse()`
under the socket. The support hand is solved onto `Grip_Support`, so the two-handed hold is real in the
clips and in the engine.

On reload the magazine is driven from the reload clip's normalised time
(`KillshotWeaponRig.magazine_drop()`): it leaves the well between 8 % and 30 %, stays out until 62 %,
and is seated again by 80 %. `KS_{Rifle,Pistol}_Reload` is authored with the support hand pulling down
and re-seating over that same window, so the part follows the hand rather than floating.

## 7. The graph

```
AnimationNodeBlendTree "killshot_animation"
├── blend/loco_rifle      BlendSpace1D: idle -> walk -> jog -> run -> sprint (rifle carry)
├── blend/loco_pistol     BlendSpace1D: the same ladder with the pistol stance
├── blend/stance          Blend2: carry <-> aim
├── blend/crouch          Blend2: stand <-> crouch
├── blend/air             Blend2: grounded <-> airborne
├── blend/vault           Blend2: <-> vault / mantle
├── blend/weapon          Blend2: rifle <-> pistol
└── blend/weapon_aim      Blend2: rifle aim <-> pistol aim
```

`ThirdPersonCharacter` writes `parameters/locomotion/blend_position` and
`parameters/conditions/{grounded,airborne,crouching,aiming,vaulting}`; `killshot_animation_tree.gd`
answers the condition paths in `_get()`/`_set()` and turns each one into a blend amount, so the
character-agnostic controller needed no change. `set_weapon(is_pistol)` drives the weapon blends.

## 8. Review renders

`ks_10_stance_sheets.py` renders each stance with Cycles on the CPU (there is no GPU on the build
machine): front, side, three-quarter and a hands close-up per stance, at `KS_SAMPLES` samples with
denoising (20–32 samples is enough for flat-colour hard surfaces).

`ks_13_crouch_sheets.py` does the same for the crouch set: every crouched clip from one fixed
three-quarter camera on a single sheet, the two transitions and the creep from the side where the
pelvis lead, the foot stagger and the roll read, the carry beside the armed crouch, and the standing
idle beside the crouch so the drop is visible without a tape measure.

## 9. The aim servo and the sight picture

A third-person aim is only true on the horizon unless something moves the body onto the gaze: the
clips hold the weapon at a fixed angle to the chest, and the camera pitches and yaws on its own axis.
Three pieces do that, and they converge rather than creep because each one is driven by a measurement
of where the weapon is actually pointing.

| Piece | File | What it does |
|---|---|---|
| **Bore seat** | `game/scripts/combat/weapon_holder.gd` | Mounts the weapon so its `Grip` marker frame — the frame the clips solved the hand onto — sits on the hand socket. Pinning the weapon *root* to the socket instead holds every gun at the grip's own angle to its bore (the rifle's is 28°), which is a muzzle-up carry and a sight line that can never meet the gaze. |
| **Blade** | `third_person_character._update_aim_offset` | Slew the body's facing by the stance angle (the bore's yaw relative to the body: 32° for the rifle, 0° for the pistol) plus a trim on the residual yaw error, so the bore's azimuth converges instead of integrating from zero over a second. The stance is measured against the facing the body has been *told* to take (`gaze + blade`), not the facing it has reached: the blade is what turns the body, so measuring against the actual yaw folds the blade's own turn back into the stance it exists to cancel, and a lagging turn rate then rings the loop against the clamp. |
| **Aim offset** | `game/scripts/characters/aim_offset.gd` | Pitch the torso onto the bore's elevation, split down the spine (`UpperChest`, `Chest`, `Spine`, 35° each). The demand is the measured residual, integrated at half per frame — an integrator, because a degree of torso rotation is only `cos(blade)` of a degree of bore elevation and a lookup would oscillate. |

Measured off the live player (`game/tools/aim_servo_probe.tscn`, grid over 8 gaze pitches × 4 yaws ×
both weapons): the sight error is **0.00°** in every case once settled with the blade inside its clamp,
and convergence from the hip carry inside **1.5°** takes mean 19, worst 29 frames at 60 Hz — inside
the stance layer's own authored fade, which the animation tree ramps rather than snapping, against 35+
frames — or never — before this pass. `game/tests/weapon_presentation_test.gd` holds the build to **24 frames** and **1°** at −45°,
0° and +30° of gaze pitch, walking included, for the pistol and the rifle.

**Why the pitch runs on the aim-plane axis.** The obvious channel — pitch the torso about the body's
own right — cannot reach the player's boots on this rig. The aim clip holds the rifle 32° across the
body, so the body stands 32° off the gaze to point it, and a pitch about the body's right then buys
only `cos 32` of elevation per degree: the bore's reachable elevation tops out at `asin(cos 32)` = 58°
however far the chest folds, and asking for more drives the blade past its clamp until the stance gives
up (measured: 24.3° of residual sight error at 70° down). Pitching about the horizontal normal of the
shot's own vertical plane gives 1:1 elevation through the camera's whole −70°…+55° range; the torso
leans where it would otherwise have to fold in half, which is what a person does to point a rifle at
their feet.

**The sight camera.** It is seated `sight_relief` behind the `Sight_Rear` element and looks down the
rear→front axis, so both elements land on the middle pixel by construction and the centre pixel is the
bore. Before this pass it looked the wrong way down that axis (`Basis.looking_at` takes the direction
the *forward* axis should point, and the axis was passed negated), which seated the eye on the muzzle
side of the sights and turned the sight picture into the back of the shooter's own helmet. The view
only takes the handover once the axis has held inside `sight_align_degrees` for `sight_settle_frames`
frames: the servo crosses the gate on its way through the aim blend and used to hand over for a single
frame, which reads as a flash. Everything
but the arms goes on render layer 2, which the sight camera's cull mask drops: at 0.115 m the shooter's
head, chest and shoulder are the whole frame otherwise, and the pistol's sight picture was the inside
of his forearm.

**Where the sight line actually is.** A sight camera on the markers only proves the seat: on the
merged tree before this pass the rifle scored 0.0 px on every check while the centre pixel was the
receiver's top cover. The markers are therefore held to the *optic*, not to the model's general
shape:

- the rifle's `Sight_Rear` sits on the glass's own face and `Sight_Front` at the optic's front lens,
  both on the screen's centre line. The screen is a window — the optic body is four bars around it —
  because a transparent panel over a solid box shows the player a black rectangle rather than the
  world. The optic is mounted 30 mm higher than it was modelled: on the screen's axis the front
  sight's white tab sits 7.7 mm above the centre, which is an opaque block across the reticle; the
  mount is stretched to keep the scope bolted down, and the tab then reads ~25 px under the middle at
  the aim field, like the front post in a red dot.
- the combiner is the reference's pale LCD, not a glowing blue pane: a flat pale tint at 35 % over a
  black base, so the world stays readable and keeps its own ordering through it. The first pass gave
  the glass a 0.22 alpha over `#1b6cff` with a 0.45 emission and the sight picture came out as a blue
  panel — in-engine the ground inside the glass measured *darker* than the sky while it is brighter
  outside it. A lit pale surface cannot be fixed by alpha alone either (at 10 cm from the eye in a
  bright world it renders at three times the sky's radiance), which is why the colour is emitted flat
  over black rather than lit.
- the reticle is a thin *dark* mark on the glass (`Optic_Reticle`, its object origin on the aiming
  point), in the reference's own language: an inset border with corner triangles, a centre cross, a
  bracket above it and a ticked range bar. Its material is blended like the glass — a blended surface
  draws after every opaque one whatever their depths, so an opaque mark 0.4 mm in front of the screen
  was still veiled by it. It is on only while the sight camera has the eye
  (`ShoulderCamera._step_reticle`) and off in every carry, including the intro's `CarryPose`, where a
  mark on the glass would read as a bug.
- the pistol's line is its shroud's top plane, which is right; where the *eye* lands is a stance
  question. The aim clip presented the pistol with its grip at 1.44 m — the chest — so a 0.40 m
  relief seated the eye 27 mm *below* the neck joint, inside the torso: with the body drawn the frame
  was the player's own armour, and `Chest_Pec_Plate_R` at 0.083 m was the first thing the centre ray
  met. Raising the present on its own does not fix it — the right arm is already at the end of its
  0.494 m reach at 0.46 m forward, so a higher anchor buys 20 mm. `PISTOL_AIM` therefore asks for the
  grip higher *and* closer — the shipped anchor is (−0.06, −0.32, 1.60) — which solves to a grip at
  1.64 m, 0.36 m forward, with both hands on the grip within 0.2 mm; `sight_relief` comes down to
  0.35 m. That seats the eye at a measured 1.789 m, **0.173 m above the neck joint** and 0.126 m from
  the head bone, with the centre ray meeting nothing inside 3 m. A first-person eye is at the face,
  inside the head's own shell — the head is off the sight camera's cull mask, which is why the pistol's
  sight picture is clean — so the seat is judged against the chest, not against the skull: the rifle's
  is 0.150 m above the neck, 0.31 m to the side of it.

**The degradation case.** When the stance cannot reach — a clip the library does not resolve, an arm
pose that has not arrived yet, or the blend still running — the sight error stays large and the view
stays on the shoulder camera, where the crosshair is the aim ray and the shot goes where the player is
looking. The sight camera comes up under 1.5° of error and stays up until 6°, so a flick does not throw
the player between two views; inside that band the picture is honest because the eye is on the optical
axis — the centre pixel *is* the bore.
