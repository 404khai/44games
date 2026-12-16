# VFX reference pass: sources and what was taken from each

This folder is the research behind `docs/style-guide.md` §7 and `game/scripts/vfx/vfx_timing.gd`.
Every effect class in the library was rebuilt against the references below in the CAPY-56 pass; the
frame counts in [frame-studies.md](frame-studies.md) are the numbers those references produced, and
`game/tools/vfx_timing_capture.gd` measures them back out of our own renders.

Nothing here replaces `references/effects.gif`. That is the *interface* reference (HUD states, the
waveform panels, the acid/red/violet signal language) and it is where the geometric glyph vocabulary
comes from, not the world effects. Frames extracted from it are in [frames/](frames/) so the palette
and line weight can be compared against what the cards in `assets/vfx/shaders/` actually produce.

## Effect classes and their sources

### Muzzle flash and its light

- **C. R. Burke and B. Bratlie, "Temporal characterization of small arms muzzle flash in the
  broadband visible"**, *IEEE Aerospace and Electronic Systems Magazine*, June 2011,
  <https://doi.org/10.1109/maes.2011.5936183>. Measured flash durations of 1–2 ms for most
  cartridges, up to 7 ms for 30-06. **Taken:** the flash is 1–2 frames at 60 fps, so the card cannot
  be a 12-frame glow; anything longer than two frames is the *lingering* stage, not the flash.
- **M. Courtney and E. Courtney, "Muzzle flash and propellant"**, arXiv:1410.6025,
  <https://arxiv.org/pdf/1410.6025>. Visible light from escaping propellant is far shorter than the
  infrared component and the whole event is under 30 ms. **Taken:** the light pulse is shorter than
  the visible card, not longer — 2 reference frames at peak, then out.
- **Frame & Focal, "What a handgun shot really looks like at 73,000 fps"** (Phantom v2512 study),
  <https://frameandfocal.com/shooting-techniques/this-is-what-a-handgun-shot-looks-like-at-73000fps>.
  Flash begins 898 µs after bullet exit and peaks at 1,102 µs: a ~200 µs rise. **Taken:** the card
  reaches full brightness on its first frame rather than fading up, and the collapse is what the eye
  actually sees.
- **"Firearms" chapter, compositing reference** (flylib, *The VES Handbook* derived text),
  <https://flylib.com/books/en/2.104.1/firearms.html>. Game and film practice: "everything happens
  over the course of a frame or two, three at most", muzzle flash "typically lasts only one frame
  per shot". **Taken:** the 2-frame core and the 3-frame spike card; the deliberate decision to hold
  the spike one frame past the core so the shape registers.
- **Bungie, *Marathon* gameplay reveal and "Vision of Marathon" ViDoc**,
  <https://www.youtube.com/watch?v=fjzmhROTv28>. The reference title's own read: a hard white core
  with signal-coloured spikes, and the whole world around the shooter briefly lit by it.
  **Taken:** the core is clipped white (values well past 1.0, so tone mapping blooms it) while the
  spikes carry the weapon's colour, and the light pulse is what sells the shot in a dark room.

### Tracers and bullet trails

- **Unity "Pro Tracer" technical description** (AAA tracer technique set),
  <https://marketplace.unity.com/packages/tools/particles-effects/pro-tracer-187384>. Volumetric
  tracers that stay visible from any angle, automatic GPU distance resizing, and volumetric smoke
  trails behind the round. **Taken:** three crossed quads rather than one billboard (so a tracer
  never disappears edge-on), and the tail is a real length that scales with speed rather than a
  fixed sprite.
- **Unreal Engine forum, "Bloom and light shafts at a distance"**,
  <https://forums.unrealengine.com/t/bloom-and-light-shafts-at-a-distance/2664557>. Emissive bloom
  and volumetric scattering fall off with distance, which is why distant tracers read as glow
  rather than lines. **Taken:** the fog response in `vfx_atmosphere.gdshaderinc` attenuates the
  direct streak with distance *and* adds a scattered halo, so heavy fog blooms a tracer instead of
  dimming it.
- **Own measurements from this project's presets** (`game/environments/*.tres`): interior
  volumetric fog 0.0065 + fog off, exterior haze 0.0055 + fog 0.0028, drop storm 0.026 + fog 0.009.
  **Taken:** the 0–1 density normalisation in `VFXAtmosphere` (0.14 / 0.28 / 1.00) and the capture
  set in `renders/CAPY-56/` that shows the same shot in all three.

### Impacts, debris and material distinction

- **Pavel Zosim, "Houdini procedural explosion VFX"**,
  <https://www.pavelzosim.com/post/houdini-procedural-explosion-vfx/>. Phase table extracted from
  122 mm HE footage: impact F0, detonation F0–F3, expansion F3–F20, dissipation F20+, with the
  layers named as flame / smoke / debris / shockwave / displaced ground / crater. **Taken:** our
  blast clock (`VFXTiming.BLAST_*`) uses the same proportions: 2-frame flash, 10-frame fireball,
  12-frame shockwave, then column.
- **SlotVFX, "2D explosion effects, layer by layer"**, <https://slotvfx.com/blog/explosions-in-layers/>.
  An 18-layer blast in 2.6 s where the *start times* carry the read: flash at 0.12 s for 0.09 s life,
  a second ring 40 ms later, smoke starting 120 ms after the flash. **Taken:** the ring lags the
  flash, smoke lags the ring, and the smoke is what extends the effect past a second (our column is
  150 frames = 2.5 s).
- **Remedy, "Destructible environments in Control: lessons in procedural destruction"** (GDC Summer
  2020), <https://www.youtube.com/watch?v=kODJsQGXanU>. Destruction reads by material: concrete
  breaks into lumps and dust, metal deforms and sparks, glass throws shards. **Taken:** per-surface
  emitter sets with different bodies — `debris_body` lumps for concrete and dirt, flat plates for
  metal, tall spinning shards for glass, droplets with almost no restitution for flesh and water.
- **Black-body incandescence** (Draper point ≈ 798 K as the visible-glow onset; steel runs white →
  yellow → orange → red as it cools), <https://en.wikipedia.org/wiki/Black-body_radiation>.
  **Taken:** the spark cooling ramp is white → signal colour → ember → out over 24 frames, and it is
  driven by age in a particle shader rather than by a colour ramp over a lifetime, so a spark that
  bounces off a wall is already cooling when it leaves the surface.

### Sword clash, trails and fluid hits

- **Bungie *Marathon* swordplay and the style guide's own §7 recipe**: "one crisp arc ribbon, white
  core with an acid edge, 0.12 s. No sparkles." **Taken:** the trail is 8 frames of blade history
  (0.133 s), the edge is a clipped white line that widens with swing speed, and there are no
  sparkles on the arc itself.
- **Blade-on-blade**: the only very-hot, very-short spark event in the library — 30 frames, 70°
  cone, restitution 0.4 so sparks bounce off both blades and the floor, cooling in 16 frames.
- **High-speed fluid impact reference** (droplet spray behaviour at 5–8 m/s), taken from the
  projectile-fluid studies summarised in the frame studies document: fluid leaves as a cone of
  droplets with almost no bounce (restitution 0.08–0.12) and a hanging mist that outlives them.
  **Taken:** the flesh and water impacts are the only ones in the library with no sparks at all.

## How this was used

- `frame-studies.md` turns each of these into a per-effect frame table at 60 fps.
- `vfx_timing.gd` is the single place those tables live in code.
- `game/tools/vfx_timing_capture.gd` renders a scene at a fixed 60 fps and reports, per frame, the
  measured brightness of the frame so the tables can be checked against pixels.

## Sources deliberately not used

- Stock "smoke puff" particle libraries: the style guide rules them out (§7, "geometric, never
  organic smoke puffs").
- Any effect built on a 10–20 frame flash: contradicted by both the high-speed studies and the
  reference title.
