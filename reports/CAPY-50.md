# CAPY-50 — Landing readability: the touchdown is no longer a black frame

## Outcome

Khai's playtest note was *"when I come out of the plane and land, all of a sudden i'm in a pitch
black environment, don't even know what's happening."* It was not a matter of taste. Measured on
`main`, the touchdown frame of the storm drop averaged **0.0246 luminance with a peak of 0.0392** —
nothing in the frame above 4% brightness, no ground, no marker, no practical. The last hundred
metres of the fall fell off a ten-times cliff in brightness.

The insert now lands on the lit apron with a suit lamp, a lit route to the gate and an objective
indicator, and the handoff to the mission no longer changes the air the player is standing in:

| Point (storm preset, 960x540, Rec.709 luma) | Before mean / peak / darkest 2% | After mean / peak / darkest 2% |
|---|---|---|
| mid-dive | 0.2331 / 0.5725 / 0.0039 | 0.2302 / 0.5608 / 0.0039 |
| 2 m above the plate | 0.0250 / 0.0392 / 0.0140 | 0.1763 / 0.6392 / 0.0432 |
| touchdown | 0.0246 / 0.0392 / 0.0139 | 0.1656 / 0.6275 / 0.0448 |
| +0.5 s | 0.0241 / 0.0392 / 0.0136 | 0.1749 / 0.6157 / 0.0330 |
| first frame the mission controls | 0.1571 / 0.8902 / 0.0254 | 0.1843 / 0.8902 / 0.0356 |
| +6 s on the apron | 0.1608 / 0.8902 / 0.0192 | 0.2084 / 0.8902 / 0.0455 |

The dive is untouched (0.2331 → 0.2302 mean: the mood Khai approved), the touchdown is 6.7x brighter
with a peak that is now a practical's specular instead of a fog wall, and every frame of the first
minute on the ground stays above 0.08 (measured minimum 0.0816 at 13 s, settling at 0.116).

### What was actually wrong (diagnosis first)

Six causes, each verified in code and geometry, in the order they hurt:

1. **The fall landed *inside* the apron.** The dive measured the ground with `terrain.height_at()` —
   the island heightfield — for the touchdown point, the flare gate and the HUD altitude. The
   insertion apron is a poured plate **4.5 m above** that heightfield on its footings (terrain 13.52
   at world 126, 97; plate top 18.0), so the runner came down inside the platform and the camera
   followed them in. This is the literal black frame: foundation concrete with no light on it.
2. **The landing point had also been walked off the slab.** `_choose_landing_point()` pushed the
   marker 11 m "toward the facility", which with the apron outside the north fence carried it onto
   the fence footing.
3. **The apron had no lighting of its own.** The compound's five yard masts (5.6 energy, 36 m) and
   six north-wall lamps (1.4 energy, 9 m) all aim *into* the yard, behind a 4.3 m wall; none reaches
   the slab outside it. The only light on the plate was one 2.4-energy **acid** spot 4.4 m above it,
   which poured a green wash over a hazard slab and lit nothing else.
4. **The cinematic re-tuned the preset every frame.** `_update_fog()` ran depth fog 0.0016 /
   volumetric 0.008 with `fog_sky_affect` **0.55** at ground level while the mission it handed to ran
   the preset's 0.009 / 0.026 / 0.0: the fall was flown in air three times thinner than the mission,
   and the sky went from a fog-washed panel to a star field at the cut. §3.2 of the style guide calls
   the sky wash "the whole bug" of the old look.
5. **No fallback light on the runner.** Nothing lit the ground between the camera and the plate.
6. **Nothing indicated the objective.** The mission never fed its markers to the compass and there was
   no frame-edge indicator, so a player who could not see the waypoint could not be told where it was.

Answers to the brief's specific diagnostic questions: the area lights are **not** distance- or
visibility-culled (nothing sets `visibility_range`; positional lights have no distance cull here) —
they are **aimed elsewhere**, which is a level-design gap. Fog at ground level does not swallow the
practicals once they exist, because every one of them works inside 34 m and the in-scatter *adds* to
the read (the measure of that: shadows lift from 0.014 to 0.045). Exposure never moves — the grade's
exposure is a fixed preset value and there is no auto-exposure anywhere in the chain — so "exposure
dropping as the sky leaves the frame" is not the mechanism; the ground was simply unlit.

### What shipped

1. **`game/scripts/level/landing_lights.gd`** — the apron's own rig, installed by
   `CompoundLayout._insertion_apron()` so the cinematic, the mission and every capture share one
   source: three mast floods on the plate's own corners (two shadowed, 4.2 energy), four hooded
   perimeter lamps and four foot-washes along the **outside** of the north fence (a perimeter is lit
   outward), a lamp and a lit hazard bar on the service gate, four amber bollards on the route, and
   two wall-packs on the outside of the works' north face at 8.2 m so the compound glows over the
   wall. `install()` returns `apron`, `apron_gate` and `apron_lights` so the guard checks the rig
   rather than a radius.
2. **The acid wash is gone** and the plate is no longer a yellow field: one hazard lane and a marked
   strip (14 x 2.2 m decal) on poured concrete, so signal colour is back under the 5% rule and the
   floods' pools read as pools.
3. **`game/scripts/player/suit_lamp.gd`** — a shadowed 26 m chest cone at 2.6 energy and a 3.6 m
   visor fill, off by default (the character stage and the gyms build their own key), turned on by
   `CampaignLevel` and at the flare in `IntroCinematic`.
4. **`game/scripts/ui/objective_pointer.gd`** — the frame-edge objective chevron: 2 px acid on the
   40 px margin, caption and range in steel mono, shown when the active marker is behind the camera,
   out of frame **or occluded**, mounted by `MissionHud`. During the fall the visor's landing bracket
   and its `LZ 0000 M` readout are the indicator (`VisorHud.zone_indicated()`).
5. **The fall measures the surface.** `IntroCinematic._surface_height()` casts one ray down the drop
   column, so the touchdown, the flare gate and the altitude readout all see the plate. The landing
   point is the drop anchor, and the marker sheds its 19 m halo and 260 m light column at the moment
   of impact (they exist to be seen from 400 m; from two metres they were the whole frame).
6. **One air at the handoff.** `IntroCinematic.fog_profile()` derives every fog value from the
   preset's own, `cloud_band()` loads only the 30-168 m deck, and `fog_sky_affect` is never written.
   The dive looks the same and the handoff is continuous by construction.
7. **The impact puff stopped being a curtain** (64 half-metre quads at 55% alpha to 48 at 38 cm and
   34%), and the umbrella-pine clump that was planted *on* the plate — and which the landed camera
   orbited straight into — now stands off its north-west corner.
8. **Guards**, both live in the suite:
   - `game/tests/landing_light_test.tscn` — headless, 35 checks: the rig's own nine-plus lights, the
     6.0 cap, shadow casters bounded, practicals aimed at the plate, the gate lamp, four bollards, two
     practicals over the wall, the drop anchor on the plate, the plate standing clear of the
     heightfield, the fall's fog equal to the preset's at zero altitude with sky affect untouched, the
     suit lamp lit and shadowed, the chevron's edge maths, and **a straight dive from the bay landing
     on the plate** (the end-to-end check that would have caught cause 1).
   - `game/tests/landing_readability.tscn` — a real renderer, run by `game/tests/run_landing_smoke.sh`
     in two windows (the fall's touchdown, and the mission's first seconds) and reported by
     `run_smoke_tests.sh`: it lands the runner, measures **every rendered frame** with the interface
     hidden (the HUD's acid bars were otherwise supplying the peak of a black world), and fails when
     the mean drops under **0.08**, the peak under **0.45**, or the objective is neither on screen nor
     indicated. It reports SKIP (exit 2) rather than passing silently where there is no display.
9. **`game/tools/landing_probe.gd`** — the instrument: the four report points plus a frame every two
   seconds of the first minute, each still printed with its luminance and its objective state.
10. **`docs/style-guide.md` §3.7 "The landing: the frame that may not go black"** (the rules, the
    measured before/after table and the floors), and a §6.2 bullet for the chevron.

Suites: on the graft's own base (`110360a`) `game/tests/run_smoke_tests.sh` is **ALL GREEN** — ui 285,
smoke 2584, movement 114, hacking 140, levels 71, facility 62, structures 127, lighting 123, mission 80,
ammo 129, flow 104, shipping 104, audio 1117, vegetation 68, killshot 262, tendril 70, locomotion, and
the landing pair (rig 35 checks; frame gate 14 checks per window: dive mean 0.131-0.287 / peak
0.553-0.996, ground mean 0.160-0.178 / peak 0.824-0.843, 0 blank, 0 unmarked).

On the merged `main` the same suite runs with **two failures that are not from this change**: the
killshot clip names in `ui_smoke_test` (`KS_Pistol_Idle_Low`, `KS_Pistol_Idle_High`, `KS_Pistol_Aim`)
and `rounds damage the WARDEN (100.0 -> 100.0)` in `smoke_test`. Both were reproduced on `origin/main`
alone in a clean worktree before I merged, with the same numbers, so they arrived with the
ADS/weapon-animation branch. Everything else in the merged suite is green, including the landing rig
(35 checks), both readability windows (dive mean 0.161-0.291 / peak 0.596-0.996; ground mean
0.184-0.199 / peak 0.863-0.902) and the facility map.

The merge did surface one real interaction with this work: my apron gate board (`GATE // ENTRY`) is a
new label in the world, and the new `facility_map_test` requires every board to be a plan area, a room
number or a documented stencil. It is now in that test's `DECOR` table with a comment, and the map
suite is green.

### The independent review, and what it changed

Reviewed by an `anthropic/claude-opus-5-5` subagent against the style guide. Verdict came back
FIX-FIRST with 16 findings; two were stale (it read the tree while I was editing it) and every other
one was verified in the code and fixed, or answered:

- **Real, fixed:** the rig guard was passing on *borrowed light* (a 34 m XZ radius counted the
  compound's own yard masts and wall lamps — every check now reads `apron_lights`); the readability
  gate could never see the HUD chevron (`find_children` with a GDScript `class_name` returns 0) and was
  measuring a frame that included the HUD; the wall-packs were **inside** the building, aimed at the
  far hall; the mast floods floated 5 m over the marsh, off the slab; the suit lamp burned in every
  scene that instances the player; the plate was poured end to end in hazard yellow; a coroutine
  (`_settle_landing_point`) was left unawaited; the rig test ran twice in the suite and left Xvfb
  behind; the emissive audit could not see the rig's `_signal()` helper.
- **Found by chasing the reviewer's frame-level point:** the landed camera orbited into a pine planted
  on the plate, and the landing marker's ring/halo/column filled the lens at touchdown.
- **Answered, not changed:** the stated floor is 0.08, deliberately *below* the night band 0.10-0.22
  and documented as a failure line rather than a target; the landing's darkest 2% (0.033-0.045) sits
  above the night cap of 0.03 because the floods' in-scatter fills the shadows within 30 m, which is
  what makes the plate read as lit.

### Decisions I took (the brief left them open)

- **No adaptive exposure.** With the rig in place the landing sits inside the night band, so an
  exposure lift would only exist to hide a missing practical. The grade is untouched and §3.7 says so.
- **The rig belongs to the compound, not the campaign level**, because both the cinematic and the
  mission build the world through `LevelParts` — the dive's last frame and the mission's first frame
  are lit by the same lights.
- **Warm floods, cold gate, sodium perimeter.** One acid object stays (the LZ marker) per §8.3.
- **The chevron counts occlusion**: "on screen" but behind a 4.3 m wall is not readable.
- **The marker is the objective during the fall and comes down at impact**, with the visor carrying
  the indicator from there to the handoff.

### Honest remaining gaps

- **The cinematic's touchdown peak is 0.63**, under the guide's 0.80-0.99 look band: the shot is a few
  metres off the ground with no practical head and no sky in frame. The first frame the player controls
  has 0.89.
- **The rendered gate measured 12 frames per window on this machine** (software Vulkan renders about
  1 s per frame at 960x540). On Khai's M3 the same window is hundreds of frames; here it is the minimum
  the test demands, so the gate is honest but thin on a GPU-less box.
- **No frame-time measurement.** There is no GPU here, so the cost of the rig (nine shadowless lights,
  three shadowed, one shadowed suit lamp) is unmeasured; it is inside the light-energy caps and the
  shadow caster count was deliberately cut.
- **The corridor between the apron and the gate is 18 m of marsh**, marked by bollards and lit by their
  spill; it is not a paved lane and the ground between the bollards is dim by design.
- **The reel's darkest frame is 0.0816 at 13 s**, where the runner walks out of the plate's pool into
  the gap before the fence line lamps; the scene reads (median 0.051, peak 0.58) but it is the floor.

## PR

No pull request (crew rule: land on `main` through Graft). Graft `landing-light`, base `110360a`,
landed with `graft integrate landing-light --update-checkout` (commit `175b178`), merged with
`origin/main` twice as other threads landed (merge commits `a9b5728` and `9cf71c1`), plus one
follow-up commit `a317392` for the facility map's decor table. Pushed to `origin/main` as `9cf71c1`.

## Needs

Nothing. No credentials, no assets, no decisions outstanding.

## Cost

Cloud machine time only: roughly 3 h of a 2 vCPU / 8 GB machine, about half of it software-Vulkan
rendering (llvmpipe, about 1 s per 960x540 frame) for the proof set, the two readability windows and
the first-minute reel. No GPU, no paid renders, no external services.

## Lesson

- **A "too dark" note is a lighting inventory, not an exposure knob.** The measurement that settled it
  was the *peak*: a frame whose brightest pixel is 0.039 has no practical in it, and no exposure would
  produce one. But the actual root cause was geometry — the fall was landing inside the platform,
  because it asked the heightfield for the ground instead of the world. Measure first, then read the
  code that decides where the camera is.
- **A guard is only as good as its sample and its scene.** The first version of the readability gate
  ran the daylight preset and measured one frame; the old black touchdown scored 0.19 and passed. It
  now pins DROP STORM, measures twelve frames minimum in two windows, and hides the interface so the
  HUD cannot supply the light.
- **The handoff between scenes is where look bugs live.** Deriving the cinematic's fog from the preset
  turned a class of future drift into an invariant a headless test can check.

## Graft feedback

Loved: `graft new` gives a full isolated workspace in under a second, `graft path` makes scripting
against it trivial, `graft status`/`graft diff` are exactly the two questions I ask, and `graft radar`
caught my own second graft overlapping the first (the probe tooling and the before-renders) before I
landed anything — that is the "you are about to conflict with yourself" signal I want.

Pain points, with the commands:
- **A cloud machine is not a Root until you say so.** CREW.md assumes Khai's Mac
  (`/Users/admin/Developer/44games`); the repository here is `/workspace/sector44` and `graft status`
  answered *"graft: /workspace/sector44 is not registered as a Root; run `graft init` first"*. A safe
  failure, but every cloud thread will hit it; an auto-init on first `graft new` (or a line in the
  crew rules) would remove it.
- **No reflinks on ext4.** `graft new` warned: *"copied 2143 files instead of reflinking them: ext4
  does not support reflinks (Operation not supported (os error 95))"*, and `graft ls` shows about
  335 MiB per graft. Two grafts plus a playthrough of renders filled a third of the disk.
- **`graft radar` is unbounded.** With two grafts it printed about twenty lines, one file per row; a
  `--summary` (graft pair, count, and only conflicts/symbol overlaps) would be readable at the point
  where I have to decide something.
- **Measuring "before" needs a second graft and hand-copied tooling.** I needed the probe and the test
  in the base tree to prove the guard fails on the old build; that meant `graft new landing-before`,
  `cp` of three files and a second `--import`. A `graft run --at <ref> -- <cmd>` (or
  `graft materialize --at-base`) would make before/after proof one command.
- **Wanted:** `graft integrate --dry-run` is good, but it does not say which *test command* it will gate
  on. Printing the resolved `[integrate] test` (and where it came from) before merging would make the
  gate auditable.
