# Combat animation interface

Combat code never touches clips. It talks to one node — `CombatAnimation`
(`game/scripts/combat/animation/combat_animation.gd`) — and that node talks to whichever animation
source the character has. Today that is the **placeholder pose animator**; when the animation sets
land it becomes the **clip-driven** path below, with no changes to combat code.

## Contract

One-shots are requested by name and answered with a hit frame. A weapon resolves its damage only on
`hit_frame`, so replacing the placeholder timeline with a real clip automatically moves the hit to
the clip's own hit frame.

| Signal | Meaning |
|---|---|
| `hit_frame(action: StringName)` | The strike this action asked for reached its hit frame. |
| `finished(action: StringName)` | The one-shot ended; the state machine unlocks. |
| `animation_event(name: StringName)` | Footsteps, cloth, blade whoosh — free-form hooks for audio/VFX. |

`CombatAnimation.play(action)` returns `false` when a locking action (swing, takedown, finisher)
is already running. Combat code checks `is_locked()` before issuing input.

### Actions

`fire`, `reload`, `reload_empty`, `swap`, `swing_light`, `swing_heavy`, `melee_butt`, `guard_hit`,
`parry`, `takedown_front`, `takedown_behind`, `finisher`, `hit_react`, `peek`, `death`.

`melee_butt` is the gun's butt-stroke (`GunMelee`, 0.83 s with its hit at 0.34 s). A character whose
exported animation set carries the strike but whose tree does not name it — Killshot's
`KS_Rifle_Melee` / `KS_Pistol_Melee` — binds it through `visual_clips`, and `CombatAnimation` plays
that clip on the model's own `AnimationPlayer` while the tree is held, restoring the tree when the
one-shot ends. The hit frame stays on this node's timeline either way, so hitstop, stagger and the
damage contract do not depend on which path drew the strike.

### AnimationTree parameters

Written every frame when the character's tree exposes them (missing parameters are skipped):

| Parameter | Type | Meaning |
|---|---|---|
| `parameters/combat/aim_blend` | float 0–1 | 0 = hip, 1 = fully in sights. |
| `parameters/combat/speed_blend` | float 0–1 | Locomotion speed for aim/strafe blending. |
| `parameters/combat/crouch` | bool | Crouched (cover, low ready). |
| `parameters/combat/guard` | bool | Blade raised into a guard. |
| `parameters/combat/stagger` | bool | Posture broken; open to a finisher. |
| `parameters/combat/dead` | bool | Death pose / ragdoll hand-off. |
| `parameters/combat/weapon_state` | int | 0 idle, 1 firing, 2 reloading, 3 swapping, 4 empty. |
| `parameters/combat/weapon_kind` | int | 0 gun, 1 blade. |

Triggers exist for every one-shot at `parameters/combat/<action>` (bool, reset by the clip tree).

### Hit frames from real clips

The clip carries a method track that calls `clip_hit_frame()` on this node at the frame the blade
or stock connects. Nothing else is required: the weapon state machine, hitstop and the takedown
resolution already listen to `hit_frame`.

## Placeholder poses

`ProceduralPose` (`game/scripts/combat/animation/procedural_pose.gd`) blends a pose library onto any
`SkeletonProfileHumanoid` rig — aim, reload, guard, light/heavy swings, stagger, crouch, death, plus
a speed-driven locomotion overlay — and follows the same action timings as documented above
(`CLIPS` in `combat_animation.gd`). It is deliberately throwaway: delete it once both animation sets
have landed, and `CombatAnimation` will switch to the tree automatically because it detects the
`parameters/combat/*` parameters at attach time.

Characters without a skeleton (the graybox placeholder runner) simply ignore the poses; their weapon
mount falls back to a chest socket in `WeaponHolder`.
