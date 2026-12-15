# DROP style guide: Marathon graphic realism

This is the art direction contract for every DROP thread: characters, weapons, props, environment, VFX and UI. It is built from Bungie's *Marathon* (2025/26), the Antibody/Michael Rigley interface work on the [Behance MARATHON](https://www.behance.net/gallery/205038723/MARATHON) project, the ["Marathon Art Style Breakdown"](https://www.youtube.com/watch?v=JHApRRthYgQ) video, the gameplay reveal and launch trailers, and Dire Marsh gameplay footage. Stills I captured are in [style-refs/](style-refs/). Where an asset has a reference in `references/`, **the reference wins**: model its form, construction, colours, markings and lettering as shown, then finish it with the rules below. Never swap in an original design.

Godot values in this guide match the files in `game/` (lighting presets in `game/environments/`, UI theme in `game/ui/theme/drop_theme.tres`, graybox materials in `game/materials/`). If you change a value in one place, change the other to match.

---

## 1. What "graphic realism" means here

Art director Joseph Cross defines it in two halves:

> "On one side it's about a simplified/deconstructed universal design language, strong graphic design and color statements, and limited materials. The other side is about realistic proportions & scale, implied functional & detail, and a generally grounded world."

Applied to DROP, that gives six rules:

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

| State | Line / glow | Fill | Meaning in DROP |
|---|---|---|---|
| CONTAINED | amber `#EDDD5C` → `#F2B33D` | `#120F0A` @ 85% | nominal, systems stable |
| UNLEASHED | red `#FF3B2F` → `#C8141E` | `#140A0B` @ 85% | danger, combat, low health |
| TRANCE | magenta `#F153F9` plus blue `#4C6BFF`, cyan glints | `#0E0A16` @ 85% | ability active, glitch/overdrive |

---

## 3. Lighting and fog

Marathon's lighting is real-world physically based. Bloom and fog are pushed further for cinematic effect, and saturated practical lights set against neutral architecture do the "graphic" work. The islands sit in marine haze: bright cyan-grey fog, umbrella-pine silhouettes, colour-blocked monoliths that fade with distance. Interiors are dark voids lit by neon strips and hard down-lights cutting through haze.

### 3.1 Project settings (`game/project.godot`)

| Setting | Value | Why |
|---|---|---|
| `rendering/renderer/rendering_method` | `forward_plus` | volumetric fog, SSAO/SSIL, decals |
| `anti_aliasing/quality/msaa_3d` | `2` (4×) | crisp hard edges; TAA smears graphic edges |
| `anti_aliasing/quality/use_debanding` | `true` | smooth fog gradients |
| `lights_and_shadows/directional_shadow/size` | `4096` (Forward+ default, made explicit) | crisp sun shadows on large planes |
| `.../soft_shadow_filter_quality` | `3` (high) | |
| `environment/volumetric_fog/volume_size` / `volume_depth` | `128` / `128` | stable shafts |
| `textures/default_filters/anisotropic_filtering_level` | `4` (16×) | decals and ground at glancing angles |
| `physics/3d/physics_engine` | Jolt | |
| `physics/common/physics_interpolation` | `true` | smooth third-person camera |

### 3.2 Presets

Every preset uses **AgX** tonemapping (`tonemap_mode = 4`) with `tonemap_agx_contrast = 1.35`. AgX keeps saturated signal colours from clipping to white; the extra contrast restores Marathon's punch. Glow uses **screen** blend, threshold `0.95`, levels 2–5 = `0.6 / 0.8 / 0.5 / 0.25`, bloom `0.02`, so only emissives and the sun bloom. SSAO: radius `1.4`, intensity `1.8`, power `1.6`.

| Preset (`environments/preset_*.tscn`) | Exposure | Background / ambient | Depth fog | Volumetric fog | Sun | Grade |
|---|---|---|---|---|---|---|
| **exterior_haze**: island by day | 0.92 | procedural sky: top `#4F7690`, horizon `#A9C4D3`, ground `#26343D`; ambient sky ×0.6 | exp `0.0035`, colour `#9FB9C9`, aerial 0.35, sky affect 0.55, height fog 1.5 m @ 0.06 | density `0.018`, albedo `#D3E0E8`, anisotropy 0.45, length 96 m, GI inject 0.6 | `#FFF0DC` ×2.8, pitch −34°, fog energy 1.6, 4 splits, 140 m | contrast 1.08, saturation 1.12 |
| **drop_storm**: airship drop, freefall | 1.15 | sky top `#142630`, horizon `#3E5C66`, ground `#0B1114`; ambient ×0.6 | exp `0.012`, `#4D6B74`, aerial 0.6, height fog 4 m @ 0.12 | density `0.045`, albedo `#9FB3BA`, anisotropy 0.3, length 80 m | cool rim `#B9D3DF` ×0.9, pitch −14° (low, from behind) | contrast 1.12, saturation 1.05, glow 0.8 |
| **interior_facility** | 1.2 | colour `#050607`; ambient colour `#3A4249` ×0.25 | off | density `0.035`, albedo `#E1E8EC`, anisotropy 0.6, length 48 m, no ambient inject | none: practical lights only; SSIL on (0.8, 4 m) for colour bleed | contrast 1.1, saturation 1.1, glow 0.8 |
| **menu**: character select stage | 1.0 | colour `#0A0B0D`; ambient `#20242A` ×0.6 | off | density `0.03`, length 24 m | key `#F2F4EF` ×1.6; acid rim omni ×3 | contrast 1.05 |

Lighting rules:
- **One hard key.** Exterior has a single sun with sharp shadows. Fill comes from sky ambient, never from extra directional lights.
- **Practicals carry the colour.** Interiors are lit by emissive strips (`emission_energy_multiplier` 3–5, so HDR > 1 blooms) and coloured omnis (energy 1–2, range 4–6 m). Keep it to one saturated hue per room plus white work lights.
- **Light shafts are a feature.** Put openings (roof slits, broken panels, doorways) where the sun or a spotlight can cut through volumetric fog. Set `light_volumetric_fog_energy` 2–4 on those lights.
- **Fog sells scale.** Landmarks 40–90 m away should drop to 30–60% contrast. Never let fog swallow the playable ground near the player (keep height fog under 2 m by day).
- **No SDFGI by default.** It stays off for M-series laptop performance. Use it per level only if a bake-free GI pass is clearly worth the cost.

---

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

| Role | Marathon uses | DROP uses (OFL, in `game/assets/ui/fonts/`) |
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

### 6.3 Motion
- **Glitch accents:** every 2.5–5 s, display type gets a 140 ms RGB split: magenta `#FF1E9E` and cyan `#18E6F0` ghosts, offset ±6–16 px. Use it on titles and state changes only, never on body text.
- **State panels** follow effects.gif. Glowing sine waves sit inside chamfered frames, and an icon box sits on top of the main frame. Waves animate continuously (period ≈ 1.2 s). On a state change the panel flickers through 2–3 frames of horizontal displacement plus scan bars, then settles in the new hue.
- **Transitions:** 120–200 ms cuts and slides, plus pixel dissolves (8–16 px blocks). No soft fades longer than 250 ms.

---

## 7. VFX look

Sources: references/effects.gif (HUD states), the gameplay reveal trailer (muzzle flashes, tracers, shield bubble, point-cloud deaths, pixel glitch transitions), and the launch trailer.

| Effect | Look | Godot recipe |
|---|---|---|
| Muzzle flash | 2–3 frames. White-hot core (`#FFFFFF` ×6) with a hard-edged star of 4–6 spikes in the weapon's signal colour (orange for QDC rifle, acid for pistol). No smoke puff. | `GPUParticles3D` one-shot, `amount 1–3`, lifetime 0.05 s, unshaded billboard quad, additive, emission colour > 1 for bloom; plus an `OmniLight3D` flash of 0.06 s, energy 4, range 4 m |
| Tracer | Thin straight line, long and fast: yellow `#FFD21F` (ballistic) or cyan (energy). Width 1–2 cm. | stretched `QuadMesh` or a `trail` particle, unshaded, additive, HDR ×3 |
| Impact | A burst of square sparks (not round) in the surface's paint colour plus white, 6–12 particles, plus a small decal | `GPUParticles3D`, box-shaped particles 2–4 cm, gravity on, lifetime 0.25–0.4 s; `Decal` 10 cm, fades over 8 s |
| Sword swing | One crisp arc ribbon, white core with an acid edge, 0.12 s. No sparkles. | `MeshInstance3D` arc with an unshaded scrolling-gradient shader, or `GPUParticles3D` trail |
| Death / takedown | The shell disintegrates into a point cloud: cubes or pixels in the runner's colour, drifting up, then cut by a horizontal glitch band | `GPUParticles3D` emitting from mesh surface points, cube particles 1.5 cm, 400–800 count, plus a screen-space glitch pass |
| Shields / scan | Cyan-to-blue faceted bubble, fresnel rim, slow hex shimmer | spatial shader: fresnel `pow(1-dot(N,V),3)`, additive, `#22E0D6` |
| Heal / medkit | Acid ring sweep up the body, small `+` glyph particles | `GPUParticles3D` with a `+` texture, acid HDR ×2 |
| Pickup glint | Rotating square outline plus `+`, acid; mono label on approach | `Sprite3D` billboard plus `Label3D` |
| Screen glitch (damage, state change) | RGB split, block displacement, scanlines, 2–6 frames | full-screen `canvas_item` shader on a `ColorRect` in a CanvasLayer |
| Freefall | Streaking fog wisps and cloud layers passing the camera, wind lines | large soft `GPUParticles3D` cards in storm teal plus `FogVolume`s |

Shared rules: particles are **geometric** (squares, lines, `+`, arcs), never organic smoke puffs. Shading is unshaded and additive with an HDR colour, so glow does the softening. Lifetimes are short. Colour comes from the signal palette.

---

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
