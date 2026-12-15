# Vision modes: thermal, night vision and the scan pulse

The runner's visor is one device with three settings, and all of it is suit technology, so every
runner carries it. Two are passive sensors (thermal, night vision) and one is an emission (the scan
pulse). They cost the visor's cell, they are visible on the HUD in the style guide's language, and
they are built so that using them changes how the room reads without changing what the room *is* —
with one deliberate exception (§5): a pulse is an emission and the WARDENs hear it.

| Mode | Key (pad) | Draw | What it does |
|---|---|---|---|
| Thermal | `4` (dpad left) | 6 cell/s | Renders the world as a heat picture: bodies, working barrels and machinery hot; masonry, deck and fog cold. |
| Night vision | `5` (dpad down) | 4 cell/s | Image intensifier: lifts what light there is, green phosphor, halo, grain, barrel, vignette. |
| Scan pulse | `6` (right shoulder) | 25 cell/pulse | A radar-class emission out of the chest, through walls: contacts inside the radius are caged and listed for 4 s. |

The modes are exclusive — a visor is one device — and anything that hurts the runner drops both, so a
hit is never a free look. Input is registered at runtime by `VisionInput.ensure()`
(`scripts/vision/vision_input.gd`) with the same "an existing binding wins" rule `HackInput` uses, so
nothing here touches `project.godot`.

**On the pad the visor is bonus, not promise.** Every face button and dpad direction is already
allocated by the controller (`jump`, `crouch`, `interact`, `reload`, `melee`, `weapon_swap`, `heal`,
`walk_toggle`, `drop_item`) or by the hacking layer (`cyber_sight`, `cyberdeck`, `tablet`, `hack_debug`,
`tendril_lash`), so the visor asks for what a pad has spare — the paddles and misc buttons of an
Elite/Steam-style pad — and takes the first that nothing else holds. On a stock pad nothing is free and
the three modes stay on `4` / `5` / `6`. Allocating pad buttons for the visor means re-cutting the
controller's map, which is that thread's call, not this one's.

Code: `game/scripts/vision/` · shaders: `game/resources/vision/` · HUD: `scripts/ui/hud_scan.gd` ·
proof: `game/tests/vision_test.tscn` (89 checks) · captures: `renders/CAPY-47/`.

---

## 1. Thermal: a real second camera

The brief's line is *"a real post-process or a second camera, not a colour filter: warm surfaces
should be warmer where they are warm, and a corpse should cool over time."* The implementation is the
second-camera half of that, and the split between "hot" and "cold" is structural, not stylistic.

**Two passes.** `ThermalView` (`scripts/vision/thermal_view.gd`) owns a `SubViewport` that shares the
level's `World3D` and holds its own `Camera3D` whose cull mask is **one dedicated visual layer**
(`ThermalView.HEAT_LAYER`, Godot's visual layer 20 = bit 19). Every thermal source puts that layer bit on its meshes and
carries a `material_overlay` — `vision_heat.gdshader`, unshaded, written to the red channel, so the
heat buffer holds a *number* per pixel: the surface temperature normalised to the imager's band, on
black. The eye camera renders the world exactly as before; the overlay is invisible to it unless the
thermal mode is on, and while it is on the composite covers the frame anyway.

**The composite** (`vision_thermal.gdshader`) reads both and never confuses them:

- **Cold body** — every surface the heat pass *sees* is a body at ambient or above, so the cold half
  is driven by the heat pass's own coverage, not by the room's lighting. `vision_heat.gdshader`
  writes its temperature in red and a flat 1.0 in green, which makes green an unambiguous coverage
  mask (the pass has a transparent background), and the composite floors any covered pixel at
  `ambient_floor` (0.44) of the ramp. The eye frame's luminance is then added *on top* of that floor
  through `cold_reach` (0.55) and `cold_curve` (0.55), so it supplies detail — the grain of a wall, a
  dark doorway — without deciding how bright the cold body is. An unlit corridor therefore reads as
  structure in cold violet rather than as a black void, which is the difference between a thermal
  imager and a photograph with the colour turned down. Surfaces the heat camera cannot see at all
  (sky, the far background, geometry with no thermal material) keep the eye-derived cold and fall to
  the floor of the ramp.
- **Hot body** — the heat buffer, thresholded (`hot_threshold`), then mapped over the top 70% of the
  ramp with an isotherm step in the middle.
- **Emissive cores** — a practical's core is hot in life as well as in fiction, so the eye frame's
  near-white pixels add up to `emissive_warmth` (0.18) of the band. It is a small, clamped addition
  that starts above white-hot paint (`emissive_from` 0.72), so a well-lit *surface* stays cold while
  a lamp's element reads warm.

Bodies always read at their own temperature, and a lit wall cannot pass for one, because the only
route into the top of the ramp is `max(heat buffer, 0.18 · step(0.72, eye luma))` — and the cold half
cannot go black, because its floor comes from coverage rather than from light. The ramp is ironbow (`ramp0..ramp4`, near-black
violet → blue → magenta-red → orange → pale yellow-white), which is what a thermal display actually
uses; the vignette and grain are the lens and the sensor, at the amplitude of `grade.gdshader`'s.

### The temperature model (`thermal_source.gd`, `vision_types.gd`)

| Surface | °C | Band |
|---|---|---|
| Any runner, any WARDEN (core) | 37.0 | HOT |
| A machine housing, a motor, a lit fixture's body (`thermal_machinery` group) | 46.0 | HOT |
| A barrel just after a burst | 120.0 → cooling (τ = 6 s) | HOT |
| Ambient masonry, deck, fog, most props | 20.0 | COLD |
| Band edges | 30.0 warm-enters, 34.0 hot-enters | WARM between |

The band is normalised against `AMBIENT_C = 20` and `HOT_C = 60`, so a body sits at 0.42 of the band
and a barrel at the top of it. Per-fragment warmth varies across a surface the way it really does:
`sky_bias` takes a little off upward faces (they radiate to the sky) and the shader adds `work_heat`
on machinery, so a body is not a flat silhouette.

**Corpses cool.** `ThermalSource.note_death()` stamps the time and the temperature; from then on
`temperature_at(now)` is `ambient + (T0 - ambient) * exp(-(now - t0) / τ)` with `τ = 55 s`. A WARDEN
who drops leaves the hot band (34 °C) about twenty seconds after he falls and is cold in five minutes,
which is what the suite asserts. A fired barrel uses the same curve with `τ = 6 s`. Weapons use the same exponential with `τ = 6 s`, so a burst is a flare and not a
permanent beacon.

### Occlusion, fog and smoke

The heat camera draws thermal sources only, so occlusion is enforced from the CPU: three probes up
each body — feet, chest, head — against `CombatTeam.SIGHT_MASK`, at `occlusion_hz` (12 Hz). Only when
all three are behind geometry is the body pulled off the heat layer, so a WARDEN half out of cover
is fully drawn if any probe reaches him. So a WARDEN whose head is over a crate is drawn whole: the
heat pass has no depth from the world to cut him with, which is the topic of §7. Probing the body's
*height* matters: a character's meshes all sit on the model root at his feet, so a ray to the node
origin runs into the deck and reads as covered — that mistake cost this thread an afternoon.

**Electric arcs.** An arc is the hottest thing on the field for about a second. `ThermalView.flash_arc()`
puts a small sphere of temperature on the heat layer alone and lets it cool with τ = 1.2 s;
`VisionRig` calls it from the tendril lash's own `latched`, `chained` and `grounded` signals, so the
Neuromancer's discharge flares in the picture where it lands. The eye camera does not render the heat
layer, so the player never sees the flare in normal view.

Fog bites the heat signal with distance through `air_density`, set from the active preset's own fog
density (`volumetric_fog_density` or `fog_density`, whichever is higher, × `fog_bite = 1.9`) and
applied in the heat shader as `exp(-air_density * distance)`. A contact down a fogged corridor fades
toward the cold floor exactly as it fades for the eye, which is the honest behaviour of an imager
working through water vapour. Volume smoke (`FogVolume`) is not modelled separately — see §7.

### Cost, and where the bodies come from

`ThermalView.refresh_sources()` discovers what is warm rather than being told: `player`, `enemies`,
anything a level tags into `thermal_machinery`, and every actor's held weapon (`holder.current_model`,
hooked to the gun's `fired` signal for barrel heat). A level-thread adds a group and nothing else;
`campaign_level.gd::_build_vision()` tags the lift, both sector doors and the charge.

The pass is half resolution (`resolution_scale = 0.5`) and runs only while the mode is on
(`UPDATE_DISABLED` otherwise, asserted in the suite): the mode costs 6 cell/s and a second scene
render, which is the point.

---

## 2. Night vision: an image intensifier, not a green filter

`NightView` (`scripts/vision/night_view.gd`) is one full-screen pass over the graded frame at the
same CanvasLayer depth as the thermal composite (`layer = 0`), so the world is filtered and the HUD is
not. `vision_night.gdshader` models the four things a tube actually does:

1. **Automatic brightness control.** Gain is picked from the frame's *own* average luminance, read
   from the screen texture's highest mip (a free downsample). `gain = clamp(0.34 / mean, 1, 9)`.
2. **A gain stage with a soft knee**, `out = x / (1 + x)`, which approaches 1 and never reaches it —
   so no surface clips, in either direction. The same curve is exported as `NightView.intensify()`
   for the suite.
3. **Phosphor, halo and shot noise.** P43 green (`phosphor`), 8% of the scene's own colour remembered
   in the highlights; eight taps of the same gain stage as a halo, thresholded at 0.34 so bright
   sources bleed and dark corridors become readable; grain scaled by `gain / max_gain`, so a dark room
   is grainy and a lit one is clean.
4. **The tube itself**: barrel distortion (fibre-optic faceplate), a faint raster, vignette.

The behaviour that falls out of that, and the reason it "makes the underground readable but washes a
bright room":

| Frame | Mean luma | Gain | A 0.035 surface | A 0.55 practical |
|---|---|---|---|---|
| Dark corridor | 0.035 | 9.0× | 0.035 → 0.24 (readable) | 0.55 → 0.83, with a halo |
| Lit room | 0.45 | 1.0× | — | 0.98 → 0.49 (washed, not clipped) |

Measured on the capture set (`renders/CAPY-47/`): the corridor frame goes 0.079 → 0.111 mean, the
lit room 0.363 → 0.177 — the gain floors at 1× and the knee flattens the frame, which is a lit room
being washed rather than a dark one being lifted.

Point the tube at a lit room and the control pulls the gain to its floor: the picture flattens toward
mid green and the halos dominate, which is exactly what an intensifier does when you do it.

---

## 3. The scan pulse

`ScanPulse` (`scripts/vision/scan_pulse.gd`) is one tap. The wave is real geometry, not a HUD ring: a
rim-only shell (`vision_pulse_shell.gdshader`) and a deck ring (`vision_pulse_ring.gdshader`) expand
from the runner's chest to the stated radius over `travel_seconds = 0.7`, drawn additive with the
depth test **off**, so the wave visibly passes through walls — it is an emission, not light.

Contacts resolve at emission:

```
confidence = (1 - 0.30 · distance/radius)        distance falls off gently
           × (1 - concealment · 0.55)            vegetation, from the same coverage map the AI uses
           × 0.78 if the WARDEN is at cover
           × 0.94 if a wall is between            a wall costs almost nothing: the pulse is for this
```

| Band | Confidence | Cage | Panel |
|---|---|---|---|
| FIRM | ≥ 0.66 | cyan `#22e0d6`, energy 2.4 | cyan row with a long confidence bar |
| PARTIAL | 0.34–0.66 | amber `#eddd5c`, energy 1.5 | amber row |
| FAINT | < 0.34 | steel `#8e9499` | steel row, low bar |

Every contact gets a `ScanOutline` — the geometry-derived cage the cyber sight uses
(`GeometryOutline.build_mesh()`), re-materialised with the depth test off so it reads through the
wall it is standing behind — plus a row on the HUD's scan panel with callsign, archetype, range,
confidence and any of `WALL` / `COVER` / `FOLIAGE`. The picture decays over `hold_seconds = 4`, and
the panel empties itself as it goes.

Concealment is read from what the game already models: a body that publishes `stealth_concealment()`
(the runner does) is asked directly; a WARDEN is not modelled for it, so the scan reads
`Vegetation.concealment_at()` — the same 0.60 / 0.42 / 0.32 / 0.30 cover table
(`docs/vegetation-interaction.md` §4) that `EnemyPerception._visibility()` uses. Cover is `has_cover()`
from the AI's own cover finder. Nothing here invents a second stealth model.

| | Standard (Killshot, Sentinel) | Neuromancer (deck-boosted) |
|---|---|---|
| Radius | 18 m | 26 m |
| Cooldown | 10 s | 6 s |
| Cost | 25 cell | 15 cell |
| Concealment penalty | −55% | −28% |
| Emission radius (× radius) | 1.45 | 1.6 |

The pulse is suit technology, so all three runners have it; the Neuromancer's deck drives the same
hardware harder — wider, cheaper, faster, half the concealment penalty and a wider emission, so his
pulse both finds more and gives more away. That keeps his identity additive rather than exclusive.

---

## 4. The cell

`VisionPower` (`scripts/vision/vision_power.gd`): capacity 100, thermal −6/s, night −4/s, pulse −25,
recovery +7/s after a 1.1 s pause. Consequences worth stating, because they are the design:

- A pulse is a quarter of a cell. Three pulses and the visor is a paperweight for eleven seconds.
- Thermal runs 16.6 s from full; night vision 25 s. Neither is a way to play the level; both are a way
  to look at a room.
- Scanning and then looking thermally is not possible — the cell is shared, and the modes are
  exclusive.
- An empty cell shuts the mode off (`VisionRig._process`), so the cost cannot be ignored.

The Neuromancer's hacking layer has its own bandwidth pool (`CyberSight`, 12/s) and the visor does
**not** draw on it. That is deliberate: his bandwidth is a hacking resource with a trace attached, and
folding the visor into it would have made the visor free for him and pricey for the others.

---

## 5. Fairness: what the AI notices, and why

The rule from the brief: *"the AI should notice a runner using a bright thermal or an active pulse only
if the fiction supports it (a pulse is an emission and can be detected by the officer's sensors, which
is a nice trade)."*

| Action | What the world does | Why |
|---|---|---|
| Thermal on | Nothing. | A microbolometer is a passive sensor: it receives, it does not emit. There is nothing to detect. The cost is the cell and a second render. |
| Night vision on | Nothing. | An intensifier amplifies existing photons; its own tube glow is inside the helmet. Again the cost is the cell. |
| Scan pulse | Every WARDEN within `radius × 1.45` gets `receive_sound(origin)` — the AI's own hearing path, which raises suspicion through `EnemyPerception.hear()` and sets his threat point. | A radar-class emission is a loud, locatable event. This is the trade: the pulse tells you where the room is and the room where you are. |

The pulse's own emission radius is wider than its detection radius on purpose — you cannot pulse
safely from inside your own scan. A WARDEN who is far enough out gets neither.

Nothing else changes: the visor does not touch suspicion, does not change `visibility_for()`, and
does not alter the cloak. A runner who pulses and then cloaks is still working the same stealth model
he was before, one noisy action poorer.

---

## 6. HUD

`scenes/ui/hud.tscn` gains one drawn control, `ScanOverlay` (`scripts/ui/hud_scan.gd`), which is two
pieces in the style guide's language (§6):

- **The visor block**, bottom-left above the belt: two rows — `THERMAL 4` and `NIGHT 5` — each with a
  keycap, the sensor's own descriptor (`IR BAND 20-60 C`, `GAIN 1-9x PHOSPHOR P43`), an `ON`/`OFF`
  state that is a filled acid chip when on and an outline when off, and its draw (`-6/s`). Below them
  the cell as a segmented acid bar with `100/100`, and the pulse's state: `PULSE READY 25 CELL`,
  `PULSE COOLING 25 CELL` with a progress track, and `6 // R 18 M`.
- **The scan panel**, right column, only while a pulse has something to say: `SCAN // 02 CONTACTS`, the radius
  and coherence, a sweep ring, then one row per contact — callsign in the band colour, archetype in
  bone, range in Saira SemiBold at 17 px (the one number that must read at a glance), the band label,
  a confidence bar, and the `WALL`/`COVER`/`FOLIAGE` tags.

Both pieces are placed by `HudLayout`, the same table the HUD's own clusters come from: `visor` is
reserved directly above the belt on the left and `scan` hangs in the right column between the
objective log's *tallest* state and the ammo block, so opening the log cannot cover the panel and the
panel never grows down onto the weapon. At 1280×720 the panel gives up rows to fit. Both rects are in
`HudLayout.rects()`, so `hud_layout_test` proves them disjoint from every other cluster at both
canvases and all three UI scales.

While the Neuromancer's cyberdeck overlay is up the two plates are not drawn and the layout table
drops them: the overlay's own scan list owns the right column and its quick band owns the left. A
runner with the deck in his face is not reading his visor, and the overlay was going to cover them
anyway.

Signals (added to `game/ui/README.md`'s contract):

```gdscript
signal vision_changed(mode: StringName, active: bool, charge: float, capacity: float)
signal scan_changed(contacts: Array, radius: float, coherence: float)
signal scan_state_changed(ready: bool, cooldown_left: float, cooldown_max: float, cost: float)
```

`VisionRig` publishes at `hud_hz` (10 Hz) while it is up, so the cell and the cooldown are live, and a
refusal is stated in words (`CELL FLAT // SCAN REFUSED`, `PULSE COOLING // 4.2 S`) rather than doing
nothing.

---

## 7. Contracts, and what is honestly not done

**For a level thread:** drop `VisionRig` under the player (or set `player_path`). Add a node to the
`thermal_machinery` group to make it warm. Nothing else — the rig finds the camera through
`camera_rig.camera`, finds the HUD by capability (`set_vision` + `set_scan`), and registers its own
input.

**What the layer requires from an enemy** is only the documented duck-typed contract
(`docs/hacking-contracts.md` §3.1): `dead` or `is_alive()`, `has_cover()`, `receive_sound()`,
`stealth_concealment()` where it exists, and `archetype.display_name` / `.callsign` for the panel.
`tests/vision_test.gd` drives stub WARDENs that implement exactly that list.

**Not done, deliberately:**

- **`FogVolume` smoke does not dim the heat pass.** Depth fog does, and volumetric fog does through
  `air_density`, but a placed `FogVolume` is a scene-local volume in the eye camera's environment and
  the heat camera runs its own. Threading it through means re-authoring the presets so the heat pass
  can share their volumetric settings, which belongs to the lighting thread. The hook is there:
  `air_density` is a uniform.
- **Thermal does not resolve a *partial* body.** Occlusion is three probes per body, not per fragment,
  and the heat pass draws no world geometry to depth-cut a body with, so a WARDEN behind a low crate
  or half around a corner is drawn whole as soon as one probe reaches him. The alternative — the world
  in the heat pass — costs the clean value separation §1 depends on; the honest note is that thermal
  flatters a target in partial cover.
- **Cloak and thermal share the `material_overlay` slot** on the runner's meshes. The heat pass saves
  whatever overlay a mesh already carried and hands it back on disable, and only hands it back if the
  slot is still its own, so a cloak that was up survives a thermal toggle. What does *not* work is a
  cloak raised **while** thermal is on: it takes the slot, and the runner stops reading hot until the
  cloak drops. That is documented rather than fixed, because one device doing both is the fiction.
- **The plates follow `HudLayout`, not the aspect presets.** They are reserved rects in the same table
  the rest of the HUD uses, so they are proven disjoint at 1920×1080 and 1280×720 across all three UI
  scales; the ultra-wide and 4:3 presets have not been opened with the visor up.

---

## 8. Verification

`godot --headless --path game res://tests/vision_test.tscn` — 89 checks, step `vision` in
`tests/run_smoke_tests.sh`. It proves the band model (a body HOT, a wall COLD, a corpse cooling
through WARM to COLD), the heat pass (one dedicated cull layer, the overlay carrying the body's own
temperature, a WARDEN behind a wall pulled off the layer, the pass stopped and the scene restored on
disable), the intensifier (a dark frame lifted ×6.9, a lit frame not clipped), the pulse (two contacts
through a wall inside the radius and none outside it, concealment and cover dimming, cooldown and cell
gating, the Neuromancer's stronger profile, and the WARDENs hearing the emission), and the HUD
receiving all three signals.

`godot --path game --resolution 1280x720 res://tools/vision_capture.tscn -- out=<dir>` writes the
capture set in `renders/CAPY-47/`: a dark corridor and a lit room in each mode, the pulse leaving the
runner, the pulse through a partition, and a corpse four minutes cold. `renders/CAPY-47/README.md`
carries the measured luminance of each frame.
