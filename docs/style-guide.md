# SECTOR 44 style guide: Marathon graphic realism

This is the art direction contract for every SECTOR 44 thread: characters, weapons, props, environment, VFX and UI. It is built from Bungie's *Marathon* (2025/26), the Antibody/Michael Rigley interface work on the [Behance MARATHON](https://www.behance.net/gallery/205038723/MARATHON) project, the ["Marathon Art Style Breakdown"](https://www.youtube.com/watch?v=JHApRRthYgQ) video, the gameplay reveal and launch trailers, and Dire Marsh gameplay footage. Stills I captured are in [style-refs/](style-refs/). Where an asset has a reference in `references/`, **the reference wins**: model its form, construction, colours, markings and lettering as shown, then finish it with the rules below. Never swap in an original design.

Godot values in this guide match the files in `game/` (lighting presets in `game/environments/`, UI theme in `game/ui/theme/drop_theme.tres`, graybox materials in `game/materials/`). If you change a value in one place, change the other to match.

---

## 1. What "graphic realism" means here

Art director Joseph Cross defines it in two halves:

> "On one side it's about a simplified/deconstructed universal design language, strong graphic design and color statements, and limited materials. The other side is about realistic proportions & scale, implied functional & detail, and a generally grounded world."

Applied to SECTOR 44, that gives six rules:

1. **Real scale, real light.** Doors, crates, steps and weapons are built to real-world dimensions (see §8). Lighting is physically based (Forward+, AgX tonemapping, real shadows). Only colour and graphics are stylised.
2. **Few materials, flat colour.** Each object is built from 2–4 materials from §4. Colour comes from large, flat, saturated blocks, never from grime or texture noise.
3. **Colour is a statement, used sparingly.** About 70% of the frame is neutral (bone white, concrete grey, graphite), about 25% is environment colour (fog teal, cobalt, foliage), and at most about 5% is signal colour (acid lime, red, orange, magenta). Signal colour marks what matters: interactables, objectives, danger and the player's runner.
4. **Objects announce their function.** Every prop carries a label saying what it is or does ("SEAL", "ATTACH", "MED", "C-1", "EXT."), plus hazard stripes, numbers and arrows. A form should read clearly from 20 m; the graphics reward a look from 1 m.
5. **Clean forms, implied detail.** Big chamfered planes and panel lines stand in for greebles. Decals and colour blocks carry the detail, not the geometry. Bevels are crisp and small (3–6 mm on props, 1–2 cm on architecture).
6. **A designed glitch layer.** In UI, transitions and VFX, the "digital" side shows up as pixelation, RGB split, point clouds, scanlines and dithered stripes. It stays off world surfaces, except holograms and screens.

Influences named by Bungie and the breakdown, as a shorthand for the team: Wipeout and The Designers Republic (branding, typography), Mirror's Edge (white architecture with colour injections), Ghost in the Shell (tech meets industrial), F1/MotoGP liveries (sponsor-style marks, bright colour on dark carbon), teenage engineering (functional, playful product design), Y2K PlayStation ads (surreal, dark backgrounds with shock colour), Aphex Twin's *Syro* (acid lime, monospace).

---

## 2. Palette

Hex values were sampled from the trailers, gameplay footage and our references (k-means plus saturated-pixel medians), then rounded to a usable set. Godot `Color("#hex")` is sRGB, so use the values as written.

### 2.1 Core neutrals (about 70% of the frame)

| Token | Hex | Use |
|---|---|---|
| `void` | `#0A0B0D` | UI background, deepest shadow-side paint, menus |
| `graphite` | `#1C1E21` | gun bodies, joints, under-structure, HUD panel fill |
| `gunmetal` | `#34383D` | secondary hard surfaces, dark architecture |
| `concrete` | `#6B7177` | ground, poured surfaces (graybox ground) |
| `steel` | `#8E9499` | bare metal, dim UI text |
| `hull_white` | `#D9DCD6` | facility walls, crates, the "Mirror's Edge" canvas |
| `bone` | `#E6E8E3` | UI text, decals on dark surfaces, weapon white parts |

### 2.2 Signal colours (at most 5% of the frame)

| Token | Hex | Use |
|---|---|---|
| `acid` | `#C8FF1E` | brand/UI accent, objectives, extraction, healing, selected states |
| `signal_red` | `#FF2A3D` | danger, damage, alarm, enemy marks |
| `safety_orange` | `#FF6A1A` | caution, ordnance, interactable props, airship livery |
| `hazard_yellow` | `#FFD21F` | hazard stripes, edge warnings |
| `magenta` | `#FF1E9E` | glitch/corruption, rare loot, RGB-split ghost |
| `cyan` | `#22E0D6` | shields, terminals, holograms, scan VFX |
| `violet` | `#7A2CFF` | exotic tech, "trance" state |

The palette bars at 1:54 in the breakdown (`style-refs/palette-accent-bars.jpg`) are red `#F21C35`, orange `#FF6A1A`, magenta `#FF1E9E`, cyan `#18E6F0` and yellow `#FFF01F`. Our signal set is tuned from those.

### 2.3 Environment colour (about 25% of the frame)

| Token | Hex | Where it comes from |
|---|---|---|
| `fog_haze` | `#A9C4D3` | Dire Marsh daytime horizon and fog (sampled `#A6C7DD`, `#BFCFE2`) |
| `fog_deep` | `#46677F` | haze in shadow, distant silhouettes |
| `marsh_teal` | `#35D5D1` | algae water and teal facility paint (sampled) |
| `storm_teal` | `#142630` → `#3E5C66` | drop-storm sky, top to horizon |
| `cobalt` | `#1E35C8` | colour-blocked walls, floors, Sentinel |
| `navy` | `#0B1541` | lobby and night, Sentinel shadow side |
| `foliage` | `#2F4A3F` | umbrella-pine canopies (dark teal-green, never lime) |
| `trunk` | `#3B3F37` | trunks, roots, mud |

### 2.4 Runner palettes (from the references, not invented)

| Runner | Primary | Secondary | Accent | Source |
|---|---|---|---|---|
| Killshot | crimson `#B3121F` (satin) | charcoal `#222428` (gloss) | sky blue `#8DC1EC` visor box, white marks | Kirchhoff robot (CAPY-2) |
| Sentinel | cobalt `#1A2BE6` lit / `#070A7C` shade | navy-black `#050915` | pale yellow-lime `#D9E07A` shoulder/back blocks, red `#E02A33` face glyph, white `#E8EAEC` cape graphics | references/sentinel.webp |

### 2.5 HUD state colours (from references/effects.gif)

| State | Line / glow | Fill | Meaning in SECTOR 44 |
|---|---|---|---|
| CONTAINED | amber `#EDDD5C` → `#F2B33D` | `#120F0A` @ 85% | nominal, systems stable |
| UNLEASHED | red `#FF3B2F` → `#C8141E` | `#140A0B` @ 85% | danger, combat, low health |
| TRANCE | magenta `#F153F9` plus blue `#4C6BFF`, cyan glints | `#0E0A16` @ 85% | ability active, glitch/overdrive |

---

## 3. Lighting and fog

Marathon's lighting is real-world physically based, and its frames are **dark, saturated and
directional**: deep teal-black shadow, one strong key with rim separation, practicals that glow in
their own colour, colour that saturates hard in the midtones, and atmosphere that goes *dark* with
distance instead of white. Everything below exists to hold that read.

Three rules govern the whole chain:

1. **The preset is the contract.** A level instances one of the four presets in `game/environments/`
   and takes it whole. It does not re-tune fog, exposure or grade for its own convenience — if a level
   needs a different look, the preset is wrong and gets fixed (see §3.6).
2. **One sky, one grade.** The sky is a shader (`environments/sky/marathon_sky.gdshader`) parameterised
   per preset; the grade is one post chain (`environments/post/grade.gdshader`) driven by one table
   (`scripts/lighting/colour_script.gd`). No scene carries its own skybox or its own colour pass.
3. **Nothing clips to white except the sun.** A practical must bloom *with its colour still in it*.
   §3.5 states the numbers, and `tests/lighting_smoke.tscn` fails the build when a frame or a value
   drifts.

### 3.1 Project settings (`game/project.godot`)

| Setting | Value | Why |
|---|---|---|
| `rendering/renderer/rendering_method` | `forward_plus` | volumetric fog, SSAO/SSIL, decals |
| `anti_aliasing/quality/msaa_3d` | `1` (2×) | crisp hard edges. TAA smears graphic edges *and* measured 1.9 ms slower than 2× MSAA at 0.85 scale (CAPY-31); 4× is the NATIVE preset's job |
| `anti_aliasing/quality/use_debanding` | `true` | smooth fog and sky gradients |
| `lights_and_shadows/directional_shadow/size` | `2048` | crisp sun shadows on large planes. 4096 costs 0.6 ms of a 17 ms frame on an M3 and the difference is invisible at play distance |
| `.../soft_shadow_filter_quality` | `2` (medium) | one step down from high buys ~0.4 ms; shadow edges soften slightly |
| `lights_and_shadows/positional_shadow/atlas_size` | `2048` | holds the six maps `ShadowBudget` allows in view (§3.2), and 4× less shadow memory than the 4096 the old 50-caster configuration still could not fit in |
| `rendering/scaling_3d/scale` | `0.85` bilinear | the shipped PERFORMANCE preset: 60 fps at 1080p on an M3 where native is 49. Settings → Graphics → PRESET = NATIVE restores 1.0 scale and 4× MSAA |
| `environment/volumetric_fog/volume_size` / `volume_depth` | `128` / `128` | stable shafts |
| `textures/default_filters/anisotropic_filtering_level` | `4` (16×) | decals and ground at glancing angles |
| `physics/3d/physics_engine` | Jolt | |
| `physics/common/physics_interpolation` | `true` | smooth third-person camera |

### 3.2 The four presets

Authored by `tools/build_environments.gd` (`tools/run_tool.sh build_environments`), which writes
`environments/env_*.tres` and `environments/preset_*.tscn`. Every preset uses **AgX**
(`tonemap_mode = 4`, `tonemap_agx_contrast = 1.35`) as its filmic tonemap; the creative grade runs
after it in the post chain (§3.4), so `adjustment_enabled` is **false** everywhere — colour is never
applied twice.

| Preset | Exposure | Ambient | Key | Depth fog | Volumetric fog | Colour script |
|---|---|---|---|---|---|---|
| **exterior_haze**: island by day | 1.02 | sky ×0.50 | `#FFE7C2` ×2.55 at −27° / 143°, 4 splits, 180 m, haze energy 2.4 | colour `#29535E` (luma 0.30), exp `0.0028`, sun scatter 0.14, height 2 m @ 0.05, sky affect **0** | density `0.0055`, albedo `#2E5A62`, anisotropy 0.50, length 120 m, GI inject 0.15, sky affect **0** | shadow marine teal-navy · midtone sea cyan · highlight warm haze |
| **drop_storm**: night storm, airship and freefall | 1.04 | sky ×0.62 | `#9FD6EA` ×1.45 at −15° / 72°, 4 splits, 160 m, haze energy 3.0 | colour `#1B3A44` (luma 0.21), exp `0.009`, sun scatter 0.16, height 6 m @ 0.10, sky affect **0** | density `0.026`, albedo `#1E353D`, anisotropy 0.42, length 90 m, sky affect **0** | shadow storm navy-black · midtone cold steel teal · highlight cyan-white |
| **interior_facility**: dark voids, hard practicals | 1.00 | colour `#141C33` ×0.24 | none (practicals only) | off | density `0.0065`, albedo `#22333A`, anisotropy 0.78, length 22 m, GI inject 0.06, SSIL 0.7 @ 4 m | shadow graphite-violet · midtone cobalt-teal · highlight tinted cyan-white |
| **menu**: character stage | 0.94 | colour `#161D26` ×0.30 | `#F4F6F2` ×2.1 at −33° / 20°, 30 m, haze energy 1.0 (the stage builds this key itself; the preset keeps a matching sun for scenes that instance it directly) | off | density `0.014`, albedo `#2A3444`, length 20 m | shadow void navy · midtone graphite · highlight bone + acid rim |

Two things in that table are load-bearing and were the whole bug in the old look:

- **`fog_sky_affect` and `volumetric_fog_sky_affect` are 0.** At 0.45–0.55 the sky was replaced by the
  fog colour, which turned every exterior frame into a flat milk panel (a black sky still measured
  0.256 mean luminance). The presets author their sky; fog is for geometry.
- **Fog colour and albedo are darker than the surfaces they cover** (luma 0.21–0.30 against terrain at
  0.3–0.5), so distance sinks into teal instead of whitening.

Lighting rules:
- **One hard key.** Exterior has a single shadowed sun with four cascades. Fill is sky ambient, never
  extra directional lights.
- **Practicals carry the colour, and they point somewhere.** An interior "practical" is a spot aimed
  down with shadows on (`RoomBuilder.light()`), so every room has a pool on the floor and a terminator
  on its walls. Omnis are for washes only, at low energy.
- **Light shafts are a feature.** Openings get `spot()`s with `light_volumetric_fog_energy` 3.4, room
  practicals 3.2, and the interior preset's 0.78 anisotropy, so a lamp reads as a solid cone of its own
  colour. The volume itself is thin and reach-limited (22 m) because the decks it serves are 3–4 m
  high: at the old `0.020` over 60 m the near field was fully in-scattered at 4 m and every sub-level
  flattened into one grey panel. Fog shows where light is, never as a floor of haze. The 22 m reach
  is a hard depth: a practical further than that from the camera shows no cone, so a shaft down the
  works' stairwells or the 30 m lift shaft is a floor-and-wall read, not a beam.
- **Shadows are budgeted, not authored per fixture.** A shadow-casting light costs a whole extra pass
  over the world, so the number of casting lights a view can *see* is the frame's triangle multiplier:
  the works shipped 50 casting lights, and one compound frame submitted 20.4M triangles from a 2.1M
  triangle scene through it. `ShadowBudget` (`scripts/lighting/shadow_budget.gd`, applied every 0.2 s
  by the `LightBudget` autoload) keeps the sun, and lets a practical cast only while the camera is
  within `KEY_RADIUS` (45 m), ranked by cost per painted area — distance over `light_energy ×
  spot_range` — for at most `MAX_CASTING_IN_VIEW` (6) maps at once. Rank by painted area, not by raw
  distance, or a 10 m wall lamp two metres away outranks the mast that floods the yard. What a lamp
  loses is its shadow map, never its light: pools, cones and colour are untouched. Keep a shadow the
  look depends on (the sodium spill, the vent shaft) by keeping its light big — energy and reach are
  what buy its slot. `tests/shadow_budget_test.tscn` fails the build if any scene exceeds the budget
  in any of the report's six views.
- **The positional shadow atlas is sized off the budget, not the scene.** With six casters in flight,
  `positional_shadow/atlas_size` is 2048 (17 MB), where the old 50-caster configuration could not fit
  in 4096 (67 MB) at any headroom.
- **Interiors get darker paint, not brighter lights.** `InteriorMaterials.for_kit()` scales the
  facility kit's albedo to 0.62 (structure kits: 0.72) and clamps its emissives to 1.9. Rooms are lit
  by fewer, sharper fixtures over darker surfaces.
- **No SDFGI by default** (M-series laptop performance). SSIL on for interiors only.

### 3.3 The sky

One shader, `environments/sky/marathon_sky.gdshader`, parameterised per preset, is the sky for every
level and showcase. It is not a skybox: a preset states where the bodies are and what colour the air
is.

- **The banded planet** hangs low over the horizon at a real angular size (6.6°–7.4° radius), with a
  band set at three scales, limb darkening, a **terminator driven by the preset's own key light** (so
  the planet's phase always matches the sun or moon), a thin atmosphere arc on the lit limb only, and a
  veil of the sky's own haze in front of it (`planet_haze`, 0.30 by day and 0.42 at night). Bands are
  lines of the planet's own latitude, so its pole lies in the disc's plane and only leans out of it by
  `planet_band_tilt_deg` — a pole near the view axis produces contours concentric with the disc, which
  reads as a bubble. Moon: its own disc, phase and maria, with a 10% ambient term so a backlit moon is a
  dark limb and never a hole.
- **The ring / debris band** is an ellipse in the planet's own plane, with striations and a division,
  drawn behind the limb and cut by the disc.
- **Night** adds a star field (steep magnitude curve, so a few bright points over many faint ones) and a
  galactic dust band. `exterior_haze` has `star_brightness = 0`; `drop_storm` has 1.6 stars and 0.55
  dust.
- **The sun disc** is drawn by the shader at the key's direction with the key's colour, so bloom picks
  up the disc and the atmosphere does the halo.

### 3.4 The post chain

`environments/post/grade.gdshader` runs on a full-screen `ColorRect` in a `CanvasLayer` at layer −1
(below the HUD, so the world is graded and the interface is not), instanced by every preset and by the
character stage's own viewport. Order:

1. **Exposure** — a linear multiply on the display-encoded frame.
2. **ASC lift / gamma / gain** — per channel, from the colour script.
3. **Black toe** — `[black_point, 1]` remapped to `[0, 1]`. This is what guarantees the black floor:
   the milky bottom of the AgX curve is cut away and cannot come back.
4. **Contrast** around mid grey, then **saturation** around the pixel's own luminance.
5. **The colour script** — three luma zones (`shadow_zone`, `highlight_zone`), each pulling the frame
   toward the hue that owns it.
6. **Filmic knee** above 0.75: `1.0` maps to about 0.87, so a practical's core rolls off in its own
   colour instead of clipping to white.
7. **Chromatic aberration** — per-channel offsets that scale with `radius^ca_power`, so the centre of
   the frame is clean and only the edges split.
8. **Vignette** and **grain** (weighted into the shadows, low amplitude).

Every number lives in `scripts/lighting/colour_script.gd`, which also states the colour script in
words. Change a value there; the presets and the character stage both follow.

| Preset | Black point | Saturation | Contrast | Knee | Aberration | Vignette | Grain |
|---|---|---|---|---|---|---|---|
| exterior_haze | 0.034 | 1.24 | 1.14 | 0.60 | 0.0016 | 0.34 | 0.014 |
| drop_storm | 0.004 | 1.16 | 1.12 | 0.75 | 0.0012 | 0.44 | 0.020 |
| interior_facility | 0.012 | 1.22 | 1.14 | 0.90 | 0.0018 | 0.46 | 0.018 |
| menu | 0.000 | 1.14 | 1.10 | 0.85 | 0.0020 | 0.52 | 0.016 |

**Bloom** is the environment's glow pass, not the shader: `glow_hdr_threshold` 1.05 (only emissives
above white bloom, never lit architecture), `glow_hdr_luminance_cap` 6–7 (a practical's core cannot
reach white), screen blend, levels 2–5 weighted 0.35 / 0.6 / 0.45 / 0.16.

### 3.5 Measured targets (the numbers "not blown out" means)

`tools/lighting_suite.gd` renders the fixed proof set and prints, per frame: mean luminance, median,
p1/p95/p99, peak, the white-clipped fraction and the mean luminance of the darkest 2% (Rec.709 luma on
the display-encoded frame). `tools/measure_frames.gd` measures any set of PNGs the same way, which is how
the targets below were calibrated: **against the Marathon stills in `docs/style-refs/`**, not against
taste.

| Still | mean | peak | white-clipped | darkest 2% |
|---|---|---|---|---|
| `marsh-runners-haze.jpg` | 0.345 | 0.941 | 0.00% | 0.000 |
| `marsh-exterior-teal-fog.jpg` | 0.346 | 0.828 | 0.00% | 0.035 |
| `exterior-seal-band-haze.jpg` | 0.394 | 0.929 | 0.00% | 0.039 |
| `interior-violet-practicals.jpg` | 0.144 | 0.937 | 0.00% | 0.009 |
| `interior-dark-signage.jpg` | 0.206 | 0.980 | 0.01% | 0.035 |
| `waterline-cyan-signal.jpg` | 0.253 | 0.988 | 0.03% | 0.000 |
| `lobby-runner-select.jpg` | 0.129 | 0.937 | 0.01% | 0.027 |

What that says: the references run 0.13–0.39 mean, **a peak of 0.83–0.99** (there is always something
bright in the frame — a practical, a specular, the sun's haze) and **essentially zero white clipping**
(≤ 0.03%). The targets follow:

| Measure | Target |
|---|---|
| White-clipped fraction (all three channels ≥ 0.98) | **≤ 0.05%** — a saturated signal colour has one channel at maximum by definition and is not clipping |
| Peak luminance | **0.80–0.99**: a frame needs its bright accent, and it must not reach 1.0 |
| Darkest 2%, exterior day | **≤ 0.05** (the stills sit at 0.000–0.039) |
| Darkest 2%, interior or night | **≤ 0.03** |
| Mean luminance, exterior day | 0.28–0.38 |
| Mean luminance, night | 0.10–0.22 |
| Mean luminance, interior | 0.12–0.22 |
| Sky-only frames | exempt from the darkest-2% row: a clear sky has no shadow, and §3.3's star field sets its own floor |
| Bloom | only pixels above 1.05 bloom; no lit wall does |

**Emissive and light caps** (`tools/audit_lighting.gd`, enforced by `tests/lighting_smoke.tscn`).
Each row is in one of two classes, and the class decides the ceiling:

| Class | Kind | Cap |
|---|---|---|
| steady | Emissive surface (walls, strips, screens, deck displays) | `emission_energy_multiplier` ≤ 2.2 |
| steady | Emissive signal (lamp cores, strobes, markers, hazard) | ≤ 3.0 |
| steady | Interior kit emissive (after `InteriorMaterials`) | ≤ 1.9 |
| steady | A light's `light_energy` | ≤ 6.0 |
| transient | A light or emissive inside a one-shot effect, pulsed down over a declared lifetime of ≤ 16 frames | ≤ 28.0 |

**Steady** means the light or emissive persists: architecture, strips, screens, lamp cores, ambient
glows, a hardware prop's arcing light. **Transient** means it is part of a one-shot effect and the
asset declares the frame count it is pulsed down over — `light_frames`, `flash_frames` or
`glow_duration` on the scene root, or the same name as a constant in the script that builds it. The
audit reads that declaration off the asset, so there is one number in one place:

| Effect | Declared lifetime | `light_energy` |
|---|---|---|
| Impact contact flash | 1.5 frames (`light_frames`) | 0.9–4.0 |
| Muzzle flash | 2 (`light_frames`) | 16 rifle / 10 pistol |
| Blade clash | 2 (`light_frames`) | 9.0 |
| Spark prop arc (4 scenes) | 7.2 (`glow_duration` 0.12 s) | 3.4–4.6 |
| Blast | 10 (`light_frames`) | 26.0 |
| Bridge fallback flash | 3.6 (`GLOW_DURATION` 0.06 s) | 4.0 emissive |

An effect with no declared lifetime is steady however it is spelled, which is the point: a glow that is
authored on and left on is a lamp, and it does not become a flash by living in `scenes/vfx/`.

#### Why the transient ceiling is 28.0

It is measured, not chosen. `tools/vfx_frame_audit.gd` sweeps a light pulse's energy in the three proof
rooms (a dark room, a lit room, a night exterior) at the reference 60 fps and measures every frame of
it. What breaks first is not white clipping — the grade's knee holds even the brightest pulse at a peak
of 0.886 — but **readability**: the energy at which the flash stops lighting the wall in front of it
and starts lifting the whole frame's floor, so the room loses its shadows. That is the darkest-2% row
of the table above, checked frame by frame instead of per still:

| Energy | Frame mean, dark room | Peak | White-clipped | Darkest 2% |
|---|---|---|---|---|
| 6.0 (a practical's cap) | 0.264 | 0.886 | 0.00% | 0.000 |
| 16.0 (rifle flash) | 0.413 | 0.886 | 0.00% | 0.000 |
| 24.0 | 0.490 | 0.886 | 0.00% | 0.015 |
| **28.0** | **0.523** | **0.886** | **0.00%** | **0.029** |
| 29.0 | 0.531 | 0.886 | 0.00% | 0.032 |
| 30.0 | 0.539 | 0.886 | 0.00% | 0.037 |

The last energy that keeps the frame's darkest 2% at or under the 0.03 floor is 28.0; 29.0 is the first
that fails. So a transient light may run to **28.0** and no further, and the wall it is pointed at is
allowed to go as bright as it likes (the rifle flash takes it to 0.86 for one frame, which is what a
muzzle flash two metres from a wall does).

Two things that number is not. It is **not a licence to be a lamp**: the pulse has to be counted in
frames by `VFXTiming`, and anything that holds a light for longer than 16 frames is steady and answers
to 6.0. And it is **not a ceiling on emissive cards**, which carry their brightness in shader
`intensity` uniforms the static scan cannot see; those are the measured frames' business below.

#### The rendered check

`tests/run_vfx_frame_smoke.sh` → `tools/vfx_frame_audit.tscn` plays every effect in the library in the
three rooms and holds **every frame of every shot** to the frame limits above:

| Rule | Limit | Why |
|---|---|---|
| White-clipped fraction, any frame | ≤ 0.05% | the strobing/clipping risk: a flash may be the brightest thing in the frame, it may not blow the frame out |
| Peak, any frame | ≤ 0.99 | the bright top of the frame keeps a gradient instead of a flat white cap |
| Frame mean above the room's band | reported, not gated | an explosion *is* a 150 ms flood; the number is printed so the transient ceiling above can be re-derived |
| Darkest 2% lifted | reported, not gated | same: this is the measurement the ceiling came from |

Both proof sides need both halves: the static scan cannot see a shader's `intensity`, and the rendered
pass cannot see a light that is authored in a `.tres` nobody instantiates.

### 3.6 Changing the look

- Preset numbers: edit `tools/build_environments.gd`, run `tools/run_tool.sh build_environments`,
  and mirror the table above.
- Grade: edit `scripts/lighting/colour_script.gd`; there is no other copy.
- Caps: edit `tools/audit_lighting.gd` and the matching row here, then run the lighting smoke.
- A new effect light: declare its frame count (`light_frames` / `flash_frames` / `glow_duration`) in
  the scene it is built into, so the audit classes it instead of guessing. Then
  `godot --path game --resolution 320x180 --fixed-fps 60 res://tools/vfx_frame_audit.tscn --
  effect=<name> room=all` and read its frames; `energy=<n>` re-authors the light before it plays,
  which is how the 28.0 ceiling was measured.
- Re-deriving the transient ceiling: sweep `energy=` until the shadow column breaks, then move the cap
  and this table together.
- Proof: `godot --path game --resolution 1600x900 res://tools/lighting_suite.tscn -- out=<dir>
  tag=<name>` writes the seven-scene set plus the sky sheet and a `stats.json`. Compare before/after
  pairs against `docs/style-refs/`; the numbers in §3.5 are what the review checks.

### 3.7 The landing: the frame that may not go black

A night drop is allowed to be dark. It is not allowed to be **unreadable**, and the moment control
comes back after the fall is where that line is easiest to cross: an aerial frame has the sky, the
weather and the compound in it, and a ground frame two seconds later has a slab, a fence and no
practical aimed at either.

Rules:

- **The touchdown is lit, not brightened.** The insertion apron outside the north fence carries its
  own rig (`scripts/level/landing_lights.gd`, installed by `CompoundLayout._insertion_apron()`):
  three mast floods standing on the plate's own corners, a lamp and a lit hazard bar on the service
  gate, four bollards along the route between them, and two wall-packs on the **outside** of the
  works' north face, 8.2 m up, so the compound glows over the 4.3 m fence. The compound's own yard
  masts and wall lamps all aim *into* the yard and none of them reach the slab outside it — that gap
  was the defect, and the fix is light where the runner's boots are. Signal colour stays under 5%:
  one hazard lane and a marked strip on the plate, not a yellow slab.
- **The fall measures the surface, not the heightfield.** `IntroCinematic._surface_height()` casts a
  ray down the drop column, because the apron stands 4.5 m above the island terrain on its footings
  and the heightfield put the touchdown *inside* the platform. The straight dive has to arrive on the
  poured plate, and `tests/landing_light_test.tscn` flies it headless to prove it.
- **One air, one altitude.** The fall does not re-tune the preset. `IntroCinematic.fog_profile()`
  derives every fog value from the preset's own (`cloud_band()` loads only the 30–168 m deck), so at
  zero altitude the fall is flying in exactly the fog the mission runs in and the handoff cannot
  change the visibility of the ground. `fog_sky_affect` is never written: §3.2 is not optional in a
  cinematic.
- **The runner carries a fallback.** `scripts/player/suit_lamp.gd`: a shadowed 26 m chest cone at
  2.6 energy and a 3.6 m visor fill, off in the bay and through the dive, on at the flare
  (`set_on`). It lights the ground between pools and it is why the runner has a contact shadow.
  It is off by default so the stages that build their own key (§3.2) are untouched.
- **The objective is on screen or indicated at the frame edge.** During the fall the visor's landing
  bracket plus its `LZ 0000 M` readout does it; on the ground `scripts/ui/objective_pointer.gd` draws
  the 2 px acid chevron on the 40 px margin with the caption and range in steel mono, whenever the
  active marker is behind the camera, out of frame or occluded by geometry.
- **Exposure is not touched.** There is no auto-exposure in the chain and none is wanted: the grade's
  exposure is the preset's, and a landing that needed 2× would be a landing without lights.

Measured, storm preset, 960x540, Rec.709 luma (§3.5 method, `game/tools/landing_probe.tscn`, one run
of each mode on one build):

| Point | Before: mean / peak / darkest 2% | After: mean / peak / darkest 2% |
|---|---|---|
| mid-dive | 0.2331 / 0.5725 / 0.0039 | 0.2302 / 0.5608 / 0.0039 |
| 2 m above the plate | 0.0250 / 0.0392 / 0.0140 | 0.1763 / 0.6392 / 0.0432 |
| touchdown | 0.0246 / 0.0392 / 0.0139 | 0.1656 / 0.6275 / 0.0448 |
| +0.5 s | 0.0241 / 0.0392 / 0.0136 | 0.1749 / 0.6157 / 0.0330 |
| first frame the mission controls | 0.1571 / 0.8902 / 0.0254 | 0.1843 / 0.8902 / 0.0356 |
| +6 s on the apron | 0.1608 / 0.8902 / 0.0192 | 0.2084 / 0.8902 / 0.0455 |

The landing's darkest 2% sits at 0.033–0.045 against the night cap of ≤ 0.03 in §3.5: the mast floods'
in-scatter fills the shadows within 30 m, which is exactly what makes the plate read as *lit* rather
than as a pool floating on black. The frame still measures as night (mean 0.17, median 0.11); the
alternative — pulling the volumetric scatter out of the shot — takes the fog shafts with it.

A peak of 0.039 is a black screen — nothing in the frame above 4% — and that is what the player saw
at the moment control returned. The floors the build is held to:

| Measure | Floor |
|---|---|
| Mean luminance, every rendered frame of the touchdown and the 6 s after it | **≥ 0.08** |
| Peak luminance, same window | **≥ 0.45** (something lit: a practical, a lit surface or the marker) |
| Objective | on screen, or the edge indicator is showing |

The 0.08 is a *failure* line, deliberately below the night band (0.10–0.22): a frame at 0.09 is moody
but still a place, a frame at 0.025 is a black screen with a hint of fog in it. The band is the
target; the floor is what the suite refuses to ship.

Guards: `game/tests/landing_light_test.tscn` (headless: the rig and its caps, the gate and bollard
route, the works over the wall, the plate standing clear of the heightfield, the fog continuity, the
suit lamp, the chevron maths, and the straight dive landing on the plate) and
`game/tests/landing_readability.tscn` (a real renderer, run by `game/tests/run_landing_smoke.sh` in
two windows — the fall's touchdown and the mission's first seconds — measuring every rendered frame
with the interface hidden and reporting SKIP where no display exists).

## 4. Material language

There are only a few materials, each clean and tactile: "textures that suggest their real-world equivalents: metals, glass or synthetic fabrics… tactile yet minimalistic." Use Godot `StandardMaterial3D` (or ORM textures exported from Blender) with these targets:

| Material | Albedo | Roughness | Metallic | Notes |
|---|---|---|---|---|
| Painted hard-shell (armour, crates, vehicles) | flat palette colour | 0.40–0.50 | 0 | satin finish; Killshot red 0.42 |
| Gloss polymer / joints | `#1C1E21`–`#222428` | 0.20–0.30 | 0 | clearcoat 0.5 / clearcoat roughness 0.2 |
| Anodised / bare metal | `#8E9499`–`#B5BABD` | 0.30–0.40 | 1 | rails, barrels, sword blade (blade roughness 0.18) |
| Rubber / grip / tread | `#141517` | 0.80–0.90 | 0 | fine bump from a stipple normal, never a texture photo |
| Textile (Sentinel cape, straps) | palette colour | 0.80 | 0 | `backlight` off; sheen via rim 0.3; graphics printed on |
| Facility concrete / composite | `#6B7177` / `#D9DCD6` | 0.65–0.75 | 0 | large panel lines every 1–2 m, no grime layer |
| Glass / visor | tint `#8DC1EC` | 0.05 | 0 | transparency alpha 0.35; or opaque gloss with emissive glyph |
| Emissive signal | palette signal colour | 0.4 | 0 | emission energy 3–5 (HDR, blooms) |

Finishing rules:
- **Wear is restrained.** Use edge highlights from a small bevel plus sparse chips on corners that would really get hit. No dirt overlays, no rust, no photo textures.
- **Colour blocking follows construction.** A colour change happens at a panel seam, never across one.
- **Texel density:** heroes and weapons 1024 px/m (2048 maps); props 512 px/m; architecture uses trim sheets plus decals.
- **Normals** come from bevel bakes and panel lines only. Keep polycounts honest; silhouettes come from chamfered planes.
- **Graybox:** `materials/graybox_grid.gdshader` draws a world-space 1 m / 4 m grid. Swatch materials are `gb_concrete`, `gb_hull_white`, `gb_graphite`, `gb_cobalt`, `gb_safety_orange`, `gb_crimson`, `gb_foliage`, `gb_trunk`, `gb_hazard`, plus emissive `gb_signal_acid / magenta / cyan / alarm_red`.

---

## 5. Graphic typography and decals

Marathon's world is covered in functional graphics: big numbers, labels that name the object, arrows, barcodes and pixel glyphs, hazard stripes, and sponsor-style corporate marks. They are flat, high contrast and crisply edged.

### 5.1 Typefaces

| Role | Marathon uses | SECTOR 44 uses (OFL, in `game/assets/ui/fonts/`) |
|---|---|---|
| Display / wordmarks / big numbers | KH Interference (condensed, squared) | **Saira ExtraCondensed** Bold / SemiBold |
| Second heading (wide) | custom Shapiro Wide 65 | Saira ExtraCondensed SemiBold, tracked +40 |
| Body, microtext, labels | Fraktion Mono | **Space Mono** Regular / Bold |

Type rules:
- Display text and labels are ALL CAPS. Taglines and lore lines are lowercase mono ("somewhere above the island, the hatch is opening."), following Marathon's lowercase "somewhere in the heavens".
- Use `//`, `-` and `[ ]` as separators. Use two-digit indices (`01`, `02`). Pair a code with a name: `KR-01 // KIRCHHOFF FRAME`.
- Mono microtext runs 11–14 px at 1080p in `steel #8E9499`. Only key labels are `acid`.

### 5.2 Decals in the world

- **Godot setup:** use `Decal` nodes with albedo PNGs on transparent backgrounds. Keep `upper_fade` / `lower_fade` at 0.05 so decals don't bleed around corners, and turn on `distance_fade` beyond 40 m for small labels. Samples are in `game/materials/textures/` (`decal_hazard.png`, `decal_sector.png`, `decal_seal_band.png`).
- **Colours:** use `bone` on dark paint and `void` on light paint. Hazard is `hazard_yellow`/`void` at 45°, stripe width equal to gap width (≈ 8 cm on architecture, 2 cm on props). Wayfinding chevrons are `acid`.
- **Kinds of mark:**
  - Big zone or bay numbers (`02`, `L96`): 0.6–2 m tall, Saira.
  - Function labels (`SEAL`, `ATTACH`, `MED`, `C-1`, `chg.`, `Div.`).
  - Repeating text bands ("SEAL — SEAL — SEAL" along a beam).
  - Crosshair `+` registration marks.
  - Pixel/QR glyph blocks.
  - Barcodes.
  - Corporate marks (UESC, CyberAcme style), on our own fictional corps only.
- **Placement:** follow construction lines. Put marks on panel centres, along edges, or wrapped round a corner as one band. Don't scatter them randomly.
- **Text spelled in a reference is reproduced exactly.** Examples: Sentinel's `R—S`, `UESC`, `N1–N4`, `ATD://443`, `C-1`, `chg.`, `Div.`, `ABD`, `MT.→`; the rifle's `QDC`, `TNSN SPEC`, `TENSION SPEC BAND`; the pistol's `BLANK SLATE`; the chip's `CAPTAIN` / `EXP`; the medkit's `UNSC`; the airship's `22` / `manta`.

---

## 6. HUD and UI language

The source is the Antibody screen graphics, the lobby/shells menus and the in-game HUD (`style-refs/lobby-runner-select.jpg`, `ui-pointcloud-avatar.jpg`, `effects-hud-states.jpg`).

### 6.1 Structure
- **Canvas:** 1920×1080 reference, `stretch_mode = canvas_items`, `aspect = expand`. Menus use 120 px outer margins and the HUD uses 40 px. Align everything to a 16 px grid.
- **Backgrounds:** `void #0A0B0D` with acid `+` registration marks every 64 px at 20% alpha, faint 2 px scanlines and a soft vignette (`ui/shaders/grid_backdrop.gdshader`). A scrolling acid/void hazard band at the bottom edge (`ui/shaders/hazard_stripes.gdshader`, 28 px period).
- **Panels:** chamfered rectangles, with the top-right and bottom-left corners cut and the other two square. In Godot: `StyleBoxFlat` with `corner_radius_top_right = corner_radius_bottom_left = 12–22` and `corner_detail = 1`, which turns the rounding into a straight chamfer. Fill is `#111316` @ 92%; border is 1 px `#2A2E33`.
- **Buttons:** dark chamfered bars with Saira SemiBold 36 caps, left-aligned, and a mono two-digit index outside on the left. **Hover** turns the border acid, adds a 6 px left accent bar and turns the text acid. **Pressed** fills with acid and turns the text void. **Focus** is a 2 px acid outline. Gamepad and keyboard focus always show.
- **Chips:** small acid tags with void mono bold text (`ASSAULT`, `INFILTRATOR`). A runner chip uses the runner's primary colour.
- **Bars:** flat and square-ended. Health is acid, shield is cyan, and backing is `#1C1E21`. Thin is better: 12 px health, 5 px shield.
- **Theme:** `game/ui/theme/drop_theme.tres`, built by `tools/build_theme.gd`. Type variations: `Title`, `Heading`, `Subheading`, `Body`, `Micro`, `MicroAccent`, `Index`, `ChipLabel`, `AccentChip`, `CardButton`.

### 6.2 In-game HUD
- Bottom-left: vitals (runner chip, health, shield). Bottom-right: weapon name (mono) and ammo (Saira 56). Top-left: zone and objective. Top-right: status. Centre: four-tick acid crosshair, 2 px, with a gap that opens with speed and closes when aiming.
- In-world text gets a 1 px void shadow, not a panel, so the world stays visible.
- Objective and extraction markers use acid, threats use `signal_red` and allies use cyan.
- **The objective log is compact.** One chamfered panel on the right holds the objective the runner is
  on — two-digit index, state colour, its words in condensed caps — and counts the rest behind `TAB`.
  Five right-aligned rows across the frame is the failure mode this replaces.
- **The sheet is a table, not a collage.** `game/scripts/ui/hud_layout.gd` places every cluster; a still
  and the layout suite measure the same rects. The UI scale setting grows the clusters but is capped so
  the virtual sheet never falls below 1280×720, the smallest canvas the table is designed for.
- **The facility map is a schematic** in this section's language, never a satellite image: chamfered
  room outlines with one cut corner, hatched unknowns, Saira room names, Space Mono codes, acid for the
  runner and his objectives, `safety_orange` for clearance gates, `signal_red` for the ordnance spaces.
  Neuromancer unfolds it on the tablet (cyan ink, a bezel with a chin and scanlines); the other two
  bring it up on the suit's visor (acid ink, corner brackets). Contract: [facility-map.md](facility-map.md).
- When the active objective is behind the runner, out of frame or occluded, the HUD puts an acid
  chevron on the 40 px margin pointing at it, with the caption and the range in mono microtext, and
  no panel behind it (`scripts/ui/objective_pointer.gd`). The frame is never left without either the
  marker or the chevron: that is the readability floor in §3.7.

### 6.3 The shell

The shell is every screen around the mission: boot, first-run setup, main menu, character select,
briefing, loadout, settings, controls, credits, the pause overlay and the mission report. They share
one chassis — `DropUi.screen_header()` for the kicker / hero title / note / rule block,
`DropUi.build_backdrop()` and `build_corner_marks()` for the frame, `BootSequence` for the staggered
entrance, `DropUi.footer_build()` and `footer_hint()` for the build stamp and key hints. A screen never
places its own header metrics: the helper derives the note and rule positions from the title size so a
heading cannot grow into the next line.

Rules:
- **Every screen is escapable.** A `BACK` row bottom-left, `ESC`/pad B bound to the same action, and
  focus on a real control when the screen opens (`DropUi.focus_first`).
- **No dead buttons.** A row either opens a route from `scripts/ui/screen_nav.gd` or writes a setting.
- **The same type scale.** Hero titles are 76–168 px Saira ExtraCondensed; body and labels are Space
  Mono 11–15; nothing is set smaller than 10 px at 1080p.
- **Settings show their own state.** A toggle writes ON/OFF in words as well as filling acid, a stepper
  shows its value, and the audio rows read the mixer back rather than repeating the slider value.

[docs/ui-shell.md](ui-shell.md) has the screen table, the navigation map and the settings checklist.

### 6.4 Motion
- **Glitch accents:** every 2.5–5 s, display type gets a 140 ms RGB split: magenta `#FF1E9E` and cyan `#18E6F0` ghosts, offset ±6–16 px. Use it on titles and state changes only, never on body text.
- **State panels** follow effects.gif. Glowing sine waves sit inside chamfered frames, and an icon box sits on top of the main frame. Waves animate continuously (period ≈ 1.2 s). On a state change the panel flickers through 2–3 frames of horizontal displacement plus scan bars, then settles in the new hue.
- **Transitions:** 120–200 ms cuts and slides, plus pixel dissolves (8–16 px blocks). No soft fades longer than 250 ms.

---

## 7. VFX look

Sources: references/effects.gif (HUD states and the glow/glyph language), the gameplay reveal trailer
(muzzle flashes, tracers, shield bubble, point-cloud deaths, pixel glitch transitions), the launch
trailer, and — for timing — the reference pass in [vfx-references/](vfx-references/SOURCES.md)
(high-speed muzzle-flash studies, a 122 mm blast breakdown, AAA tracer technique and the blackbody
cooling ramp).

**Every phase is counted in frames at 60 fps and lives in one place**: `scripts/vfx/vfx_timing.gd`.
The table per class is in [vfx-references/frame-studies.md](vfx-references/frame-studies.md), and
`tests/vfx_timing_test.tscn` fails the build if a flash grows past its frame count.

| Effect | Look | Godot recipe |
|---|---|---|
| Muzzle flash | **2 frames.** A clipped white core (HDR 14, so it blooms), a hard-edged star of 4-6 spikes in the weapon's signal colour held one frame longer than the core, a barrel cone that shrinks over 4, and a 2-frame `OmniLight3D` pulse (energy 16, range 9 m) that tints the weapon, the character and the wall behind. Smoke starts the frame *after* the light is out. | `scenes/vfx/muzzle_flash_{pistol,rifle}.tscn` (`VFXMuzzleFlash`), `fx_star` + `fx_cone` shaders, frame staging in `_frame_cards()`; light driven by `VFXEffect.pulse_light()` |
| Tracer | A hot head dragging a tail that **stretches with speed**: clipped white cap, tail = 0.033 s of travel, three crossed quads so it never reads edge-on. 3 frames at the head. | `VFXTracer` (`fx/tracer.gd`), `fx_streak` shader; rifle 460 m/s, pistol 300 m/s |
| Impact | **One frame** of contact flash, then material. Metal: bouncing sparks with a molten rim. Concrete: spall plus a 48-frame dust sheet. Glass: spinning shards and a radial fracture. Flesh: fluid droplets and red mist, no sparks. Armour: signal-red sparks. | one scene per surface (`impact_*.tscn`), `fx_spark_body` / `fx_debris_body` particle shaders (gravity, drag, bounce off the local y=0 plane, blackbody cooling), `fx_soft` for dust |
| Sword swing | One crisp arc ribbon, white cutting edge over acid, 8 frames of blade history, deeper and whiter with speed. No sparkles. | `VFXSwordTrail` + `fx_sword_trail` shader with a `speed` uniform written each physics frame |
| Blade clash | The hottest, shortest event in the game: 2-frame white star, 9-energy light, 30 frames of sparks at 70° bouncing off both blades and the floor | `parry_sparks.tscn` |
| Blast | 2-frame flash and a 26-energy light (the transient ceiling, §3.5), a fireball that swells and cools over 10 frames, two shockwave rings accelerating out over 12, 84 tumbling debris chunks, 40 hot shards, 26 embers, and a 150-frame soot column that comes out *lit* by the fireball and goes cold | `explosion.tscn` (`VFXExplosion`), `fx_ring` + `fx_glow` shaders |
| Death / takedown | The shell disintegrates into a point cloud: cubes or pixels in the runner's colour, drifting up, then cut by a horizontal glitch band | `GPUParticles3D` emitting from mesh surface points, cube particles 1.5 cm, 400–800 count, plus a screen-space glitch pass |
| Shields / scan | Cyan-to-blue faceted bubble, fresnel rim, slow hex shimmer | spatial shader: fresnel `pow(1-dot(N,V),3)`, additive, `#22E0D6` |
| Live wire (tendril lash) | Electricity that crawls *along* a cable: kinks, short forks that leave the wire and die, re-rolled 30 times a second while the cable moves. Acid `#C8FF1E` glow with a near-white core, thin enough to read as a wire (≈1 cm) rather than a slab, from the shoulder camera | `ElecStrand` (`scripts/vfx/elec_strand.gd`): two crossed quads swept along a polyline, unshaded, additive, HDR ×3, reswept at `mesh_hz` |
| Electric discharge | One hard white-hot star, an acid halo, an air shockwave ring, a 7-energy omni pulse, then ionised sparks and embers **falling** after the strike | `scenes/vfx/tendril_discharge.tscn` via `VFXSpawner.spawn_tendril_discharge()`; the same scene in cyan is the Faraday refusal |
| Heal / medkit | Acid ring sweep up the body, small `+` glyph particles | `GPUParticles3D` with a `+` texture, acid HDR ×2 |
| Pickup glint | Rotating square outline plus `+`, acid; mono label on approach | `Sprite3D` billboard plus `Label3D` |
| Screen glitch (damage, state change) | RGB split, block displacement, scanlines, 2–6 frames | full-screen `canvas_item` shader on a `ColorRect` in a CanvasLayer |
| Freefall | Streaking fog wisps and cloud layers passing the camera, wind lines | large soft `GPUParticles3D` cards in storm teal plus `FogVolume`s |

Shared rules: particles are **geometric** (squares, lines, `+`, arcs), never organic smoke puffs.
Shading is unshaded and additive with an HDR colour, so glow does the softening. Lifetimes are short,
and the flash is always the shortest thing in the effect. Colour comes from the signal palette.

**Light and air.** Every effect that represents a light source carries a real `OmniLight3D`, driven
down over an exact frame count (`VFXEffect.pulse_light`), so a shot genuinely tints the wall behind
it for two frames and then stops. Every additive card also reads the level's fog through
`VFXAtmosphere`: `vfx_atmosphere.gdshaderinc` attenuates it with distance and adds a scattered halo,
so a tracer blooms in heavy fog and dims at range, while smoke (alpha blended, engine-fogged) sits
*inside* the haze instead of on top of it. Wet weather cuts spark lifetimes to 55%.

## 8. Environment and vegetation

### 8.1 Island and facility
- **Island exterior:** low marsh and shoreline, algae ponds and channels in `marsh_teal`, with white-hull modular facility blocks colour-blocked in cobalt, orange or teal on one face each. Large-number decals on buildings. Distant monoliths and towers read through haze.
- **Facility interior:** hull-white walls and graphite floors. One colour-blocked feature wall per room (cobalt, teal or orange), neon strip lighting, function labels on everything, and hazard edges at drops and doors.
- **Parkour metrics** (match the controller in `scripts/player/third_person_character.gd`):

| Element | Size |
|---|---|
| Hurdle | 0.3–1.05 m thin obstacle (a railing) → hurdle |
| Speed vault | ≤ 1.3 m thin obstacle, taken at ≥ 0.6 × run speed |
| Crate vault | ≤ 1.45 m and ≤ 1.5 m deep (a crate) |
| Window dive | opening with a 0.55–1.5 m sill and ≥ 2.3 m head; the body needs 1.0 m of capsule |
| Mantle | ≤ 2.35 m to a standable top |
| Ledge | 1.5–2.55 m above the feet → grab, hang, shimmy, pull up |
| Climb | flagged surfaces only (`ClimbSurface`), ≤ 3.4 m per attach |
| Jump gap | ≤ 3.3 m at run, ≤ 5.2 m at sprint (jump apex ≈ 1.27 m) |
| Burst gap | ≤ 8.0 m (thruster burst adds ≈ 6.9 m of height and ≈ 3.2 m of travel) |
| Door | 2.6 m wide × 3.0 m high |
| Corridor | ≥ 3 m wide, ceiling ≥ 4 m (the camera needs room) |
| Cover | low 1.0 m, high 1.6 m |
| Stair | rise 0.25 m, run 0.4 m, with ramp collision |
| Walkable slope | ≤ 46° |
| Crate | 1.2 m cube, as in the graybox |

### 8.2 Vegetation (Dire Marsh-style)
- **Umbrella pines:** thin, slightly leaning trunks 7–12 m tall in `trunk #3B3F37`, topped by flat layered canopy pads in `foliage #2F4A3F`. They are the signature silhouette against haze. Group them in clusters of 3–7 with open gaps; they never form a solid wall.
- **Ground cover:** reed and grass clumps in desaturated olive (`#5A6B4E` → `#7C8B63`), 0.4–1.2 m tall, wind-swayed via vertex shader. Algae mats on water in `marsh_teal`.
- **Scale:** vegetation stays realistic (no oversized stylised leaves). Mid-range foliage is billboard or card-based to keep the frame clean. Keep foliage saturation below the signal colours so props and markers still pop.
- **Godot:** use `MultiMeshInstance3D` for grass and reeds and a `visibility_range` LOD on trees. Foliage is alpha-scissor, not alpha-blend; double-sided canopies use `cull_disabled`.

### 8.3 Composition
- Every vista needs one landmark in signal colour (beacon, orange monolith band, acid extraction light) to steer the player through the fog.
- Interiors frame the exit with light: the brightest thing in a room leads onward.

---

## 9. Reference translations

How each reference maps into the game. The reference is followed exactly; this section only says how to build and finish it.

| Reference | What it shows | How it translates |
|---|---|---|
| **sentinel.webp** | Cobalt-blue caped humanoid, front/side/back/detail. Navy-black under-suit and limbs. Light grey/white helmet dome with black centre stripes, a twin-antenna headset (the side reads `UESC` / `K`, the back `ABD`), and a red `丰`-style glyph floating as a holographic projection in front of the face. Torso plates carry `R—S` with `UESC` microtext and a white `♆`-style glyph. Pale yellow-lime shoulder and back blocks carry `C-1`, `chg.`, `Div.`, a hazard-chevron bar and `U E S C` letters. The cape is split up the back: black `UESC` lettering down the left side, a dark central `♆` glyph and white `丰丰` glyphs, with yellow square-with-circle marks on both halves. Leg marks `N1–N4` and `ATD://443`. Pixel-checker boot blocks and grey hands. | Cobalt `#1A2BE6` painted shell (rough 0.45). Navy `#050915` polymer under-structure. Cape is a separate cloth mesh with its own bone chain (brief §technical) and its graphics printed in the albedo. The white helmet dome keeps its black stripes; the `ABD` back and `UESC` side markings are decals. The face glyph is a holographic element (transparent emissive quad, red ×3), not paint. Shoulder blocks `#D9E07A`. Every glyph and letter placed as shown, front and back. Detail panel lighting (deep blue key, red hologram) becomes the character select look for Sentinel. |
| **sword.jpeg** | Long straight double-edged blade with a central fuller and a spear-point tip. White segmented guard with swept fins and a full white segmented knuckle-bow (D-guard) that runs from the guard down to the pommel. Round central hub over a dark grey sword body, and a red gem set in a dark housing on the guard's forward face. | Blade is bare metal (rough 0.18, metallic 1). Guard and knuckle-bow are white painted hard-shell with graphite seams and dark segments between the white plates. The sword body between the guard and the pommel is dark grey. The red gem is emissive `#E02A33` ×2. The swing VFX in §7 uses its white and acid palette. Grip marker at the hilt centre. |
| **pistol.jpeg** ("BLANK SLATE, Deluxe V11 Punch Weapon") | Boxy light-grey pistol with a stepped top block and a dark grey upper slide. Black diagonal-stripe panel on the front lower block / magazine housing; the pistol grip has a grey pixel/dot-matrix pattern. `+` registration marks, `ext.`, `2C`, `ATD://443`, `STND`, `R8E` and other mono codes, a black starburst glyph, an orange accent panel on the slide, a lime trigger guard insert and a black pixel-glyph strip. Shown on a cobalt 3D backdrop, with a black item card reading `BLANK SLATE`, the mono line `Deluxe V11 Punch Weapon` and a `LOCKED` chip. | Light-grey shell `#B9BDC2` (rough 0.45) with a graphite slide block. Grip stripes on the front block, pixel-dot grip, `+` marks and mono codes as decals and materials. Orange `#FF6A1A` and lime `#C8FF1E` accents only where shown. The cobalt is the preview backdrop, not the card: our item-card style is the black card (white name, mono subtitle, `LOCKED` chip) with the cobalt preview panel behind it. |
| **rifle1-3.webp** (QDC "TNSN SPEC") | Long rail rifle: black polymer body with grey rails. White painted side panel with an orange `⟪═══►►` arrow stripe. `QDC` wordmark (square, chamfered letterforms) with `TENSION SPEC BAND / GH-C13K-ET982-550` microtext. Orange checker block on the receiver. Blue-glow end caps. Square scope blocks. Foam-textured black stock. | Graphite polymer body (rough 0.3), anodised grey rails, white painted panels, `safety_orange #DC5235`. Foam stock uses a rubber material with a fine stipple normal. All lettering is reproduced exactly as decals, including the square letterforms of `QDC`. Blue end-cap emissive `#373883` → `#4C6BFF`. Muzzle flash and tracer in orange and yellow. |
| **bomb.jpeg** | Missile-shaped bomb. Dark gunmetal-grey nose with several glowing blue windows (one large oval in the nose, more around the shoulder), a small orange nose tip, and a yellow/black hazard collar carrying four small orange fins. The mid-section is an exposed bundle of glowing cyan-blue tubes with red/copper caps and black cabling. Behind it a copper-orange cylinder with a green-screened keypad and a black clamp band. The tail is dark bronze with four large orange fins. | The objective prop keeps exactly this construction and these colours. Finish: gunmetal nose (`#4A4C50`, rough 0.35, metallic 0.6), hazard collar in `hazard_yellow`/`void`, fin paint `#E07A2A`, exposed tubes as emissive capsules alternating `#3FC2EB` ×3 and copper `#AA6840`, a real glass window over the glowing nose core, a green LCD keypad, and a bronze tail. Graphic realism comes from the lighting and crisp bevels, not from restyling it. Carry state adds an acid objective marker. |
| **chip.jpeg** | Dark-framed ID cartridge with a pink face label reading `CAPTAIN`, a `+` mark, `EXP`, and gold contacts. | Clearance ID for the sector gate. Graphite polymer frame, pink `#E64367` printed label with the exact lettering, gold contacts `#FFD97E` (metallic 1, rough 0.25). Glow-outline pickup state uses pink, the reference's own colour. |
| **medic-kit-on-belt.jpeg** | Black hard-case medkit with a lime `#C8EF2A` handle and frame straps, a teal `#4CCCBB` canister, a steel flask and `UNSC` lettering with sticker badges, clipped to a belt on white armour. | Medkit prop and belt attachment: graphite case (rough 0.5), lime powder-coat straps, teal canister, brushed-steel flask, decals as shown. Its lime is our `acid` family, which ties healing VFX and UI to it. Belt slot is a `BoneAttachment3D` on Hips. |
| **airship.jpeg** ("manta") | White and orange twin-hull drop ship with a dark canopy over the forward hub, gloss-black forward intake lips with white trim, orange forward hull sides carrying `22` and `manta` livery, orange outer thruster pods and tail accents. | Drop ship for the opening. Hull white `#E5E9E9`, orange `#E5541C` livery, gloss-black intakes, dark tinted canopy. Shown in the `drop_storm` preset: low cool rim sun, fog streaming past, orange as the one signal colour in frame. |
| **effects.gif** | Three animated HUD state clusters (CONTAINED, UNLEASHED, TRANCE). Chamfered dark panels, glowing sine waves, icon boxes, ring gauges, glitch flicker. | Defines the HUD state system and chamfer language in §6 and the state colours in §2.5. Its wave/ring widgets are the ability and status meter templates. |

### Captured style stills (`docs/style-refs/`)

| Still | Translation |
|---|---|
| `graphic-realism-card.jpg` | The definition card. Acid `#C8FF1E` on void with monospace display. Our menu kicker style. |
| `palette-accent-bars.jpg` | Signal palette source (§2.2). Diagonal cyan/white stripes: hazard-band motif. |
| `marsh-exterior-teal-fog.jpg`, `marsh-runners-haze.jpg` | `exterior_haze` / `drop_storm` targets: teal haze, umbrella pines, colour-blocked facility, bright water. |
| `exterior-seal-band-haze.jpg` | Repeating "SEAL" text band, teal paint block on white hull, bright cyan-white fog. This is the `decal_seal_band.png` pattern. |
| `vehicles-numbers-fog.jpg`, `teal-wall-glyph.jpg` | Big numbers (`L96`) and single glyphs on large flat colour fields. Decal scale reference. |
| `interior-cobalt-floor.jpg`, `interior-violet-practicals.jpg`, `facility-green-accent.jpg`, `interior-dark-signage.jpg` | `interior_facility` targets: one saturated feature colour per space, hard practicals, dark voids, labels on doors (`OPEN`). |
| `decal-typography-closeup.jpg` | Close-range decal density: overlapping mono codes, `SEAL` repeats and a large `CR` mark on a painted plate. |
| `waterline-cyan-signal.jpg` | Night/emissive contrast: cyan practicals on dark teal, a yellow tracer line. |
| `ui-pointcloud-avatar.jpg`, `lobby-runner-select.jpg` | Point-cloud dissolve VFX, character select stage (navy floor, red `×` marks, a single runner under a key light), lowercase/mono menu list. |
| `effects-hud-states.jpg` | Frame from references/effects.gif for quick lookup. |

---

## 10. Checklist for any new asset

1. Match the reference's form, colours and every marking. Check the reference side by side (CREW rule).
2. Use 2–4 materials from §4 with flat colour blocks that follow seams.
3. Add function labels, numbers or stripes per §5, and reproduce reference lettering exactly.
4. Use real-world scale (§8 metrics). Origin, axes and attachments follow the design brief.
5. Check it under `exterior_haze`, `drop_storm` and `interior_facility` in `scenes/levels/graybox.tscn` (F2 cycles the presets). Signal colours must read at 20 m; nothing should clip to white under AgX.
