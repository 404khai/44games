# Neuromancer: the tendril lash

His signature attack: the right forearm opens and fires a bundle of live cables that travel, latch
onto the first valid thing they touch, and shock it. This document is the contract for the device,
the ability, its effects and its sounds; [neuromancer-animation.md](neuromancer-animation.md) has
the arm poses and [hacking-contracts.md](hacking-contracts.md) has the wiring into the hacking layer.

## 1. Files

| Path | Role |
|---|---|
| `art/scripts/neuromancer/nm_tendrils.py` | Geometry: the forearm port, its shutters and four wire strands on ten-bone chains |
| `art/scripts/neuromancer/build_nm_tendrils.py` | Blender build → `.blend`, `.glb`, `tendrils_build.json` (attach numbers) |
| `art/scripts/neuromancer/render_nm_tendrils.py` | EEVEE stills: stowed, open, fired |
| `art/blender/neuromancer_tendrils.blend` | Delivery file |
| `game/assets/characters/neuromancer/tendrils/tendrils.glb` | Runtime asset, 2.4k tris, 12 materials, 43 bones |
| `game/assets/characters/neuromancer/tendrils/tendrils_build.json` | Bone list, strand/segment counts, `BoneAttachment3D` transform |
| `game/scripts/characters/tendril_bundle.gd` | `TendrilBundle`: the device driver (port, strand solver, crackle, afterimage) |
| `game/scripts/hacking/tendril_lash.gd` | `TendrilLash`: the ability (gates, cable travel, contact, damage, chain, counters) |
| `game/scripts/vfx/elec_strand.gd` | `ElecStrand`: electricity along an arbitrary polyline (new library effect) |
| `game/scripts/vfx/fx/tendril_discharge.gd` | `VFXTendrilDischarge`: the contact beat (star, halo, ring, falling sparks, light) |
| `game/scenes/vfx/tendril_discharge.tscn` | Its scene, pooled as `VFXSpawner.spawn_tendril_discharge()` |
| `scripts/audio/gen_tech.py` | The six `tech.tendril.*` sounds |
| `game/scenes/test/tendril_lab.tscn` | The stage: six WARDENs at measured ranges, cover, a Faraday cage |
| `game/tests/tendril_smoke.gd` | 48 headless checks (see §6) |

Rebuild everything:

```sh
blender -b --factory-startup -P art/scripts/neuromancer/build_nm_tendrils.py
blender -b art/blender/neuromancer_tendrils.blend -P art/scripts/neuromancer/render_nm_tendrils.py -- \
    samples=6 width=620 height=620 out=/tmp/tendrils
blender -b --python art/scripts/build_neuromancer_animations.py -- --validate
GODOT=$(command -v godot) game/tools/run_tool.sh build_neuromancer_anim_graph
.venv-audio/bin/python scripts/audio/build_audio.py --only tech
godot --headless --path game res://tests/tendril_smoke.tscn
```

## 2. The device

The asset carries its own armature and is seated on the runner's `RightLowerArm` through a
`BoneAttachment3D` whose transform is `inv(bone_rest) @ port_world` from the rest pose — the same
maths `neuromancer_attachments.py` publishes for the deck, tablet and dagger, and invariant under the
glTF axis conversion because both terms carry it. `NeuromancerModel._build_tendril()` reads those
numbers out of `tendrils_build.json` and mounts the port at runtime, so the runner carries his
launcher in every scene without an edit to `neuromancer.tscn`.

Construction, in his kit's language (`nm_lib` palette): a two-piece cuff around the forearm (dark
under-shell, green upper shell, sage side plates, lime clamps, brass bolts), a hazard band on the
inside face where the hand would see it, a power lead running back into the sleeve, a brass winding
drum on a sage cradle, and a muzzle that is a short brass nose with four bores and a lime charge
ring. Two shutter lids, each rigid to its own hinge bone, seal the bores and swing forward when the
ability winds up.

Bones:

| Bone | Purpose |
|---|---|
| `Port_Root` | Device root, at the middle of the drum |
| `Port_ShutterA` / `Port_ShutterB` | Shutter hinges; the bone axis *is* the hinge axis, so opening is a rotation about the bone's own +Y |
| `S1_01 … S4_10` | Four strand chains, ten bones each, parented to `Port_Root` |
| `Port_Muzzle` (empty) | Where the bundle leaves the device — the cable's origin |

Each strand is a tapered six-sided tube skinned along its chain with tent weights, its rest length
0.62 m, plus three brass barbs in the last 4 cm (serrated tips) and insulator collars weighted to
the bones they sit on.

## 3. How the wires are driven

The asset is not animated: it is **solved**. Every frame the ability pushes the cable's tip, and
`TendrilBundle` turns that into a path:

1. **Trail.** The tip's positions for the last `trail_seconds` (0.28 s) are kept. The spine is
   `muzzle → trail → tip`, resampled to eleven equal-arc points, which is what makes the wire whip
   and lag behind a fast tip instead of tracking it like a rod.
2. **Per-strand shaping.** Each strand adds its own bore offset, a splay that grows with distance, a
   travelling sine wave (amplitude `whip`, phase per strand) and a gravity droop that fades as the
   cable goes taut — so four strands cross, splay and settle instead of moving as one ribbon.
3. **Bone solve.** For bone *i* the global pose is `a = point[i]`, basis = the shortest rotation from
   the bone's rest +Y to `point[i+1] - point[i]`, with the bone's Y column scaled so the chain spans
   the whole path. Because every bone is posed in skeleton space with `set_bone_global_pose_override`,
   the strands reach *any* distance inside the ability's reach rather than a canned clip length.
4. **Stowed.** With the device home, every strand bone is scaled to nothing at the muzzle: the wires
   disappear inside the drum, which is also where the port's shutter lids close.

`tip_of(strand)` reports the world position of a strand's last bone, so tests and captures read the
wire's real end rather than the ability's bookkeeping.

## 4. The attack

`TendrilLash` (on `HackerRig.tendril`, key **G**, `tendril_lash`) is a heavy cyber ability:

| Rule | Value |
|---|---|
| Bandwidth | 26 from the cyber sight's pool (spent on the trigger, refused if the pool is short) |
| Cooldown | 7.5 s, started on a landing; a refused link and a grounded wire cost 60%/50% of it |
| Telegraph | 0.55 s wind-up: the port opens, the charge ring pulses, arcs crawl over the muzzle, the arm goes into `Tendril_React` |
| Cable | travels at 19 m/s from the muzzle, swept every physics step — a real cable, not a hitscan |
| Reach | 9 m; past it the wire falls short and grounds |
| Latch | first valid contact: an enemy collider hit, or an enemy centre within 0.45 m of the swept segment |
| Shock | 58 damage of `DamageInfo.Kind.SHOCK` + 115 posture (a WARDEN's balance breaks outright), 1.9 s stun, 0.05 s hitstop, 0.85 camera kick |
| Chain | up to 2 enemies within 2.8 m with line of sight, at 45% damage and 50% stun |
| Risk | while the device is out the runner is clamped to 1.5 m/s and any damage interrupts the wind-up |
| Counter | a `FaradayZone` between the muzzle and the cable refuses the link; a target with `is_shock_shielded()` shrugs it off. Both flare cold cyan and cost the cooldown |

Aim: the cable leaves along the camera's forward line, bent onto an enemy inside a 9° assist cone (so
the attack is usable with a pad) but it still has to *travel* and touch — the assist picks the line,
not the hit.

Hit resolution order matters and is tested: **Faraday → physics contact → enemy proximity → reach**.
A wire that crosses a shielded boundary stops on it instead of reaching anything behind it.

Damage goes through the combat system: `HealthComponent.apply_damage(DamageInfo)` with
`Kind.SHOCK`, which `DamageRules` scores on its own table (head 1.4, torso 1.0, limb 0.8). Actors
that only implement the hacking contract (`apply_damage(amount, type, source, at)`) get the same
shock through `QuickhackEffects`, and `stun()` is called when the actor has it.

## 5. Effects and sound

VFX, in the style guide's geometric-additive language (§7):

| Beat | What plays |
|---|---|
| Wind-up | `ElecStrand` telegraph arcs over the muzzle, port charge ring pulses to 7× emission |
| Flight and hold | One `ElecStrand` per wire, re-rolled at 16–25 Hz, wide and HDR so the attack reads from the shoulder camera |
| Contact | `VFXSpawner.spawn_impact(ARMOR)` + `spawn_tendril_discharge()`: white-hot star, acid halo, air shockwave ring, 7-energy omni pulse in his accent, ionised sparks and falling embers after the strike |
| Chain | a smaller discharge and a short arc from the contact point to each chained body |
| Refusal | the same discharge in cyan, no body impact, a dead servo |
| Retract | an `ElecStrand` afterimage that fades over 0.34 s, then the shutters close |

`ElecStrand` is a new library piece rather than a copy of `SparkArc`: `SparkArc` draws one straight
jittered bolt across a gap, while a cable needs electricity that crawls along a curve that already
exists. Both sweep two crossed quads and share the material recipe, so they look like one system.

Audio: `tech.tendril.whine` (drum spin-up + shutter servo, 0.62 s), `tech.tendril.fire` (pressure
pulse + crackle field, 2 variants), `tech.tendril.crackle` (dense pop field + low thump, 3 variants),
`tech.tendril.ground` (dull fizzle, 2), `tech.tendril.retract` (winch with servo ticks),
`tech.tendril.dry` (solenoid failure, used for refusals). All through the `Audio` event API and the
`tech` family (`scripts/audio/spec.py`, `gen_tech.py`).

## 6. Verification

`game/tests/tendril_smoke.gd` (in `run_smoke_tests.sh`) drives the lab and asserts 48 checks:

- the asset loads, binds to the skeleton, mounts on the right forearm (0.29 m from the hand), and is
  sealed and collapsed at rest;
- the lash winds up before the cables leave, a second trigger during the wind-up is refused, and the
  port visibly opens on the react;
- the cable latches onto the near WARDEN, damages it through `HealthComponent` (210 → 152), breaks its
  posture (staggered), and the *wire tips* arrive within 0.8 m of the contact point;
- the current chains to the neighbour inside the chain radius at 45% (26 vs 58 damage);
- the cooldown gate refuses a second shot as `COOLING`, and a dry bandwidth pool refuses it as
  `NO_BANDWIDTH`;
- the Faraday cage refuses the link (`FARADAY`) and the caged WARDEN takes no damage;
- a wire aimed at a WARDEN behind cover grounds on the block instead, and one aimed past the reach
  falls short — neither takes damage;
- the animation states, the `parameters/conditions/tendril` trigger, the held live-hold state and the
  one-shot retract all behave, and the device settles home afterwards.

Renders and captures live under the crew's `renders/<code>/` folder: the Blender stills of the device,
and in-engine frames of the strike (the frame sequence is captured with
`godot --path game res://tools/capture.tscn -- scene=res://scenes/test/tendril_lab.tscn
actions="3:tap:tendril_lash" record=<dir>`).
