# CAPY-42 — Release QA sweep: defects, soft-locks, shipping audit

## Outcome

The loop is shippable after six fixes; before them it was not. Two defects made normal play visibly
wrong on every run — a **script error on every bullet that landed** (so no run could ever report a
headshot or a truthful accuracy figure) and **free healing** (a heal press with an empty belt refilled
25 hp, forever, in a mission built on scarce med kits). Four more broke the settings and the second
drop: the graphics tab never persisted, three of its controls never saved at all, `RESET DEFAULTS`
left custom key binds live, the fog density compounded every visit, the level ignored the fog/glow/
quality switches entirely, and the hack bus outlived the level carrying run 1's compromised readers
into run 2 while leaking an orphan node at teardown.

All six are fixed on `main`, each with a reproduction in a new suite (`game/tests/shipping_test.tscn`,
94 checks) that is now part of `game/tests/run_smoke_tests.sh`. The whole suite is green on the merged
tree, including everything that landed from the other threads while this ran (26 commits: the SECTOR 44
shell and play icon, grass interaction, indoor lighting, a settings/display rewrite, the macOS export
work).

## Second pass — main itself was red (2026-12-16)

The first pass closed on a merged tree that was `ALL GREEN`, and that claim did not survive a clean
clone. `git archive origin/main` of head `22dbe44` extracted to a pristine tree (a `git clone` of the
Graft remote fails on this machine with `invalid index-pack output`), then the real
`game/tests/run_smoke_tests.sh` on that untouched tree: **`FAILED … exit=1`**. Exactly four steps
fail, and every other step passes on the same tree — mission (80), flow (129), ammo (33), audio
(1117), vegetation (68), killshot (262), hud_layout (3027), facility_map (47), levels, structures,
lighting, locomotion, tendril (70).

| Step | Exit | First real error in its log | Introducing commit |
|---|---|---|---|
| `ui` | 1 | `killshot state machine names its clips (20)` ×2 — the blend tree names `KS_Pistol_Idle_Low` etc. but the library resolves only `stance/…` | `22d3eab` "killshot: rebase lifted clips onto the Model node…" (library paths moved to `stance/`, tree not) |
| `smoke` | 1 | `rounds damage the WARDEN (100.0 -> 100.0)` — the warden takes nothing | `51fde17` "killshot: carry poses, weapon sights and a first-person sight picture" |
| `shipping` | — | 104 checks, 0 failures, then 5 × `ERROR: The InputMap action "tablet" doesn't exist` | `51fde17` (the sight camera's unhandled-input path) |
| `facility` | — | 62 checks, 0 failures, then 16 × the same `tablet` error | same |

**The `smoke` failure, bisected.** An isolated combat probe (`CombatSmoke` only, 27 checks) is green
on `14b2a70` (the previous head) and on `a4b7f01` (CAPY-44's ammo economy), and red from `51fde17`
on. The mechanism, proved on `22dbe44`: while aiming, `ShoulderCamera.active_camera()` returns
`_sight_camera` and `get_aim_point()` then casts along the weapon's optical axis instead of the gaze.
The sights themselves are valid (`sight_picture` 1.00), but the servo that should carry the chest
onto the aim never converges — aim point `(-73.19, -8.66, 191.11)` against a target at
`(0.0, 1.35, 0.0)`, a 29.91° miss, with `_aim_blade` saturated at its 60.00° clamp (camera yaw 7.90,
model yaw 66.03, sight yaw −21.55). Forcing `active_camera()` back to the chase camera restores
27/27. Their own `res://tests/weapon_presentation_test.tscn` is red on `main` for the same reason
(43 checks, 11 failed, including "the chest leads the camera onto the sights (28.89 deg)") and is not
wired into `run_smoke_tests.sh`.

**What I fixed here** (all on `main`, each verified on its own before the full run):

| Defect | Fix | Evidence |
|---|---|---|
| Rounds miss because the sight picture owns the view while the weapon is off the aim line | `ShoulderCamera._step_sight_picture` only hands the view over when `sight_error_degrees() <= sight_align_degrees` (new export, 1.5°) — below it the sight picture is honest, above it the shoulder view keeps the fire ray on the aim | `smoke_test` 2593 checks, 0 failures, `SMOKE TESTS PASSED` |
| 19 stance clips named without the `stance/` prefix the library uses | `killshot_animation_tree.tres`: all 19 qualified | `ui_smoke_test` 285 checks, 0 failures |
| `InputMap action "tablet" doesn't exist` on every key event for a runner without a deck | `campaign_level._ready` calls `HackInput.ensure()` after `Hacknet.attach(self)` | facility 0 errors, shipping 0 errors |
| ui_smoke's clip floor (`> 40`) asserted the old Sentinel graph's size, not the invariant | floor is `>= 12` with the resolving-library check as the real gate; plus three new `shipping_test` regressions (sight picture only on the aim, every blend-tree clip resolves, the hacking actions exist) | `shipping_test` 104 → **109** checks |

**Routed, not fixed:** the aim servo is the Killshot presentation thread's code. `_aim_blade`'s 60°
clamp saturates and the chest never comes round to the sights; my guard keeps the *shot* honest, not
the *stance*, and it cannot make a 29.9° stance error look right through the optic. That thread's
`weapon_presentation_test.tscn` is the right gate for it and should be wired into
`run_smoke_tests.sh` once it is green.

**Verification, full suite on the fixed tree (`22dbe44` + these five files): `ALL GREEN`, exit 0** —
import, editor, ui (285), settings write/read, smoke (2593), movement, hacking, levels, facility,
structures, lighting, mission (80), ammo (33), flow (129), **shipping (109)**, audio (1117),
vegetation (68), killshot (262), hud_layout (3027), facility_map (47), locomotion, tendril (70);
0 failures, 0 errors, 0 warnings.

### The merged tree — `5627b00`, one red step that is not this thread's

`origin/main` moved four commits while this pass ran (`2f94f47`: the shadow budget, the VFX rebuild, the
landing-readability work, the Killshot animation rebuild). I merged them, refreshed the import cache
(`--import`; a stale cache makes half the tree fail to parse, which is what the first merge run showed),
and ran the full suite on the result:

- green: import, editor, ui (293), settings write/read, smoke (2620), movement (114), hacking (140),
  levels (71), facility (62), structures (127), shadow budget (36), mission (80), ammo (33), flow
  (129), **shipping (109)**, audio (1117), vegetation (68), killshot (307), vfx, vfx timing,
  hud_layout, facility_map, landing readability (both modes pass), locomotion, tendril (70).
- **red: `lighting` — "every emissive is under its cap (7 over)"**, 123 checks, 1 failed: the VFX
  rebuild (`486eda7`) puts seven VFX lights above the suite's 6.0 cap — `explosion.tscn` 30.00,
  `muzzle_flash_rifle.tscn` 16.00 ×2, `muzzle_flash_pistol.tscn` 10.00 ×2, `parry_sparks.tscn`
  9.00 ×2. **Routed, not fixed**: that is the VFX thread's deliberate light response against the
  lighting suite's readability cap, and the two owners have to agree on which number wins. Lowering
  the energies here would fight an art decision I do not own, and raising the cap would weaken a gate
  the lighting thread wrote for night readability.

`smoke`'s warden failure is masked on this tree rather than fixed: the animation rebuild takes the
stance error from 29.91° to 9.75°, which is still enough for the fire ray to miss at range. That thread
now owns it (CAPY-57), and I gave it the bisect, the mechanism and a red-first reproduction.

### The ammo economy, re-verified (N1 → CAPY-44, landed `e349b04`)

The four acceptance checks are asserted by name in `ammo_economy_test.gd` (33 checks, 0 failures):

- a rifle magazine raises the reserve by exactly its 30 rounds and the HUD's reserve text follows it,
  including through a checkpoint reload (41 heavy / 7 light / 3 in the magazine);
- a gunshot kill drops a `heavy` magazine, count 30, within 1.5 m of the body — and a melee kill drops
  none;
- with an empty magazine and an empty reserve the rifle butt-stroke still starts on `melee`, damages
  and staggers, and spends no round;
- a full pouch refuses the pickup, pays out nothing and stays at the cap; a partial pouch takes it.

### Interior lighting, re-measured (N3)

The interior lighting thread landed a pass while this ran. `env_interior_facility.tres` is now
ambient 0.24 (was 0.2), volumetric fog density 0.0065 (was 0.02), glow HDR scale 1.4, glow intensity
0.7. Fresh 1600×900 stills of the three views I flagged, on merged `main`:

- `08_service` — readable: floor, walls and the pump skids separate, the teal haze no longer washes
  the top half of the frame. Left: the near ceiling practical blows to pure white and the skids read
  as black silhouettes.
- `10_vault` — readable: the `SECURE` lettering, the hazard band, the red plaque and the vault door
  all legible.
- `11_chamber` — the defect I reported is **fixed**: the cradle is lit and legible on the
  hazard-striped floor, where it was near-black before. Left: a heavy red cast from the ceiling
  practicals and a very dark foreground column.

These are art-direction calls, not defects: the frame reads and the objective is findable.

The pass is not free: the campaign scene carries **74 more omni lights** than when the first performance
table was taken (see *Performance sanity*), and the interior frame could no longer be benched at software
speed, so the readability win and its cost have to be judged together on the device.

Stills: `renders/CAPY-42/shots/08_service.png`, `10_vault.png`, `11_chamber.png` (1600×900, shipped
default preset, re-shot on merged `main`).

| | |
|---|---|
| Thread | CAPY-42 |
| Landed on | `main` — `d765a59` (graft `release-qa`) + merge of `origin/main` `3053c2b`, pushed |
| New suite | `game/tests/shipping_test.tscn` (94 checks), wired into `run_smoke_tests.sh` |
| Defects found | 7 (6 fixed, 1 hardening), plus 8 reported-not-fixed, 1 of them now in progress (N1 → CAPY-44) |
| Suite state | `ALL GREEN` on `22dbe44` + this pass's five files (merged to `5627b00`, where the only red step is the VFX emissive cap recorded below) — 2593 smoke, 1117 audio, 3027 hud_layout, 285 ui, 262 killshot, 129 flow, 109 shipping, 80 mission, 70 tendril, 68 vegetation, 47 facility_map, 33 ammo checks; 0 failures, 0 errors, 0 warnings. The first pass's `3053c2b` was green here and **red on a clean clone** — see *Second pass* |

## PR

No pull request: the crew works in the Graft Root. This landed as graft `release-qa` integrated onto
`main` (`d765a59`, on top of `1417c6b`) and pushed. `origin/main` then gained nine more commits from
the other threads (the playtest fix and the macOS export work), so main was merged again and the whole
suite re-run on the result (`3053c2b`). Two conflicts, both in code the other threads had also been
editing: `campaign_level._ready` (their `apply_preset(DropSettings.graphics_preset)` is kept, my live
`DropSettings.subscribe` sits beside it) and `drop_settings.apply_to_environment` (they had fixed the
fog compounding with a `drop_base_fog` meta on the same day — their key is kept, mine dropped).

Verification on the merged tree (`3053c2b`), full `game/tests/run_smoke_tests.sh`: **ALL GREEN** —
import, editor, ui, settings write/read, smoke, movement, hacking, levels, facility, structures,
lighting, mission (80), flow (129), **shipping (94)**, audio (1117), vegetation (68), killshot (262),
locomotion, tendril (70); 0 failures, 0 errors, 0 warnings.

## Needs

Nothing blocking. Two decisions that are not mine, written up rather than taken:

1. **Killshot's ammunition economy — decided and in progress (CAPY-44).** There is no ammo resupply
   anywhere in the level and a gunner has no melee, so a dry Killshot could only sneak past or die.
   Andre's ruling (2026-12-15): resupply both ways — magazine pickups placed through the facility on
   the same pickup system as the medkits (belt/ammo HUD included), enemies dropping a compatible
   magazine when killed by a gunshot, and a rifle/pistol butt-stroke on the `melee` action wired to
   the melee clips already in Killshot's animation set. Another thread is implementing it; this
   report's defect N1 stays **in progress** until it lands and is re-verified.
2. **The bomb chamber renders nearly unreadable** (see N3) — the indoor-lighting thread landed while
   this swept; the captures in `renders/CAPY-42/shots/` were taken on the merged tree and show every
   sub-level room either near-black (the bomb chamber) or washed out by the ceiling strips and fog (the
   vault, the pump hall). Needs the lighting owner's eye, and if it is intended, it needs a light the
   player can actually find the cradle with.

## Cost

One cloud machine (4 vCPU / 16 GB), roughly 2 h 40 m wall clock including provisioning: the baseline
suite (~7 min), 8 iterations of the new suite (~40 s each once warm, ~6 min once the 90 s soak and the
cinematic were added), the full suite runs (~10 min each), and the 720p facilities bench (7 min for
five views at software-Vulkan speed). No GPU, no Blender.

## Lesson

The suite was green and the game was not. Every defect here came from a path no test walked: a handler
that could never succeed (`String(enum)`), a second heal that bypassed the mission, a UI tab whose
controls were never saved, a static singleton nobody attached to the tree, and a level that never read
the settings it published. A "release QA" pass needs its own suite that asserts *the player's* outcome
(no free health, a shot counted, a setting still there after a reload), not only that systems run.
The other half of the lesson is about the sweep's shape: reading the code found three of the six,
walking the loop as an abuser found two, and one (the hack bus) only surfaced as an orphan-node
counter at teardown — keep that counter in the gate.

---

# Defects

Severity is delivery weight: **high** = normal play is visibly wrong or a resource system is broken;
**medium** = a player-visible feature does not work as shipped; **low** = hardening or polish.

| # | Severity | Defect | Reproduction | Status |
|---|---|---|---|---|
| D1 | **high** | Script error on every bullet that hits a body; `headshots` and accuracy can never be counted | Fire at a warden until a hit lands. `CampaignLevel._on_hit_confirmed` does `String(result["zone"])` over a `DamageInfo.Zone` enum → `Invalid call. Nonexistent 'String' constructor` and the handler aborts | **Fixed** — compares the enum (`int(result[&"zone"]) == DamageInfo.Zone.HEAD`). Regression: `shipping_test` asserts a head hit counts, a body hit does not, and a live shot lands on the run |
| D2 | **high** | Free healing: a heal press with an empty belt heals 25 hp, forever | Set `belt.medkits = 0`, damage the runner, press heal: health goes up. `PlayerCombat._on_action(&"heal")` healed 25 hp on its own while `MissionDirector.heal_runner()` independently spends a kit and heals 45 | **Fixed** — the runner only heals off that press when no mission owns medicine (the combat lab still works). Regression: empty belt heals nothing, one kit heals and leaves the belt, a full-health press keeps the kit |
| D3 | **medium** | Graphics settings never persisted: lighting preset, render preset and quality changed nothing on disk | Settings → Graphics → pick NATIVE / a lighting preset / QUALITY LOW, quit, relaunch: back to shipped defaults. Their panel handlers were the only ones in the tab that did not save (audio and accessibility all do; the new `settings_restart_test` proves the file round-trips, but nothing on the panel ever wrote it) | **Fixed** — all three save and apply. Regression: a change made through the panel survives a reload from disk, render scale included |
| D4 | **medium** | The level ignored the fog/glow/quality switches, and `apply_to_environment()` multiplied fog density in place | Set VOLUMETRIC FOG off in the pause menu: the mission keeps its fog. Reopen settings twice: fog thickens each time (density ×1.35 per call at QUALITY < HIGH) | **Fixed** — the level copies its preset environment, applies the switches, subscribes to `DropSettings` so a pause-menu change lands mid-mission, and the authored density is remembered once. Regression: switches reach `active_environment()`, applying twice is idempotent |
| D5 | **medium** | `RESET DEFAULTS` was half a reset | Rebind reload to T, then Settings → RESET DEFAULTS: the bind stays live in the session (the dict was cleared without replaying the defaults) and reappears as "R" only after a relaunch; the viewport kept the old render scale | **Fixed** — reset replays the shipped binds, re-applies the render preset and publishes. Regression: reset returns the bind, the preset and the scale, and the level picks them up |
| D6 | **medium** | The hack bus outlived the level: run 2 inherited run 1's compromised nodes, traces and dark sectors, and `Hacknet` leaked as an orphan node | Hack the SEC-02 reader, finish (or restart), start a second drop: the reader starts COMPROMISED and the sector door opens without a hack; teardown reports 1 orphan node (`Hacknet`) | **Fixed** — the campaign level attaches the bus, so it is per-run and frees with the level. Regression: compromise a node, free the level, the bus holds no compromised nodes and orphan count is 0 |
| D7 | low | A pickup could pay out twice if called after its face was spent | Focus a med kit, press interact, then call `interact()` again on the same item: the belt gains a second kit. The sensor gates on `can_interact`, the item itself did not | **Fixed** — `PickupItem.interact` refuses when it is no longer available. Regression: the same kit pays out once |
| D8 | **high** | Aiming missed: the sight picture owned the view while the weapon sat ~30° off the gaze, so `get_aim_point()` cast along the barrel and rounds went wide of the crosshair | Aim down a rifle at a warden: `sight_picture` reaches 1.00, but the aim point lands 29.9° off the target and nothing takes damage (`smoke_test`: `rounds damage the WARDEN (100.0 -> 100.0)`). The stance servo never converges — `_aim_blade` saturates at its 60° clamp | **Fixed (view level)** — the handover is gated on `sight_error_degrees() <= sight_align_degrees` (1.5°). The stance servo itself is routed (CAPY-57): their `weapon_presentation_test` stays red (11 failures, the chest now 9.75° off), and the consequence is that Killshot's ADS view does not engage until the servo converges — honest shots over a view that misses. Regression: `shipping_test` asserts the view only hands over when it is on the aim |
| D9 | **high** | Killshot's entire stance library was dead: 19 clips named `KS_…` while the library resolves `stance/KS_…`, so the blend tree played nothing | `ui` step: `killshot state machine names its clips (20)`, `killshot library resolves every clip […]` | **Fixed** — I qualified all 19 in `killshot_animation_tree.tres`; the Killshot animation rebuild then regave the library plain `KS_…` keys, so that thread's tree (taken in the merge) is the one that ships and mine is dropped. `ui` is 293 checks green on the merged tree |
| D10 | medium | A runner without a deck spammed `ERROR: The InputMap action "tablet" doesn't exist` on every unhandled input event — 5 in shipping, 16 in facility, scaling with key events | Read the `shipping`/`facility` logs on a clean clone: checks pass, then the error per input event | **Fixed** — `campaign_level._ready` calls `HackInput.ensure()` after `Hacknet.attach(self)` |
| D11 | low | `ui_smoke`'s clip floor (`> 40`) asserted the size of the old Sentinel graph rather than the invariant, so a legitimate 20-node Killshot tree failed the gate | The same `ui` step, independent of D9 | **Fixed** — I relaxed it to `>= 12`; the Killshot thread independently settled on `> 15` for the same reason, and **their version is the one in the merge**, which also confirms the 20-node graph is intended. Three new `shipping_test` regressions are mine (sight picture only on the aim, every blend-tree clip resolves, the hacking actions exist) |

### Reported, not fixed (and why)

| # | Finding | Why it is not fixed |
|---|---|---|
| N1 | **Killshot runs dry with no recourse.** No ammo pickup or resupply exists in the level (`reserve_start` 72 light / rifle reserve), and `_melee()` gives a gunner nothing (no blade). A dry Killshot cannot fight at all | **Fixed and re-verified — CAPY-44 `e349b04`** (Andre's ruling, 2026-12-15): magazine pickups through the facility on the medkit pickup system with the belt/ammo HUD, a compatible magazine dropped by enemies killed with a gunshot, and a rifle/pistol butt-stroke on `melee` using Killshot's existing melee clips. All four acceptance checks re-asserted on merged `main` — see *The ammo economy, re-verified* |
| N2 | **Modelled but unreachable:** `assets/props/crate_small/crate_small.glb` (used nowhere), and three stray root-level duplicates nothing references: `assets/props/tablet.glb`, `assets/characters/neuromancer.glb`, `assets/weapons/dagger.glb` | Deleting assets is a packaging decision; listing them is the valuable part. All four are harmless dead weight (~1.5 MB) |
| N3 | **Fixed by the interior lighting pass** (was: every sub-level interior read badly on the shipped preset). The bomb chamber (`renders/CAPY-42/shots/11_chamber.png`) is near-black with a blown-out ceiling practical and no legible cradle; the vault (`10_vault.png`) and the pump hall (`08_service.png`) are the other way round — floors, crates and pump skids fall into dark blue while the ceiling strips and the fog wash the top half of the frame white. The reader's `T2 // SEC-02` plate is the one thing that reads | **Fixed — interior lighting pass** (`env_interior_facility.tres` is now ambient 0.24, volumetric density 0.0065, glow HDR scale 1.4, glow intensity 0.7). Re-shot on merged `main`: `10_vault` reads its lettering and hazard band, `08_service` reads floor and pump skids, and the bomb chamber is finally legible. What is left is art direction: ceiling practicals blow to pure white, prop silhouettes are low-contrast in the pump hall, and the chamber carries a heavy red cast |
| N4 | **The world edge reads as a hard horizon line from the air** (`renders/CAPY-42/shots/04_complex.png`): the island/water plane ends in a straight cut with no distance haze over it | Art direction (fog reach, terrain extent). The brief asks for a *foggy* island, so this may be a lighting-preset decision rather than a bug |
| N5 | `pressure_spawner` sets a `target` property on the spawned warden that `EnemyAgent` does not have, so the extraction waves hunt on perception alone | Behaviour is acceptable (they do find the runner); the property is dead code, not a defect a player can see |
| N6 | `drop_item` (drop the charge, G / D-pad up) is not in the rebind table and is missing from the input table in `docs/godot-project.md` | Documented gap; the control works |
| N7 | `Game.intro_progress` is advertised as "a quit mid-sequence resumes at the beat it stopped on", but `Game.play()` resets it, so the opening always restarts | Behaviour is defensible (a replay is fine); the comment overstates it. Verified: quitting mid-cinematic returns to the menu, and the next drop starts cleanly at the bay |
| N8 | The extraction pressure spawner's units are `enemy.tscn` on the real archetype — verified **not** placeholders | Reported because the class is still named `PressureUnit`/"placeholder" in comments; nothing visible is greybox in play |
| N9 | **Six of the seven characters fail the locomotion standard and the gate only checks Sentinel.** `validate_locomotion.py` gates Sentinel (clean: 0.0 mm foot slide on every gait) and prints the rest with `--no-fail`: killshot **70** failing rows (sprint foot slide 383–751 mm per step), gunner 25, scout 14, marksman 9, neuromancer 1 | Re-authoring clips is the animation thread's lane and out of scope for this sweep. The numbers are in `logs/drop-smoke/locomotion.log`, and the gate's own comment says gating all seven today would land a permanently red build |

# Shipping audit checklist

| Check | Result | Evidence |
|---|---|---|
| Settings persist and apply on next boot | **Pass (after fixes)** | `shipping_test`: fog/glow/quality/render preset written through the panel, reloaded from `user://drop_settings.cfg`, applied to the live level environment; `ui_smoke_test` covers presets, volumes and rebinds |
| Game quits cleanly, no leaked nodes | **Pass** | Freeing the level takes it 9,099 → 52 nodes, 0 orphan nodes, no mission director left. The engine's exit-time "N resources still in use / ObjectDB instances were leaked" lines are the known audio-mixer shutdown artefacts the harness already filters; unchanged by this sweep |
| A saved checkpoint loads | **Pass** | `flow_test` (checkpoint → death → respawn at the point, restart re-applies it) and `mission_test` (objective state + belt restored, not merged) |
| Controller and keyboard navigate every screen | **Pass (focus graph)** | `shipping_test` walks the main menu with `ui_down`, opens the pause overlay with a row focused and cycles 6 rows; every menu row takes focus. The pad bindings were left as shipped and are exercised by the existing suites — a physical controller was not available on this machine |
| The pause menu can always be opened and closed | **Pass** | 3 open/close cycles by the real `pause` action, after a settings-panel visit, and while the runner is down |
| No debug overlays or placeholder labels in normal play | **Pass** | `MissionDebugPanel` and `HackDebugOverlay` hidden; no world `Label3D` carries DEBUG/PLACEHOLDER/TODO; the runner is the modelled body, not `placeholder_model.tscn` |
| No console errors or warnings during a session | **Pass (after D1)** | 90 s of driven play (5,400 physics frames of strafing, jumping, crouching, firing, reloading, swapping, healing, interacting) raises 0 errors and 0 warnings, and the 7-minute rendered facilities capture run raised none either. Before D1 every landed bullet raised a script error |
| Alt-tab / focus loss | **Pass (by design, landed upstream)** | `drop_ui_boot` opens the pause overlay on `NOTIFICATION_APPLICATION_FOCUS_OUT` when `pause_on_focus_loss` is on |
| Quit mid-cinematic, spam interact, die mid-objective, fall off the map, run out of medkits and ammo, switch runner | **Pass** | `shipping_test` covers quit-mid-cinematic, six interact presses per pickup, death with the objective on the shoulder, the kill floor with a checkpoint, an empty belt and a dry gun; `flow_test` covers a second run, restart and a death. A mid-run runner switch is not reachable: the only path to character select ends the run |
| Traversal states cannot soft-lock | **Pass** | `movement_test` (watchdog on every scripted move, hang timeout, refuse-impossible-geometry) is unchanged and green |

# Performance sanity

Software Vulkan (lavapipe/llvmpipe) cannot prove frame rate — the same capture rig reports 0.6 fps for
a frame the M3 renders in 16.5–17.0 ms. What software rendering *can* prove is the workload, so these
are the numbers to watch against the docs' device measurement.

`facility_capture.tscn`, shipped default preset (PERFORMANCE: 0.85 render scale, 2× MSAA), 720p window,
20 samples after 30 warmup frames, camera at each documented viewpoint:

| View | Median | Draw calls | Primitives in frame |
|---|---|---|---|
| `01_approach` (fence, gate, works) | 1,784 ms | **7,681** | **19.7 M** |
| `03_yard` (compound from the gate) | 1,620 ms | 4,793 | 18.1 M |
| `04_complex` (whole works, aerial) | 1,632 ms | 7,323 | 19.2 M |
| `08_service` (U1 pump hall) | 799 ms | 1,925 | 2.2 M |
| `11_chamber` (U2 bomb chamber) | 668 ms | 1,736 | 1.8 M |

Runtime census of the shipped scenes (`tools/qa_census.tscn`, headless, whole tree), re-read at the
end of this sweep:

| Scene | Triangles | Mesh instances / surfaces | Lights (total / sun / omni / spot) | Particles |
|---|---|---|---|---|
| `campaign.tscn` (first pass) | 1,766,314 | 3,978 / 4,188 | **103** (2 / 21 / 80) | 17 |
| `campaign.tscn` (now) | **1,789,816** | 4,091 / 4,301 | **178** (2 / **95** / 81) | 17 |
| `intro_cinematic.tscn` | 1,356,338 | 1,104 / 1,172 | 108 (1 / 26 / 81) | 20 |

**The interior lighting pass added 74 omni lights to the campaign scene** (21 → 95) for a 1.3 % rise in
triangles. That is the largest single change to the frame's cost this sweep, and it is why the interior
bench could not be re-run at software speed: the same rig that reported 668 ms for `11_chamber` earlier
in this sweep now takes more than 11 s per frame at 720p (34 frames, hard timeout at 6 min 20 s), and a
full 120-sample bench timed out twice. The number cannot be trusted from this machine any more — the
machine also restarted mid-run — so the table above stands as the reference and **the interior cost has
to be re-benched on the device** before the next lighting or shadow pass. The first lever is the 95
omnis and the 81 shadow-casting spots, not the geometry.

Against `docs/facility-complex.md` (works 672,896 + compound 261,080 + sub-levels 123,628 =
1,057,604 triangles, 143 lights, 195 merged meshes): the campaign's runtime triangle count is ~67 %
higher because the census also counts the island terrain, the vegetation scatter, the prop dressing
and the enemy models, which the facility table does not. Lighting is *lower* in live nodes (103 vs the
table's additive per-area 143). No runtime census existed in the repo before this one, so treat the
table above as the reference for the next sweep.

**What grew, and the flag:** the exterior frames submit **11× their triangle count** in primitives
(19.7 M from 1.77 M triangles) — that is the 80 spot lights and the sun re-submitting the merged
geometry through shadow passes, and it is the same multiplier a GPU pays. Draw calls in the 4.8k–7.7k
band are high for a 60 fps target at 1080p; the docs' device measurement (16.5–17.0 ms) says the M3
still holds it, but this is the number to re-measure before adding another shadow-casting light rig,
and the cheapest lever if the frame budget slips is shadow casting on the small interior spots.

# Content completeness

Every character, weapon, prop and kit the brief asks for is reachable in play:

- **Runners (select):** Killshot (`killshot.glb`, pistol + rifle), Sentinel (`sentinel.glb`, longsword),
  Neuromancer (`neuromancer.glb`, cyberdeck + tablet + dagger + tendrils) — all three instantiate with
  their rig, animation tree, HUD skin and kit (`flow_test`, `shipping_test`).
- **Enemies:** `scout`, `gunner`, `marksman`, `id_officer` (WD-00, the chip carrier) — all four spawn in
  the campaign's four fights plus the fence walkway, and all three enemy weapons are mounted
  (`enemy_rifle` on scout/officer, `enemy_heavy` on gunner, `enemy_marksman` on marksman).
- **Props:** bomb, ID chip, medkit, data shard (collectible), crates (`crate_std`, `crate_tall` in the
  level, `crate_cover` in the combat lab), airship (opening bay).
- **Kits:** medkits on the belt with the HUD belt strip, ID chip clearance, the carried charge with its
  movement penalties, the netrunner's deck/cloak/dagger.

**Modelled but not used in play:** `crate_small.glb`; the stray root-level duplicates
`assets/props/tablet.glb`, `assets/characters/neuromancer.glb`, `assets/weapons/dagger.glb`.

**Used but still placeholder:** nothing visible. `HackerRig` can build a slab-and-screen deck/tablet if
its GLBs are missing (they are present), and the extraction waves are real wardens, not greybox.

**Reachable but with a gap:** Killshot's ammunition (N1) has no source in the level.

# Graft feedback

What worked, from a thread that landed twice in two rounds:

- `graft new <name>` then `cd "$(graft path <name>)"` is the workflow the crew rules describe, and it
  is genuinely cheap to follow — `graft radar` answered "No overlaps between live grafts" in both
  rounds even while four other threads were landing.
- `graft integrate <name> --update-checkout` is the piece worth documenting in CREW.md: without the flag
  the integration fails with `main is checked out in Root, so its working tree would fall behind`, and
  with a detached Root HEAD it fails with `Root's HEAD is detached; choose a branch with --onto`. Both
  are one flag away from working, but neither message says `git checkout main` first.
- `graft: warning: copied 2200 files instead of reflinking them: ext4 does not support reflinks` — the
  cloud machines are ext4, so a graft of this repo costs a full 2.2k-file copy. Worth knowing before
  making ten of them.

Pain points that cost real time in this pass:

- **A green merge is not a green tree.** Merging the crew's incoming commits left a stale `.godot`
  import cache; the next test run reported a dozen `Parse error` failures across VFX and lighting
  scripts that had nothing to do with any diff. `godot --headless --path game --import` first, always.
  If `graft integrate` could run that refresh (or CREW.md name it in the landing recipe), a whole class
  of false reds would disappear.
- **`pgrep -f <name>` matches your own polling command.** Watching a Godot run with
  `pgrep -f facility_capture` inside a loop reports "still running" forever because the loop's own
  command line matches. `ps -C godot` is the reliable check, and it belongs in the crew rules next to
  the "one editor per project path" rule.
- Cloud machines sleep about two minutes after a turn ends unless a `wait` watches the operation, so
  every long bench must be registered as a watched operation *and* re-registered when a machine
  restart cancels it. A 20-minute render bench is right at that edge.

# What I would fix next, with more time

1. **The Killshot aim servo** (routed in D8): carry the chest onto the sights so the optical axis
   converges instead of saturating `_aim_blade`'s 60° clamp. Then wire
   `res://tests/weapon_presentation_test.tscn` — red on `main` today — into `run_smoke_tests.sh`, and
   the 1.5° guard in `ShoulderCamera` stops being load-bearing.
2. **Bring the other six characters up to the locomotion standard** (N9) and gate all seven. The
   instrument already exists; the clips need re-authoring, killshot's sprint above all.
3. **Distance haze over the world edge** (N4): give the exterior preset enough fog length to hide the
   terrain cut from the air, then re-measure the exterior bench views.
4. **Trim the shadow-caster set** on the interior spot rig and re-run the bench; 80 spots is where the
   11× primitive multiplier comes from.
5. **A real controller pass** — the focus graph is asserted; a physical pad on the device should
   confirm the ring, the pause button, and the fail-to-focus case after a scene change.
6. **Fold the abuse cases into `flow_test`'s second run**: die mid-objective *after* picking up the
   charge with a checkpoint inside the chamber, and restart from the pause menu twice in a row.
7. Delete the three stray root-level GLBs and `crate_small` once Khai confirms nothing else references
   them by path.
