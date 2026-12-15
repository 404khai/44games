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
| `art/scripts/killshot/ks_anim_build.py` | Locomotion: walk/jog/run/sprint, 8-way strafes, crouch, idle, turns, starts and stops |
| `art/scripts/killshot/ks_anim_build2.py` | Traversal, weapon handling (draw, aim, fire, reload, melee, stow, swap) |
| `art/scripts/killshot/ks_anim_build3.py` | Reactions, deaths and takedowns |
| `art/scripts/killshot/ks_11_build_animations.py` | The rebuild entry point: helpers, the three clip builders, the GLB export |
| `art/scripts/killshot/ks_09_validate.py` | Holds the stances to account: every hand within 2 mm of its marker, or the build fails |
| `art/scripts/killshot/ks_10_stance_sheets.py` | Cycles (CPU) stance contact sheets for review |
| `game/assets/characters/killshot/killshot.glb` | Runtime character: mesh, 55-bone rig, hand grip sockets, 82 clips |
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
| `KS_Loco_*` | `Idle`, `Walk`, `Jog`, `Run`, `Sprint`, `*_Pistol`, `Strafe_{Walk,Run}_<Dir>`, `Crouch_*`, `Start_*`, `Stop_*`, `Turn_{L,R}`, `Idle_Aim_{Rifle,Pistol}` |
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

## 4. Rebuilding

```sh
# Actions + GLB + saved .blend (Cycles-free; the export needs a real window, so no -b)
KS_REPO="$PWD" blender art/blender/killshot.blend \
  --python art/scripts/killshot/ks_11_build_animations.py

# Checks: the stances first, then Godot's contract
KS_REPO="$PWD" blender -b art/blender/killshot.blend --python art/scripts/killshot/ks_09_validate.py
GODOT=$(command -v godot) game/tests/run_killshot_tests.sh
```

`ks_11_build_animations.py` exits non-zero unless exactly 82 Actions exist, so a missing clip fails the
build instead of shipping a gap. `KS_REPO`, `KS_RENDERS`, `KS_WORK` and `KS_SAMPLES` override the repo
root, the render folder, the scratch folder and the Cycles sample count.

## 5. The weapon and the magazine

The weapon is not part of the animation: the hand is posed so that the weapon's `Grip` frame sits in
`RightHand_Grip`, and `KillshotWeaponRig` seats it with `weapon.transform = grip.transform.affine_inverse()`
under the socket. The support hand is solved onto `Grip_Support`, so the two-handed hold is real in the
clips and in the engine.

On reload the magazine is driven from the reload clip's normalised time
(`KillshotWeaponRig.magazine_drop()`): it leaves the well between 8 % and 30 %, stays out until 62 %,
and is seated again by 80 %. `KS_{Rifle,Pistol}_Reload` is authored with the support hand pulling down
and re-seating over that same window, so the part follows the hand rather than floating.

## 6. The graph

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

## 7. Review renders

`ks_10_stance_sheets.py` renders each stance with Cycles on the CPU (there is no GPU on the build
machine): front, side, three-quarter and a hands close-up per stance, at `KS_SAMPLES` samples with
denoising (20–32 samples is enough for flat-colour hard surfaces).
