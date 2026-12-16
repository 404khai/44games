# CAPY-56 — VFX rebuilt to hit: timing, light and debris (the CAPY-11 library, second pass)

Second pass over the library CAPY-11 landed (`db4a499` + `4b615fe`). The first pass got the plumbing
right — pooled scenes, a facade, a budget — but the effects read as a diagram of themselves: a flash
card that faded over nine frames, a tracer drawn as a static line, sparks that flew in a
pre-computed arc and never bounced, and no light on the world except a muzzle flash that stayed lit
long enough to look like a lamp.

This pass rebuilds every class on the references in [docs/vfx-references/](../docs/vfx-references/),
moves the physics of sparks and debris into particle shaders, puts every phase on a frame count at
60 fps, and gives every light source a real pulse that the environment receives.

## What changed, by effect class

| Class | Before | Now |
|---|---|---|
| Muzzle flash | 9-frame fade, one star card, light decaying from frame 0 | 2-frame saturated core that collapses, star held 1 frame past it, barrel cone over 4, **2-frame light pulse** at energy 16 / 9 m, smoke that starts *after* the light is out |
| Tracer | static line spanning the shot, faded in place | moving head + tail that stretches with speed (3-frame head, 0.033 s trail), 3 crossed quads, white clipped head cap, fog halo |
| Impacts | 6 surfaces, sparks on a fixed arc, dust sheets | 8 surfaces (+ **glass**, **flesh**); sparks and debris are particle-shader bodies that fall under gravity, drag, **bounce off the surface** and cool white→signal→ember; one-frame contact flash |
| Glass | — | 12 spinning shards, 18 frames of glitter, radial **fracture** decal (new texture) instead of a scorch |
| Flesh | — | 14 fluid droplets with almost no restitution, 26 frames of red mist, **no sparks at all** |
| Blade clash | white star + 30 sparks | 2-frame flash at HDR 10, 9-energy light, 20 sparks + 12 acid streaks in a 70° cone, bouncing, cooling in 16 frames |
| Sword trail | fixed 0.13 s history | 4 frames at rest to 8 at full speed; the cutting edge widens and whitens with speed via a `speed` uniform |
| Blast | 8-frame flash card, 2 rings, 96 debris, dust | 2-frame flash + 30-energy light, fireball cooling over 10 frames, 2 shockwave rings accelerating out over 12, 84 tumbling debris, 40 hot shards, 26 embers, and a **150-frame soot column that comes out lit and goes cold** |
| Fog / weather | every shader had `fog_disabled` | `VFXAtmosphere` publishes the level's fog and wetness to a global uniform; additive cards absorb + scatter (tracers bloom in fog), smoke takes engine fog, wet sparks die at 55% life |
| Gameplay wiring | `VfxBridge` called a fallback in every level; **no level instantiated the library** | the bridge builds a `VFXSpawner` on first use, maps muzzle/tracer/impact/blade calls onto the real library, and infers the surface from the collider (`vfx_surface` meta or name/group) |

## Timing: frames at 60 fps

All counts live in `game/scripts/vfx/vfx_timing.gd`; the reference reasoning is in
[docs/vfx-references/frame-studies.md](../docs/vfx-references/frame-studies.md).

| Phase | Frames |
|---|---|
| Muzzle: core / star / cone / light / smoke delay | 2 / 3 / 4 / 2 / 2 |
| Tracer: head / tail | 3 / 5 |
| Impact: flash / sparks / debris / dust | 1 / 24 / 40 / 48 |
| Clash: flash / sparks | 2 / 30 |
| Sword trail | 4–8 |
| Blast: flash / fireball / ring / debris / embers / smoke / total | 2 / 10 / 12 / 100 / 72 / 150 / 160 |

Verified twice: `tests/vfx_timing_test.tscn` steps each effect one reference frame at a time and
fails the build on a drift; `tools/vfx_timing_capture.gd` renders at a fixed 60 fps and reports the
per-frame luminance of the frame and of a wall patch. Measured on the rifle flash:

```
f000  wall 0.0302  (+124% over ambient)   hot pixels 129
f001  wall 0.0177  (+31%)                 hot pixels  60
f002  wall 0.0135  (+1%)                  hot pixels   0
```

So the wall is visibly tinted for exactly the two frames the light is on, and dark again on the
third — measured, not asserted. The pistol's flash measures 44 saturated pixels against the rifle's
129, which is the size difference the style guide asks for.

## Budget

Per-effect particle counts (GPU, pooled). `worst` = count x pool cap.

| Effect | Particles | Pool cap | Worst |
|---|---|---|---|
| muzzle_flash_pistol | 14 | 8 | 112 |
| muzzle_flash_rifle | 21 | 8 | 168 |
| impact_metal | 33 | 14 | 462 |
| impact_concrete | 29 | 12 | 348 |
| impact_glass | 21 | 10 | 210 |
| impact_flesh | 21 | 10 | 210 |
| impact_puddle | 21 | 10 | 210 |
| impact_foliage | 18 | 10 | 180 |
| impact_armor | 28 | 12 | 336 |
| impact_dirt | 21 | 10 | 210 |
| parry_sparks (clash) | 32 | 6 | 192 |
| heavy_hit | 22 | 4 | 88 |
| sword_whiff | 5 | 3 | 15 |
| ground_slam | 34 | 3 | 102 |
| dust_puff | 12 | 12 | 144 |
| water_splash | 24 | 8 | 192 |
| explosion | 192 | 3 | 576 |
| tracer | 0 (mesh) | 12 | 0 |
| shell | 0 (rigid body) | 20 | 0 |

**Worst case 2,932 particles** with every pool at its cap at once — the number
`tests/vfx_smoke.gd` computes, gated at `TOTAL_BUDGET = 4000`. Ambient fields add 90 motes / 70 ash /
26 embers / 40 ceiling dust / 560 rain / 220 spray depending on the level, and are spawned once per
level rather than pooled.

**How many can be on screen at once.** The library is sized so the whole case fits: 3 blasts + 8
muzzle flashes + 14 metal impacts + 12 concrete + 10 each of the rest + a clash and a slam is
2,932 particles and 60 simultaneous effects. In ordinary play a firefight peaks around 300–500
particles (the combat bench's "combat" phase), because pool caps recycle the oldest instance rather
than growing.

**Overdraw.** This is the real cost, not the particle count, and it is dominated by three things:

- *The blast* (pool 3): 30 smoke cards of 0.55–1.5 m at 3–6 m from the lens. At close range the near
  cards each cover 30–60% of the frame, so a blast can reach roughly 6–10 full-frame overdraws for
  its first 20 frames. That is why smoke cards are alpha-blended with `depth_draw_never` and
  `near_fade` (a card within 0.7 m of the lens fades out instead of washing the screen), and why the
  pool cap is 3 rather than 8.
- *The muzzle flash* (pool 8): four additive layers (core, star, cross, cone + corona) over ~20% of
  the frame, for two frames. Cheap in aggregate because it lasts 33 ms.
- *Spark streaks*: a 0.014 x 0.19 m card is a few pixels at gameplay distance; 24 of them is under
  1% of a 1080p frame.

Real fill cost was not instrumented on this machine: the crew's cloud box has no GPU and renders
through lavapipe, so any fps number here would be a software-rasteriser number and a lie about the
game. What is measured is what the guard can hold: particle counts, pool caps and the gated total
above. The frame-time bench (`scripts/vfx/bench.gd`) remains the tool for a machine with a GPU.

## Verification

| Check | Result |
|---|---|
| `tests/vfx_smoke.tscn` | **224 checks pass** (was 187 with 1 failure); every shader and scene loads, plays clean, and stays inside its per-effect ceiling |
| `tests/vfx_timing_test.tscn` | **22 checks pass** — frame counts, the blast's ring outliving its fireball, fog density per preset, wet spark lifetime 0.220 s vs 0.400 s dry |
| Both wired into `tests/run_smoke_tests.sh` | yes (they were not run by CI before this pass) |
| `tools/run_vfx_captures.sh` | 18 effects x 3 rigs (dark / fog / far) in `renders/CAPY-56/`, plus the timing battery |
| Pre-existing failure, not mine | `tests/smoke_test.tscn` → "rounds damage the WARDEN (100.0 -> 100.0)" also fails at `84daa60` on a clean worktree, and fails with the new bridge forced back to its fallback. Reported, not touched (combat's lane). |

## Known gaps

- Fill-rate cost is modelled, not measured (no GPU on the crew's cloud machines). A GPU bench run is
  the outstanding proof.
- Level geometry is not tagged with `vfx_surface` yet, so most wall hits resolve to concrete; glass
  and flesh only fire where a collider carries the meta or names itself. A tagging pass over
  `scripts/level/interior_materials.gd` and the structure kits would light the whole library up.
- The spawner is created lazily by `VfxBridge` on the first shot, which pays the prewarm (~28
  scenes) mid-game. Levels should add a `VFXSpawner` node to avoid it; the spawner is in the group
  `vfx_spawner` so either path works.
- Blood does not yet leave a decal, and glass shards do not fall through to a shatter state.
