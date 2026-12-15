# Vegetation interaction: bending plants, footsteps through cover, and what it does for stealth

Grass, reeds and shrubs respond to anything that moves through them, sound like what they are underfoot,
and hide a body that is standing in them. Three systems share one field:

| Job | Owner | Cost |
|---|---|---|
| Bend blades around movers | `foliage.gdshader` reading a buffer written by the `Vegetation` autoload | 12-sample loop in the vertex shader, one uniform upload a frame |
| Know what you are standing in | `Vegetation` coverage map (2 m cells) | one dictionary lookup per query |
| Decide what that sounds like | `AudioBridge` + `Audio.play_footstep` | one pooled voice per footfall, unchanged from before |

The proof scene is `game/scenes/test/grass_lab.tscn`; the checks are `game/tests/vegetation_test.tscn`
(65 checks, step `vegetation` in `run_smoke_tests.sh`); the capture set is
`renders/CAPY-37/` and `game/tools/grass_capture.tscn`.

---

## 1. The mover buffer

`Vegetation` (autoload `res://scripts/vegetation/vegetation_field.gd`) samples movers every physics
frame and packs them into two `vec4` arrays that every foliage material receives:

| uniform | layout | meaning |
|---|---|---|
| `mover_pos[i]` | `(world_x, world_z, radius_m, strength_m)` | where a body is, how far its influence reaches, how far it moves a blade tip |
| `mover_wake[i]` | `(dir_x, dir_z, age_s, reach)` | the direction it was travelling, how long ago that wake sample was laid down, and how much the sample reaches the canopy |
| `mover_count` | `int` | live samples this frame (always ≤ 12) |

A mover contributes two samples: a **head** (age 0, full strength, radius from its profile) and a
**wake** laid down every 0.1 s while it moves faster than 1.2 m/s (0.55 × strength, 0.9 × radius,
ageing out over 0.9 s). The head is why grass stays pushed over while a body is inside it; the wake is
why it springs back **with a settling motion** rather than snapping upright.

### Who is a mover

Nothing has to be registered by hand. The field reads three groups:

| Source | Radius | Tip travel | Notes |
|---|---|---|---|
| Runner, walking | 1.2 m | 0.28 m | |
| Runner, sprinting | 1.5 m | 0.50 m | sprint pushes ~2× a walk (measured 0.744 m vs 0.349 m of tip movement in the lab) |
| Runner, crouching | 0.95 m | 0.20 m | a crouched body parts less grass (measured 0.208 m) |
| WARDEN (`enemies` group) | 1.1 m | 0.24 m | |
| Airship wash (`vegetation_wash` group) | 16 m | 0.5 × `intensity` | reach falls from 1.0 at the canopy to 0 at 18 m above the ground it is over |

The wash is the `VFXAirshipWash` node (`scripts/vfx/fx/airship_wash.gd`), which joins the group in
`_ready()` and exposes `wash_radius` / `wash_strength`. Its ground height is a downward raycast, cached
for 0.5 s, so a ship at altitude lies the stand over and lets it go again.

Movers are filtered to 48 m around the player (or the camera when there is no player), then sorted by
`strength × radius`, so the closest, heaviest bodies win the budget when a squad walks through several
stands at once.

### What the shader does with it

For every vertex of a blade, in `game/levels/island/foliage.gdshader`:

1. The blade's world position is taken from `MODEL_MATRIX` (MultiMesh-safe: each clump has its own
   origin and scale).
2. For each sample, the distance in XZ decides a `smoothstep` falloff from `0.45 × radius` to `radius`;
   the push direction is `normalise(outward × 0.85 + travel × 0.55)`, so a body both **parts** blades
   away from itself and **carries** them the way it went.
3. Amplitude is `strength × falloff × reach × (exp(-1.7 age) + 0.35 sin(13 age + phase) exp(-2.2 age))`:
   the first term is the settled bend, the second is the overshoot that makes a wake wobble back into
   place.
4. The total push is clamped (a blade cannot fold in half), converted to local space through the
   instance basis, and applied weighted by the blade's own height, with 30 % of it spent downwards so
   grass lies over instead of leaning like a signpost.
5. Blades that are being pushed are shaded 16 % darker, which is what makes a parted lane read as a
   darker **gap** rather than a bright patch of reeds at gameplay distance.

Wind is unchanged and additive: with `mover_count == 0`, the shader is the wind-only foliage it was.

### Budget

| | Island (`island_slice`, route band) | Grass lab |
|---|---|---|
| Planted instances | 4,971 (grass 3,231, reeds 340, shrubs 653, pines 573, rocks 174) | 702 |
| Foliage materials in the buffer | 20 (9 species × their source materials, plus vines) | 10 |
| Movers sampled | up to 6 | up to 6 |
| Shader samples | 12 (6 heads + 6 wakes) | 12 |
| Vertex loop | ≤ 12 iterations, early-out below the falloff | same |
| CPU per frame | `_sample_movers` + `_push_buffers` measured **0.00–0.05 ms** headless (20-frame max, asserted < 3 ms by the suite) | same |
| GPU | one extra `vec4 × 12 × 2` uniform block per material; no extra draw calls, no collision bodies, no per-blade script | same |
| Disk | none (procedural) | none |

The point of the layout is that **scale is free**: a stand of 3,000 clumps costs exactly what a stand of
30 clumps costs, because cost is per *vertex* and per *frame*, never per plant.

---

## 2. The coverage map

While a stand is planted, `VegetationScatter` writes a mask into a 2 m grid for every instance it places:

| Mask bit | Written by | Radius |
|---|---|---|
| `GRASS` | grass clumps scaled ≥ 0.9 m (knee-high or taller) | 1.1 m |
| `THIN` | every grass clump, reeds | 2.6 / 1.8 m — brushes past, not hideable |
| `REED` | marsh reeds | 1.8 m |
| `SHRUB` + `LEAF` | shrubs | 1.7 m |
| `LEAF` | umbrella pines (needle litter under the canopy) | 3.2 m |

The island registers **18,041 covered cells** in the 800 × 800 m world, 208 ms of the scatter's build.
`Vegetation.begin_world(terrain)` clears the grid, the materials and the mover state, so a level built
twice (or three levels in one test process) never inherits a previous world.

---

## 3. Surfaces and footstep audio

`AudioBridge._surface_under()` resolves in one order: a collider that declares itself with
`set_meta("surface", …)` wins outright (so a facility floor stays a facility floor), then the plants
underfoot, then the island's loose ground *only when the ray landed on the terrain*, then the old
collider-name rules. The vegetation layer is height-limited to the ground its stand grows from, so a
body on a catwalk three metres above a marsh still hears the catwalk.

| Surface | Resolved from | Events |
|---|---|---|
| `grass` | `GRASS`/`REED`/`THIN` cover | `footstep.<runner>.grass`, `footstep.<warden>.grass` |
| `leaf` | `LEAF`/`SHRUB` cover (pine litter, shrub beds) | `footstep.<runner>.leaf`, `footstep.<warden>.leaf` |
| `gravel` | the facility pad, above the waterline | `footstep.<runner>.gravel` |
| `water` | terrain below sea level + 0.02 m | `footstep.<runner>.water` |
| `mud` | the waterline band (+0.6 m) and the pad's wet edge | `footstep.<runner>.mud`, `footstep.<warden>.mud` |
| `concrete` / `metal` / `soil` | unchanged raycast + `node.set_meta("surface", …)` | as before |

Every surface is a real synthesised sound, not a re-pitched soil step (`scripts/audio/gen_impacts.py`,
`_surface_layer`):

- **grass** — an airy 620–4600 Hz swish that swells as the shin goes through, stalk ticks as each blade
  whips back, and almost no body thud: the ground never gets the sole.
- **leaf** — 14–22 tightly packed brittle breaks per step between 1.6 and 8.2 kHz over a bed of noise:
  the crunch of dry litter.
- **gravel** — a compacted slap plus 6–11 grit ticks ringing off stones.
- **water** — a skin breaking, then the hole swallowing itself with four or five bubbles.
- **mud** — no transient at all: a low 120–210 Hz suck that bends up as the boot comes out, high-passed
  at 110 Hz so the step does not show up several LU louder than concrete.

Two rules make a vegetation step sound like one:

1. **The hard layers are pulled back.** For grass, leaf and mud, the chassis/plate/heel layers drop to
   35 % and the surface layer gets a second, quieter copy 55 ms later, so the stand is heard closing
   behind the leg. This is `SOFT_SURFACES` in `gen_impacts.py`.
2. **The step is muffled, not just quieter.** `Audio.play_footstep(..., {"muffle": 0.7})` routes the
   voice to `sfx_occluded_1` (low-passed at 2.6 kHz) and trims 1.5 dB: standing in tall grass pulls the
   top off the step, which is the audible half of "vegetation hides you". Contact events carry the rest.

### Contact ambience

Played from the same footfall cadence, so nothing runs on its own clock (`AudioBridge.contact_ambience`):

| Event | Trigger | Chance per footfall |
|---|---|---|
| `contact.grass_brush` | `GRASS`/`REED` cover, walk or sprint (pitch down, +2 dB when sprinting) | 55 % |
| `contact.grass_brush` (cape) | …and again 6 dB down, 0.4 m behind the runner, for Sentinel's cape | every grass brush |
| `contact.bush_light` / `contact.bush_heavy` | `SHRUB` cover, walk / sprint | 100 % |
| `contact.branch` | `SHRUB` cover | 22 % |
| `contact.twig_snap` | `leaf` surface | 16 % |
| `movement.land_vegetation` | landing with a vegetation surface underfoot | every landing in cover |

Wardens walking through a stand get their footfalls from the field itself (`_enemy_footsteps`), at
`footstep.<archetype>.<surface>` with a stride of 1.1 m and 2 dB of trim in grass — the same field that
bends the grass already knows which stand each body is inside. `AudioStreamPlayer3D` handles the
distance falloff (`unit_size` 1.8 m, `max_distance` 22 m), so a WARDEN in reeds 15 m away is a rustle,
not a footstep.

---

## 4. Stealth

The grass hides the body in two ways, both from the same coverage map:

```
concealment = cover × (crouched ? 1.0 : 0.62) × clamp(1 − speed / 7.5, 0.30, 1.0)
cover       = 0.60 tall grass/reed  0.42 shrub  0.32 thin grass  0.30 leaf litter  0.0 open
noise       = clamp(speed / 6.5, 0, 1) × (crouched ? 0.45 : 1) × (1 − 0.45 × concealment)
```

Measured in the lab: crouched in tall grass 0.60, standing 0.37, sprinting 0.11, open ground 0.00; and
the same body measures 0.17 noise in cover against 0.21 on open ground (19 %), and the
masking term is capped at 8 % at a full sprint.

**The perception hook did not exist.** `EnemyPerception` had sight cones and a `hear()` that only a
gunshot called; nothing asked the world how hidden a body was. It now does, through a two-method
contract rather than an import:

| Method on the candidate | Read by | Effect |
|---|---|---|
| `stealth_concealment() -> float` | `EnemyPerception._visibility()` | multiplies the detection gain by `1 − 0.65 × concealment` |
| `stealth_noise() -> float` | `EnemyPerception._hear_candidates()` | adds `noise × 0.55 × (1 − distance / hearing_radius)` per second of suspicion, capped at 0.99 — it can raise suspicion, never alert on its own |

`ThirdPersonCharacter` implements both from `Vegetation`, so any body (a runner, an enemy, a scripted
test stand-in) can opt in with the same two method names, and anything without them is treated as fully
exposed. Measured: the same runner is seen at 0.49 per second in the stand and 0.70 per second on open
ground.

The **visible** signal is the parting itself: blades bend away from the body, the pushed ones shade
darker, and the lane closes behind as the wake settles — so "I am hidden here" is legible from the
camera without a HUD element, which is also why no HUD work was needed for it.

---

## 5. Audio catalogue additions

71 new files, all synthesised by `scripts/audio/` (nothing sampled), all conformed to the existing
family discipline by `build_audio.py` and re-measured with ffmpeg by `measure_audio.py`
(`docs/audio-levels.md`).

| family | events | files | variants | peak ceiling |
|---|---|---|---|---|
| Player footsteps | `footstep.{killshot,sentinel}.{grass,leaf,gravel,water,mud}` | 30 | 3 each | −6.0 dBTP |
| Enemy footsteps | `footstep.{scout,gunner,marksman,officer}.{grass,leaf,mud}` | 24 | 2 each | −8.0 dBTP |
| Vegetation contact (new family) | `contact.{grass_brush,bush_light,bush_heavy,branch,twig_snap}` | 14 | 2–3 each | −8.0 dBTP |
| Jumps and landings | `movement.land_vegetation` | 3 | 3 | −3.0 dBTP |

The `contact` family is peak-normalised like the other one-shots, with a −52…−14 LUFS window so a twig
snap and a bush push sit in the same set, and a 0.4 dB conforming margin because a twig snap is
impulsive enough that ffmpeg's oversampled meter reads a quarter of a decibel above ours. The whole
soundtrack is now **28.33 MB across 282 files**, worst true peak −1.40 dBTP, every file inside its
family ceiling as re-measured by ffmpeg (`docs/audio-levels.md`). The disk cap was raised from 26 MB to
29 MB for the new surfaces (`DISK_BUDGET_BYTES` in `tests/audio_test.gd`).

---

## 6. Verification

```sh
# the suite: 65 checks, headless, part of run_smoke_tests.sh
godot --headless --path game res://tests/vegetation_test.tscn

# per-frame captures of walk, sprint, crouch and the wash (software Vulkan, Xvfb)
godot --path game --resolution 1152x648 res://tools/grass_capture.tscn -- --out /abs/dir
```

What the suite proves, in order: the stand builds and registers; the runner, a WARDEN and the wash all
become movers inside the 12-sample budget; the buffer that reaches the shader changes as the runner
moves and the runner's own sample tracks their feet; grass beside the runner is pushed and grass 40 m
away is not; sprint > walk > crouch in tip movement; a wake left behind a sprint settles; the wash bends
the canopy when low and releases it when high; the surface resolver answers grass, leaf litter, gravel,
water and mud on the real island; every catalogue event exists and the right one fires per surface;
contact ambience and the vegetation landing fire; concealment and noise respond to cover, crouch and
speed; perception notices the runner slower in the stand than on open ground; and one frame of sampling
costs under 3 ms.

## 7. Decisions and limits

- **A displacement buffer, not per-blade physics.** A `RigidBody` per clump or an `Area3D` per plant
  would cost thousands of physics objects for a result the vertex shader gets for one uniform upload.
  The price is that the plants are not solid: nothing perturbs them but a mover sample, and the same
  stand bends identically in every chunk that shares its species material.
- **Coverage is a cell mask, not a shape.** 2 m cells are coarse: a body can stand 1 m from a clump and
  still be "in grass". That is the same tolerance the concealment model wants (you are hidden by the
  stand around you, not by one blade), and it keeps the query a single dictionary lookup.
- **Enemy footfalls only exist where the field samples them.** WARDEN footsteps on concrete and metal
  are still the documented "hooks that wait" in `docs/audio-guide.md`; in vegetation they exist now
  because the field is already tracking those bodies. Wiring the rest is the combat thread's one-line
  call, and nothing here blocks it.
- **The island's grass is sparse by design** (2.6 clumps per 100 m², planted along the route band), so
  crossing it reads as clumps with gaps rather than a lawn. Concealment is therefore partial in the
  open, full in the stands that hug the route and the marshes — the lab scene, which is wall-to-wall
  grass, is the upper bound of what cover can look like.
- **The wash's ground probe is a raycast every half second per emitter** (two emitters in the game), not
  a terrain query, so it works over terrain, facility decks and the lab's flat shelf alike.
