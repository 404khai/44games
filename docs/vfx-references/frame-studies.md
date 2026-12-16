# Frame studies

Every effect in the library is staged on a frame clock at **60 fps**, which is the reference rate in
`game/scripts/vfx/vfx_timing.gd`. This document is the table those constants came from: what the
reference shows, what we do, and how the result is checked. Sources are in
[SOURCES.md](SOURCES.md).

Measurements are made by `game/tools/vfx_timing_capture.gd`, which plays one effect in a controlled
room at a fixed 60 fps and reports the mean luminance of the frame and of a wall patch behind the
effect, frame by frame. The captured strips and their numbers are in `renders/CAPY-56/`.

## Muzzle flash — 2 frames of light, 3 of shape, smoke after

| Frame | Card | Light | Smoke |
|---|---|---|---|
| F0 | Saturated core at full, star at full, cone at full | peak (16 energy, 9 m) | — |
| F1 | Core collapsing (0.42 scale), star still full, cone shrinking | decaying, still lit | — |
| F2 | Core gone. Star holds. Cone almost gone | **off** | first wisp out |
| F3 | Star gone. Cone gone | off | drifting |
| F4–F45 | — | off | dissipating |

Why: high-speed studies put the visible flash at 1–2 ms, i.e. well under one frame at 60 fps; two
frames is the shortest duration that registers as an event, and every reference title stops there.
The light is deliberately the *same* two frames as the core: a flash that lights the wall for six
frames reads as a lamp bolted to the barrel. Verified: the wall patch behind the muzzle rises then
returns to its unlit value within 3 frames of the shot.

## Tracer — 3 frames of head, 5 frames of tail

| Element | Frames | Behaviour |
|---|---|---|
| Head | 3 | Clipped white cap, travelling at 460 m/s (rifle) / 300 m/s (pistol) |
| Tail | 2 frames of travel (0.033 s, ~15 m at 460 m/s) hanging behind the head |
| Fade | 2 | The whole streak dims over its last two frames so no bright stub is left at the impact |

Why: a real rifle round crosses 30 m in two frames, which the eye cannot follow, so the head runs at
a third of real speed for readability. The tail is a function of speed, not a fixed length: a longer
shot draws a longer trail. In fog the tail's halo widens (the fog response in the streak shader) and
the whole streak dims with distance, which is what makes a tracer bloom in a downpour.

## Impact — 1 frame of contact, 24 frames of sparks, 48 of dust

| Surface | Flash | Sparks / debris | Dust or mist | Special |
|---|---|---|---|---|
| Metal | 1 frame | 24 spark streaks + 28 square sparks, bouncing (restitution 0.42) | 30 frames, thin | molten rim glow, 12 frames |
| Concrete | 1 frame | 6 sparks + 40 frames of tumbling spall | 48 frames | grit falls with world gravity |
| Glass | 1 frame | 12 shards (spin ±1100°/s) + 18 frames of glitter | — | radial fracture decal, not a scorch |
| Flesh | 1 frame | 14 fluid droplets (34 frames, restitution 0.08) | 26 frames of red mist | no sparks at all |
| Armour | 1 frame | 24 signal-red streaks, 28 sparks, 40 frames of plate | — | red rim glow, 16 frames |
| Puddle | — | 13 droplets, 26 frames | 36 frames | — |
| Foliage | — | 14 shredded leaves, 44 frames | 22 frames | slow gravity, high drag |
| Dirt | — | 9 clods, 34 frames | 48 frames | — |

Why: contact is instantaneous, so the flash is one frame; everything after it is material. The
material table above is the "reads distinctly" requirement made concrete — you can tell what you hit
from the debris alone with the colour turned off.

## Sword clash — 2 frames of flash, 30 of sparks

| Frame | Event |
|---|---|
| F0–F1 | White star at 10 HDR, 9-energy light pulse |
| F0–F30 | 20 square sparks + 12 acid streaks, 70° cone, bouncing off blades and floor |
| F0–F16 | Sparks cooling white → acid → ember |

## Sword trail — 8 frames of history

| Swing speed | Trail length | Edge |
|---|---|---|
| Slow (walk-in swing) | 4 frames | dim acid wake, no white line |
| Full slash | 8 frames | clipped white cutting edge widening with speed |

Why: the style guide asks for "one crisp arc, no sparkles". Eight frames at 60 fps is 0.133 s, which
is the length of a real cut; longer history turns the arc into a fan and reads as a magic effect.

## Blast — 2 / 10 / 12 / 150

| Frames | Layer |
|---|---|
| F0–F1 | Flash card at full + 30-energy light over a 16 m range |
| F1–F9 | Light decays but stays up (a blast genuinely lights a room for ~1/6 s) |
| F0–F10 | Fireball core swells to 1.5x and cools white → orange → soot |
| F0–F12 | Two shockwave rings accelerate out (26 m and 15 m reach), thinning to nothing |
| F0–F6 | The first smoke comes out *lit* by the fireball, then goes cold |
| F0–F100 | 84 tumbling debris chunks, 40 hot shards, 26 embers (embers live 96 frames) |
| F0–F150 | 30-particle smoke column, rising and drifting; the last thing on screen |

Why: the proportions come straight from the reference breakdown (detonation F0–F3, expansion F3–F20,
dissipation F20+). The single most common failure in game blasts is a flash that ends the event; here
the flash is 1.3% of the effect's life and the smoke column is 90%.

## Weather response

| Weather | Density | Wetness | Effect |
|---|---|---|---|
| Facility interior | 0.14 | 0.00 | Slight scatter on hot cards, full spark lifetimes |
| Exterior haze | 0.28 | 0.00 | Distance haze on tracers |
| Drop storm | 1.00 | 1.00 | Tracer halos widen ~2.4x, distant streaks dim, spark lifetimes cut to 55% |

Why: "a tracer in heavy fog blooms, a spark in rain dies faster" is a rule about the level's own air,
so the numbers are read from the level's `Environment` (see `VFXAtmosphere`) rather than tuned per
effect. `game/tests/vfx_timing_test.gd` (the weather section) asserts the propagation and the lifetime cut.
