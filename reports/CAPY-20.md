# CAPY-20 — Structure kits: oil platform, derelict towers, facility towers, future structures

## Outcome

Four modular environment kits plus an electricity feature, each assembling into enterable interiors,
each with a playable showcase and a smoke suite that proves it.

| Kit | Grid | Pieces | Showcase scene | Route |
|---|---|---|---|---|
| Oil platform `oil` | 4.0 m deck, 3.6 m levels | 35 (30 static, 1 door leaf, 3 luminaires, 1 beacon) | `game/levels/structures/oil_platform.tscn` | 102 m: landing, gangway, deck, pump control room, crew quarters, stair to the topside mezzanine, catwalk drop |
| Abandoned tower `derelict` | 6.0 m bay, 3.6 m floors | 31 | `game/levels/structures/derelict_tower.tscn` | 112 m: entry, ground plate, stair core ×3, collapsed slab, balcony, roof plant |
| Facility tower `facility` | 6.0 m bay, 4.5 m floors | 34 | `game/levels/structures/facility_tower.tscn` | 106 m: antechamber, server hall, stair, control room, gantry, roof observation deck |
| Future structures `future` | 8.0 m span | 26 | `game/levels/structures/future_structures.tscn` | 101 m: plaza, uplink interior, stair, cantilever, two bridges, tower deck, lower catwalk back |
| Electric props `electric` | 2.0 m | 6 | `game/scenes/vfx/spark_*.tscn` (4 scenes) | placed by `SparkSpawner` |

Every kit has doors that open (leaf meshes hinged at their own origin, parented to a **`Door_Pivot`**
node, driven by `StructureDoor` until the animation thread's door logic replaces it), luminaires kept
out of the merged geometry as their own nodes with a real light each, mantle-height ledges, balconies,
catwalks and windows. The facility kit carries the Wardens' stencils (`WARDENS`, `SECURITY // SECTOR
04`, `WD-00 / CONTRACT 44`) and clearance markers (`C-2`, `ID REQUIRED`) drawn as decal art in
`art/scripts/environment/make_structure_decals.py`.

The electricity feature is four reusable scenes — junction box, torn cable run, broken transformer,
damaged ceiling panel — around one emitter (`SparkEmitter`): 2–4 jagged HDR arcs per burst, a spray of
square sparks, a hard light flash, and a stutter on the nearest `StructureLight` fixtures. Geometry is
drawn as additive crossed ribbons so it reads through volumetric fog at gameplay distance; bursts are
2.4–7 s apart per emitter, offset by `SparkSpawner` so a room never fires in unison.

## PR

No PR (crew rule: main only). Landed on main through Graft from the `structures`, `signage`,
`sheets`, `fixes` and `art-direction` grafts. main is at `589f970` plus the `deliverables` commit
that adds `renders/CAPY-20/` and this report.

Commits on main:
- `af678f6` Structures: four modular environment kits, electricity feature and showcases
  (landed as `11d1a05` chore: integrate graft structures)
- `352f0f6` Structures: signage reads from both faces of a wall module
  (landed as `f23bc93`; main after the merge with other threads: `6cd7723`)
- `3ca0786` Structures: capture rig applies the forced preset after entering the tree
- `9c589d9` Structures: independent-review fixes (door hinges, oil practicals, stair colliders,
  exposure, ground surfaces), merged to main as `0a9c3ac`
- `589f970` Structures: painted bands, 30 m stencils, lit windows, graded presets

## Needs

Nothing blocking. Two notes for whoever picks this up:

- Ladder climbing is not in the shared controller, so ladders are composition and the routes use
  stairs, ramps and mantles. If ladder traversal lands, the caged ladders are already modelled with
  rung spacing 0.3 m and cage hoops at 0.85 m.
- The showcase levels' fog tuning (`StructureShowcase.FOG_TUNING`) pulls the presets back away from
  the island's settings; if the style guide changes a preset, re-check these three tables.

## Cost

Machine time only, cloud Linux CPU: ~1 h 20 m of wall clock on one machine. Cycles board renders ran
at 16–24 samples on the CPU; the jar software Vulkan (lavapipe) for captures and benches.

## Lesson

Blender's +Y becomes Godot's −Z at the glTF boundary, and that one fact decides the whole kit: stair
flights rise along −Z, door leaves extend along +X from a hinge on the opening's negative-X jamb, and
every collider table entry has to be mirrored in Z or the level silently builds inside-out. Writing
the conventions into `kitlib.py` and `docs/structures.md` before the second kit saved the rest.

## Decisions made

- **Strict grids chosen per kit**: 4 m deck / 3.6 m level for the platform (a real platform deck is
  4–5 m of steel plate between stanchions), 6 m bay / 3.6 m floor for the derelict tower (real
  brutalist office plate), 6 m / 4.5 m for the Wardens' towers (taller industrial storey), 8 m span
  for the free-span pieces. All four respect the style guide's parkour metrics (0.25/0.40 stairs,
  2.6–3.6 m doorways, ≥3 m corridors) and the 1.7 m mantle ceiling.
- **Static geometry is merged per material** (`StructureBuilder.commit()`), dynamic pieces stay
  separate. A whole level is 84–315 draw calls including its shadow cascades; the facility hall, the
  cheapest, is 84.
- **Door leaf naming and pivot** follow the other thread's convention (`door_leaf_*`,
  `Door_Pivot`), so their clearance-gate logic can take over without a mesh change.
- **Luminaires keep their own nodes** and a `StructureLight` script with `set_power()` / `flicker()`;
  the electricity feature drives them, and the lighting thread can too.
- **Fog per showcase**: the island's presets white out a 60 m structure (±30 % contrast at 40 m), so
  each showcase tunes volumetric fog to the style guide's target and documents it in
  `FOG_TUNING`.
- **The facility showcase now opens on the daylight preset.** It shipped opening on the interior
  preset, which made the level's first frame a black box with two lit windows; the review called
  that out and the kit's own lighting is one keypress away on F2.
- **The future-structure pylon fin** uses a narrow cyan edge rather than a broad cool strip: at close
  range the wide strip bloomed to white in AgX.

## Independent review (claude-opus-5-5, high) and what came of it

Mandated by the crew rules: built on Opus, so reviewed by an `anthropic/claude-opus-5-5` subagent
against `docs/style-guide.md` and the Marathon stills in `docs/style-refs/`. It read main at
`3ca0786`, ran the smoke suite, shot 16 stills, printed every door and luminaire transform with a
headless probe, and rebuilt all five kits from their Blender sources and diffed them against the
shipped GLBs. Verdict: real modular architecture, the facility kit closest to the references, but
"doors that never respond where they stand" and inconsistent interior exposure. Every finding was
re-checked against the files before being fixed or dismissed:

| # | Severity | Finding | Disposition |
|---|---|---|---|
| 1 | high | `StructureDoor` nodes were created at the level origin, so the 3.2 m trigger measured from (0,0,0) — 13-24 m from the actual hinge, in every kit | **Fixed.** The node takes `hinge.origin`; the suite now asserts door-to-hinge < 1 cm per kit |
| 2 | high | Shipped oil GLB said to no longer match its build script (splayed gangway rails, sideways stair treads, stray tank rail) | **Disproved.** Rebuilt from source and diffed per-piece bounds: `gangway_6m` 6.07x1.53x1.78, `stairs_3m6` 1.36x4.63x5.67, `storage_tank` 6.64x8.14x8.16, `catwalk_4m` 4.07x1.27x1.34 — unchanged. The GLB matched its script |
| 3 | high | Oil stair colliders half a step above the visible treads, so the runner floated 0.25 m up the flight | **Fixed** through `builder.stairs(..., 14, 0.25, 0.40, 1.2)` |
| 4 | high | Future station interior clipped almost entirely to white | **Fixed** in three steps: practicals down (3.4 -> 0.8), kit emissives down (4.5/4.0 -> 2.6/2.3), and the 3.8 m ceiling disc moved off `StripCool` onto a new dimmer `LensCool` (emission 0.85). The dome now reads as a lit panel with joints visible |
| 5 | med-high | Oil luminaires sat on the deck (the tube mesh sits *above* its origin), 1.2 m outside the control room, two coplanar duplicates z-fighting | **Fixed**: ceiling-mounted inside the control room (x3) and the crew cabin |
| 6 | med-high | Two beacon masts and floods floated 3 m above the mezzanine | **Fixed**: they stand on it |
| 7 | med | `cabin_roof_4x4`'s drum punched through the ceiling (four 2.1 m discs on the room ceiling) | **Fixed** in the piece, oil GLB rebuilt |
| 8 | med | Facility showcase opened on the interior preset: a black box with two lit windows | **Fixed**: `start_preset = 0` |
| 9 | med | Capture rig's facility interior eye sat inside the ceiling slab | **Fixed**: eye moved to y 2.4 |
| 10 | med | One glyph at one height on every derelict column and crate: wallpaper | **Fixed**: the column wears a hazard band instead |
| 11 | med | The *open* skybridge carried the enclosed bridge's two side decal plates, mirrored from behind | **Fixed**: the plates are only built when the span is walled |
| 12 | med | Nothing under any showcase: structures hanging in flat grey soup | **Fixed**: `StructureShowcase.ground()` builds a sea plane under the platform and a slab under the other three |
| 13 | low-med | Dynamic pieces had their collider transform applied twice (20-30 m outside the level) | **Fixed**: `_attach_leaf_body(..., local=true)` |
| 14 | low | Derelict ground floor had unwalled bays on the west face | **Fixed**: the flank is closed |
| - | suspicion | Does the electricity read at gameplay distance in fog? No live-arc frame had landed | **Verified now.** A forced burst in the facility hall shows the arc fan and a localised flash at 6 m; the flash light was clipping the wall to white, so the prop energies came down (transformer 9.0 -> 4.6, junction 5.5 -> 4.2, ceiling 5.0 -> 4.0, conduit 4.0 -> 3.4) |
| - | suspicion | `decal_bay_07` rotated with `rot=(0, pi/2, 0)` may stand in the floor instead of lying on it | **Left as is**: it is a bay marker plate on the uplink floor's riser, which is what a standing bay sign looks like there; the recapture shows it reading correctly |
| - | nit | `StructureLight._process` never stops | **Accepted**: 9-14 fixtures per level, one sine and one RNG call each; cheaper than the callback bookkeeping to gate it |

One capture change worth knowing: under software Vulkan a frame takes ~0.5 s, and an arc decays on
frame delta, so a burst was gone before its own frame was drawn — every earlier attempt caught an
empty frame. The rig now fires the burst and freezes the emitters (`set_process(false)`) so the still
shows what a player sees at 60 Hz. The freezing is capture-only.

## Art direction pass (Captain, after the review)

The Captain's call after the island's first stills came back pastel: push the whole set toward
saturated, graphic, dense and dramatic. For these kits that became five changes, all landed in
`589f970`:

- **Painted bands, not small marks.** `kitlib.Piece.band()` paints a bold colour block across a wall
  module, standing proud of both faces so it reads from either side: hazard orange over a yellow kick
  line on the oil cabins (including below the sill and above the header of the window bays), a cobalt
  band across every Wardens wall, a chartreuse paint line on the derelict plates, cobalt blocks on
  the future uplink walls. A tower now reads as bands at 40 m instead of a pale box.
- **Stencils that survive 30 m.** Wardens stencils 3.2 x 1.6 -> 4.4 x 2.2 m, bay numbers 1.5 -> 2.6 m,
  derelict floor numbers 2.0 x 1.0 -> 3.0 x 1.5 m, and the oil pump label moved from inside its own
  doorway onto the door header where it can actually be read.
- **Lit windows.** A `window_wall_6x3_3_lit` variant with warm emissive panes, placed on two
  upper-floor cells of the derelict tower (both visible faces), so the tower has power in one wing and
  ruin in the rest. Its collider row matches the unlit piece, so the suite's GLB/table parity holds.
- **True blacks.** `StructureShowcase.GRADING` scales each preset's ambient (0.45-0.62) and adds a
  contrast (1.10-1.18) and saturation (1.16-1.22) grade, leaving the preset's sun, sky and fog colour
  untouched - the presets belong to another thread and stay unedited.
- **Composed low.** The hero capture cameras dropped from 7-15 m to 3.4-4.6 m and aim up past the
  structure so the silhouette sits against the horizon band. The banded planetary body itself is
  authored in the environment presets, which another thread owns: the kits are composed for it, but
  the body has to come from that thread's scenes.

**A defect the direction exposed:** every two-sided stencil read mirrored from one face - the `mark()`
helper's `-Y` quad carried a double mirror, so the derelict "L 07", the Wardens stencils and the bay
numbers all read correct from one approach and reversed from the other. Fixed in
`kitlib.Piece.mark()` and verified by cropping the derelict hero: both faces now read "L 07".

## Where the pictures are

`renders/CAPY-20/` in the repo holds the five comparison sheets (our render and in-engine captures
beside the Marathon still they answer), the four showcase heroes, the three interiors, the live
spark frame and the oil deck. The full set - every kit row, every detail still of every piece, both
post-review recapture rounds - stays in `~/.capy/artifacts/captain-andre/renders/CAPY-20/` (64 PNGs).

## Verification

- `game/tests/run_smoke_tests.sh` → `SMOKE TESTS PASSED` (311 checks), `HACKING SMOKE PASSED`
  (101), `LEVEL SMOKE PASSED` (70), `STRUCTURES SMOKE PASSED` (**127 checks**), `AUDIO TESTS
  PASSED` (853), all 0 failures / 0 warnings, after the review fixes. The structures
  suite loads each showcase, asserts it runs clean, checks every GLB piece against its collider table
  (both directions), counts merged surfaces and triangles, finds and swings every `Door_Pivot`,
  asserts every luminaire has a lit lamp, asserts every door node stands on its hinge to within
  1 cm (the review's highest-severity defect, now guarded), forces a spark burst and counts live
  arcs, and drops the real controller onto each level to prove the floor carries it.
- Kit/engine parity: `structure_kit.gd` tables vs the GLB node lists are checked every run, so a
  renamed Blender piece fails the suite instead of warning in game.
- Fixes from this thread after the first landing: the uplink door's `UPLINK // 44` mark was
  mirrored at the plaza approach because a one-sided decal reverses on a wall module placed with a
  half turn; `kitlib.Piece.mark()` now puts lettered decals on both faces with opposite U, and the
  oil pump label, derelict floor numbers and notices, and facility bay numbers, Wardens stencil and
  clearance plates use it (verified by recapture).
- Captures: 20 in-engine stills (four per showcase: hero, deck, interior, and a fourth kit-specific
  view) at 1600×900 on software Vulkan, plus Cycles CPU kit boards, plus the post-review
  recaptures used to verify each fix (oil deck and topside, derelict deck and interior, facility
  hero, interior, spark and wide spark, future interior and sky).
- Frame cost, software rendering (lavapipe, 1280×720, 60-frame sample), which is a *relative*
  measure only: `oil` 579 ms mean / 254 draw calls / 553 k primitives; `derelict` 468 ms / 100 /
  198 k; `facility` 413 ms / 84 / 42 k; `future` 490 ms / 315 / 167 k. **The real frame budget must
  be profiled on a GPU machine** — lavapipe has no chance of hitting 60 Hz and says nothing about
  fill rate on real hardware.

## Honest remaining gaps

- Ladder climbing does not exist in the shared controller; the caged ladders are modelled and
  collidable but the route is stairs and mantles.
- The derelict tower's stair core reads as a semi-open shaft: flights are visible from outside
  because two of its four sides are left open for light. It suits a ruin, but a fully enclosed
  stairwell would need a slab-with-hole piece per floor.
- The oil platform's substructure is a lattice of 9 columns under a 24 m deck rather than a braced
  jacket; from a low angle you see the deck's underside frame more than a sea-going jacket.
- Interior wiring is implied: conduit runs, junction boxes and cable trays are modelled where the
  electricity feature needs them, not continuously across every wall.
- Software-rendered captures are soft (no MSAA resolve on lavapipe worth having) and the stills show
  it; the geometry and lighting read, the anti-aliasing does not.
- The arcs are thin additive geometry: at 6 m they read as a spray with a light flash on the wall
  behind them, and the flash carries further than the arc lines do. Beyond ~12 m in the daylight
  preset what reads is the flicker on the neighbouring fixtures, not the arcs themselves. In the
  interior preset they read further because the room is darker.
- The oil platform's practicals are now all inside their rooms, but the two topside floods are still
  single non-shadowed omnis: they light the mezzanine without casting the mast's shadow.
- ~~The showcase terrains are missing~~: each level now builds a surface under itself (sea plane
  under the platform, wrecked slab under the derelict, apron under the facility, deck plate under the
  future span) through `StructureShowcase.ground()`. It is a flat plane, not terrain: no horizon
  silhouette, no shoreline, no debris.

## Graft feedback

Loved: `graft path` + `graft new` gave me a private checkout of the whole game without touching the
Root, and `graft radar` answered "am I about to collide with the level thread" in one line ("No
overlaps between live grafts."). `graft init` on a fresh cloud clone worked first time.

Pain points:

1. **No `graft` on PATH after the toolchain script in a fresh shell.** `scripts/setup-cloud-toolchain.sh`
   installs into `~/.local/bin`, which is not on the default PATH, so `graft: command not found`
   until I exported it every call. A line in the script's final echo, or a `~/.local/bin` entry in the
   root `AGENTS.md`, would save every thread from rediscovering it.
2. **`graft integrate` while another heavy job holds the CPU.** I had a Blender render running when I
   wanted to land; `graft integrate` gives no way to see what it will run (tests?) or how long it will
   hold the Root. `graft queue` shows the queue but not the work a landing will perform.
3. **Disk on ext4 cloud machines**: `graft new` warned
   `copied 696 files instead of reflinking them: ext4 does not support reflinks` and the graft used
   its full size on disk. With five kits of GLB + .blend in one graft that is 5 MB of assets ×每 copy.
   The warning is honest but there is no `graft gc`-style hint for "this Root is on a
   non-reflink filesystem; expect N× disk".
4. **`graft diff` shows the whole delta with no way to scope it to a directory** (I only wanted
   `game/levels/structures`). `graft diff -- game/levels/structures` would be enough.

What I'd like to see: `graft run -- <cmd>` honouring the graft as CWD *and* the project's own test
command (so a landing can be verified from inside the graft); `graft radar --json`; and a `graft
integrate --dry-run` that lists the files it will land.
