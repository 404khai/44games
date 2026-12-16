# CAPY-63 — Final cleanup and the clean gate

## Outcome

Every known-open defect on the Captain's list is closed, red-first, and the gate is green on the
merged tree. The two capture items that were "staged rather than played" are played: thermal, night
vision, the scan pulse and the facility sheet are now stills of the real campaign level driven by a
real key press, and the reason they could not be before was a harness bug with a one-line shape —
`Input.action_press` sets a held state and raises no event, and every one of those systems reads a
press edge.

| Defect | Where | Fix | Proof |
|---|---|---|---|
| Tendril ground contact called the thermal layer on a node outside the tree | `vision_rig.gd` → `thermal_view.gd` | callee declines off-tree and adds the flare **before** writing its world position; caller routes every arc through one guarded `_arc()` and cannot double-connect the lash | new section in `tendril_smoke`: **5 × `Condition "!is_inside_tree()" is true` on `1094f7c` → 0 errors, 0 warnings**; 70 → 79 checks |
| The vision capture harness could not drive thermal / night / scan / the facility map | `tools/release_footage.gd` | press path moved behind one shared `ScriptedInput.tap` (real `InputEventAction`); `press=` for edge reads, `pose=` for held postures, `save=` writes the game's own viewport; the posed runner is re-placed after the level's spawn wins the first frames | `tests/input_reach_test.tscn` (new, 50 checks) drives all four by press in the campaign level; the four stills below are the same path with the camera left on |
| Player could not rebind the charge drop or any of the three visor keys | `drop_settings.gd` `BIND_GROUPS`, `docs/godot-project.md` | `DROP CHARGE` on the SYSTEM tab, a new VISOR tab, docs input table caught up | red on `1094f7c`: 4 checks fail |
| A rebound visor key gained the default back | `vision_input.gd` `ensure()` | skips a device slot that already carries a binding instead of adding 4/5/6 alongside it | red on `1094f7c`: `2: [75, 52]`; green now: `1: [75]` |

Nothing in this pass needed a model redesign, and nothing here needed a GPU except the stills and the
one step that was already GPU-flagged (`vfx frame`, which brings up its own Xvfb).

## PR

No pull request: the crew lands on `main` through Graft. Graft `final-sweep` (base `1094f7c`) →
`graft integrate final-sweep --update-checkout` → `git push origin main`.

Landed and pushed as `037e8df` on `main` (three commits: `70b2762` the three fixes with the new suite
and the arc section, `6e58081` the demo-flag coverage, `037e8df` this report). Re-verified on the
landed Root checkout after the integration, not only in the graft: `input_reach` **50 checks, 0
failures** and `tendril_smoke` **79 checks, 0 failures**.

## The stills, re-captured

All four are 1280×720 frames of the campaign level, from the player's own shoulder camera, on the
shipped preset, with the mode turned on by the key a player presses. Copied to
`~/.capy/artifacts/captain-andre/renders/CAPY-63/stills/`.

| File | What it shows | The system's own state in frame |
|---|---|---|
| `05-thermal-service-deck.png` | the service deck: two WARDENs hot at range, deck and skids cold | visor panel `THERMAL`, cell 082/100 draining |
| `06-night-service-deck.png` | the same corridor through the intensifier | visor panel `NIGHT`, cell 088/100 |
| `07-scan-pulse-service-deck.png` | the pulse mid-flight: the spherical front crossing the deck, two through-wall cages | `SCAN // 02 CONTACTS`, `WN-02 SCOUT 05.9 M`, `WN-06 GUNNER 17.2 M`, `PULSE COOLING`, cell 075/100 |
| `11-facility-sheet.png` | the facility sheet over the live yard | `SUIT PLAN // VISION 64`, sectors GROUND→SECURE, the player marker, the objective marker, `MAPPED 10%` |

The command that produces any of them (`press=` is the harness fix):

```sh
godot --path game res://tools/release_footage.tscn -- runner=killshot segments=level \
  at=132,-13.9,152 yaw=-66 pitch=-3 press=vision_thermal settle=90 frames=20 \
  save=/abs/05-thermal.png
```

Scan needs its clock deterministic, so it takes `--fixed-fps 20` and `frames=10`: without it one
rendered frame at 1280×720 on the software rasteriser is about a second and the 0.7 s wave is gone
before the shutter.

## The suite

Full `game/tests/run_smoke_tests.sh`, headless, on this cloud box (2 vCPU, no GPU, software Vulkan),
with a local Xvfb started first and probed before the run — see *What went wrong on the way* for why
that is now a stated precondition.

### Clean main, `1094f7c`, untouched apart from nothing at all

`FAILED (exit 1)` — **one step red, and it is not this pass's**:

| Step | Result | Note |
|---|---|---|
| `weapon` | **1 failed / 137** | `pistol at +30 deg: the sights converge in 25 frames (limit 24)` |
| every other step | green | ui 293, smoke 2635, movement 114, hacking 140, levels 71, facility 62, structures 127, lighting 123, shadow 36, mission 80, ammo 33, damage, vision 89, flow 129, shipping 109, audio 1117, vegetation 68, killshot 307, transitions 58 seams, clip_resolution all resolve, vfx 243, vfx_timing 22, landing_pose 149, hud_layout 9767, facility_map 47, locomotion all within standard, tendril 70 — 0 failures, 0 errors, 0 warnings |

**The `weapon` red is a one-frame flake, not a regression.** The same untouched tree, run standalone
twice in a row: `SMOKE weapon presentation: 137 checks green`, `137 checks green` — and the same step
passed inside the merged full-suite run below. Only one run in four on this box measured the pistol's
+30° convergence at 25 frames against a 24-frame contract, and the aim servo's solution is identical
in all four (the difference is frame count, i.e. when the solver's step lands relative to the
convergence read under load). **Introduced by:** nothing in this pass. The pistol's aim pose is
CAPY-61's `b2841e0`/`1094f7c`, which measured 21 frames worst-case on a 4-vCPU host; on a 2-vCPU host
that headroom is three frames, and a busy frame spends it. Recorded rather than papered over: the
honest statement is that this contract is tight on the smallest cloud box the crew runs, not that
main is red.

### The merged tree, `final-sweep` on `1094f7c`

`ALL GREEN`, `exit 0`, 25 steps + 2 rendered extras, 0 failures, 0 errors, 0 warnings:

| # | Step | Checks | Result |
|---|---|---|---|
| 1 | import | — | ok (ungated by design) |
| 2 | editor | — | opens and quits clean |
| 3 | ui | 293 | green |
| 4 | weapon | 137 | **green here** (red inside the busy baseline run; see below) |
| 5 | settings_write / settings_read | 1 / 29 | green — the profile survives a real process restart |
| 6 | smoke | 2635 | green |
| 7 | movement | 114 | green |
| 8 | hacking | 140 | green |
| 9 | levels | 71 | green |
| 10 | facility | 62 | green |
| 11 | structures | 127 | green |
| 12 | lighting | 123 | green (0 emissives over cap) |
| 13 | shadow | 36 | green |
| 14 | mission | 80 | green |
| 15 | ammo | 33 | green |
| 16 | damage | 83 | green |
| 17 | vision | 89 | green |
| 18 | **input_reach** | **50** | **green (new step)** |
| 19 | flow | 129 | green |
| 20 | shipping | 109 | green |
| 21 | audio | 1117 | green |
| 22 | vegetation | 68 | green |
| 23 | killshot | 307 | green |
| 24 | transitions | 58 seams | 36 pop a joint, 0 over baseline |
| 25 | clip_resolution | every clip | every clip in every graph resolves |
| 26 | vfx / vfx_timing | 243 / 22 | green |
| 27 | landing_pose | 149 | green |
| 28 | hud_layout | 9767 | green |
| 29 | facility_map | 47 | green |
| 30 | vfx frame (rendered, Xvfb) | — | green |
| 31 | locomotion | all 7 characters | every gait within the 25 mm standard |
| 32 | tendril | **79** | **green (70 → 79, the new arc section)** |
| 33 | landing readability (rendered) | 14 + 14 | PASS both modes — dive mean 0.150–0.288 / peak 0.690–0.996, ground mean 0.184–0.200 / peak 0.851–0.894 |

The two rendered steps need a display and bring up their own Xvfb; nothing in this table needed a GPU.
What a GPU would change: the stills and the frame benches are software-Vulkan renders (lavapipe), so
their *content* is proven and their *timing* is not. `weapon`'s frame budget is the one measurement
this box demonstrably fumbles under load.

## What I skipped, and why

Every item below is a real entry from the last week of reports, marked amber or carried forward, and
each one is cheaper or more valuable to leave than to take in this pass.

| Item | Source | Why not now |
|---|---|---|
| The rifle optic's aperture is portrait (40 × 55 mm) against the reference's landscape window (2.12 : 1) | CAPY-61, carried forward | A housing redesign of a model this lane did not author. Khai owns the optic's form; reshaping it here would be a silent art-direction change |
| The pistol's front post does not read in its notch; sight radius 0.200 m against the docs' 155–165 mm band | CAPY-61 | Same reason: `pistol.glb` and its markers are the model lane's, and the shipped picture is honest (a notch in a riser, as the reference pistol has) |
| Six of the seven characters still outside the locomotion standard (killshot sprint 383–751 mm foot slide) | CAPY-42 N9 | Re-authoring clips is the animation lane's work; the gate ships with Sentinel gated and the rest printed |
| The world edge reads as a hard horizon line from the air | CAPY-42 N4 | Art direction (fog reach / terrain extent), and the brief asks for a foggy island |
| Three stray root-level GLBs plus `crate_small` are unused | CAPY-42 N2 | Deleting assets is a packaging decision; ~1.5 MB of harmless weight |
| Clip lengths run 12.8–14.6 s against the 15–25 s asked for | CAPY-62 | Re-shooting the three takes is a multi-hour Movie Maker run and the beats are all present |
| `pressure_spawner` sets a `target` property `EnemyAgent` does not have | CAPY-42 N5 | Dead code, not player-visible; the waves do find the runner |
| Level geometry is not tagged `vfx_surface`, so most wall hits resolve to concrete | CAPY-56 | Needs the interior and structure kits tagged and a re-run of the VFX frame suite; the tagging is the level lanes' own files |
| Killshot's speed blend is not phase-synced | CAPY-55 | Animation lane, and the graph is generated — editing it would be overwritten by the next export |

## What went wrong on the way (and what the gate has to know)

- **`DISPLAY` set but no X server.** I exported `DISPLAY=:99` into the whole suite run while the Xvfb
  from setup was not alive, and `run_landing_smoke.sh` only starts its own Xvfb **when `DISPLAY` is
  empty** — so both landing frames died with `Can't create the Wayland display server` and the step
  reported `LANDING SMOKE FAILED`. That is an operator error, not a tree defect: the step is designed
  to bring up its own Xvfb. The merged run below starts Xvfb explicitly and probes it first.
- **A graft has no import cache, and a missing global class is not a parse error you can see coming.**
  Copying `tools/scripted_input.gd` into a second checkout and running a suite that uses it printed
  `Identifier "ScriptedInput" not declared in the current scope` and then **hung** (no script, so
  nothing called `quit`). `godot --headless --path . --import` first, always — the same lesson
  CAPY-42 recorded for a stale cache, from the other side.
- **A still's runner is not where you put it.** `_level_take` placed the runner, and the level's own
  spawn put it back on the drop apron three frames later: the first thermal still was a picture of the
  insertion point. The pose path now waits `settle=` frames and places again.

## Shipping audit, re-run on the current tree

All four of CAPY-42's checks, re-run on this tree, plus the two it added afterwards. The
shipping suite is part of the gate (109 checks), so these are gate results, not a side script.

| Check | Result | Evidence (the check's own line) |
|---|---|---|
| Settings persist across a restart | **Pass** | two separate processes: `settings_write` (1 check) then `settings_read` (29) — `graphics_preset restarts at 2 (got 2)`, `render_scale restarts at 0.6`, `vsync restarts at false`, `quality_index restarts at 1`, `volumetric_fog restarts at false`, `a rebound key survives the restart (J)`, `a rebound pad button survives the restart (PAD X)` |
| Settings reach the live level, not only the file | **Pass** | `the fog switch survives a reload from disk`, `the quality switch survives a reload from disk`, `the render preset survives a reload from disk` |
| A checkpoint still restores | **Pass** | `flow`: checkpoint → death → respawn at the point, restart re-applies it; `mission`: `objective state is restored`, `the belt is restored, not merged`, `the runner respawns at the checkpoint`; `shipping`: `the fall returns to the checkpoint`, `the belt gives the charge up on death` |
| Quitting is clean, no leaked nodes | **Pass** | `the level leaves no orphan nodes at exit (0: )`, and the free took the level from thousands of nodes to the engine's own floor; the harness's exit-line filter only removes the known audio-shutdown lines |
| No console noise in a played session | **Pass** | `a played session raises no error or warning (0 new errors, 0 new warnings)` over 90 s of driven play, and the whole 25-minute suite finished with 0 errors and 0 warnings |
| Demo flags still work | **Pass** | `input_reach`: `demo=1 boots the level instead of the menu`, `area= is read`, `the level starts in the area the flag names (boiler)`, `the runner stands at that area's own anchor ((162, -21, 151))`, `objective= pulls the named objective live`, `runner= selects the runner (sentinel)`, `debug=1 arms the director's force hooks`, and the panel opens on a real `mission_debug` press. In a real process: `-- demo=1 runner=neuromancer` boots clean; `-- demo=1 runner=nosuchrunner` warns `Unknown character id: nosuchrunner`, which is how the flag's value is proven to reach the selection |
| Pause always opens and closes | **Pass** | three open/close cycles by the real action, after a settings visit, and while the runner is down |
| The facility sheet still opens in play | **Pass** | new: `a scripted press opens the facility sheet`, `the sheet is on screen (visible)`, `a second press closes it` — and `11-facility-sheet.png` |

## Cost

About 2.5 h of cloud machine time: the baseline suite, two merged-tree suite runs (one cancelled at
`ui` after I found three more cheap checks to add), roughly nine rendered stills at ~2–5 minutes each
(the facility sheet in the yard took 5 m 45 s for 24 frames — 95 omni lights at 1280×720 on lavapipe),
and the small headless suites at ~10 s each.

## Lesson

**A test harness is a client of the game's input model, and it has to be held to the same contract.**
The rig pressed an action the only way that produces no event; the game was right the whole time, and
two reports in a row recorded the result as a limitation of the game's systems. The generalisable
part is the shape of the fix: one named helper (`ScriptedInput.tap` / `.hold`) that says which kind of
press it is, so a call site cannot pick the wrong one by accident, plus a suite that asserts the
*negative* (a held action must not toggle an edge-read mode) so the harness cannot regress quietly.
The second lesson is about the gate's frame budgets: a 24-frame convergence contract measured green on
a 4-vCPU box is one frame red on a busy 2-vCPU box, and the honest thing is to say which machine the
number belongs to.

## Graft feedback

- `graft new` + `graft path` + `graft radar` + `graft integrate` again behaved exactly as the crew
  rules describe. `graft radar` said *No overlaps between live grafts* while this lane was the only
  live graft, which is a weaker claim than it reads: it cannot say "nothing else landed on main since
  your base" — and `origin/main` did move while this ran.
- **`graft new` on this repo copies 2,264 files** ("copied 2264 files instead of reflinking them: ext4
  does not support reflinks"), and the graft is a *separate* Godot project path — so it has its own
  empty `.godot` import cache. The first suite run there took 23 s just to import and a test that
  referenced a new `class_name` hung without saying why. A `graft new` that seeded the import cache,
  or a `graft doctor` that reported "no `.godot` here", would save that class of confusion. It cost
  me one cancelled suite run and one hung process.
- `graft integrate --test` was not used: this suite needs an import cache and takes ~25 minutes, so
  the gate is run by hand before landing and recorded here (`--test "true"`).
- What I loved: `graft integrate --update-checkout` moved `main` and fast-forwarded the Root in one
  command with a clean tree, and the commit messages read exactly as written — no rewriting, no
  surprise merge commits.
