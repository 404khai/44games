# CAPY-25 — Integration lane: combat, mission systems and VFX landed on main

Ran on a cloud Linux machine (2 vCPU / 15 GiB, Ubuntu 24.04, no GPU) with the
toolchain from `scripts/setup-cloud-toolchain.sh`: Godot `4.7.2.stable.official.ed1daf0bf`,
Blender `5.3.1`, Graft `0.2.1`, software Vulkan/GL through lavapipe + Xvfb.

## Outcome

Three feature branches were merged with current `main`, gated on the full headless
suite, and landed through Graft in the prescribed order. `main` ends at
[1644f62](https://github.com/404khai/sector44/commit/1644f62) with every suite green.

| Landing | Branch | Branch head | Merge / landing | Suite on the landed main |
|---|---|---|---|---|
| 1. Combat + AI | `wip/CAPY-12` | `14a9be0` | `644b694`, pushed in `0b79bfd` | 1617 checks, 0 failures, 0 errors |
| 2. Mission systems | `wip/CAPY-13-r2` | `7931e3b` | `2b58262`, pushed in `1644f62` | 1746 checks, 0 failures, 0 errors |
| 3. VFX | `wip/CAPY-11` | `3683e3c` | already on main (`db4a499` + `4b615fe`) — no delta to land | VFX smoke: 182 checks, 1 pre-existing failure, see below |

Green runs the final claim rests on: `main` @ `1644f62` and again on the pushed head
@ `4ab67b1`, `game/tests/run_smoke_tests.sh` headless, `ALL GREEN`, exit 0 — UI 66, smoke 455,
hacking 101, levels 70, structures 121, mission 80, audio 853 = **1746 checks, 0 failures,
0 errors, 0 warnings**. The only commits after `4ab67b1` touch `reports/` only.

The known unrelated failure "handoff camera sits behind the runner" did **not** appear in any
run: it passes on main (`smoke_test.gd:258`, `pass handoff camera sits behind the runner
((-0.338271, 2.075657, 3.403198))`). Nothing was papered over for it.

### Landing 1 — combat and AI (`wip/CAPY-12`, `14a9be0`)

Graft `combat-land`, base `6536a59`, merge commit `644b694`; `graft integrate` landed
`69fad06`, `8e30325`, `14a9be0`, `644b694`.

`14a9be0` ("Combat merged with main (graft backup)") is a single-parent commit that carries a
wholesale copy of an older main, so 47 of the 49 merge conflicts were stale copies of files the
branch never authored — `game/levels/island/*`, `game/scripts/level/*`, `game/scripts/cinematic/*`,
`game/scenes/vfx/*` and `game/tools/build_vfx.gd` among them. Resolved by taking main's side
(authoritative, newer); none of those files carry combat content.

Two conflicts were real:

- `game/tests/smoke_test.gd` — kept both suite calls, in the order
  `_controller_suite()` → `_cinematic_suite()` → `_combat_suite()`.
- `game/scenes/ui/hud.tscn` — took main's code-built HUD wholesale (`load_steps=2`), bumped it to
  `load_steps=3`, re-added the `combat_feedback.tscn` ext_resource as `9_feedback` and the single
  line `[node name="CombatFeedback" parent="." instance=ExtResource("9_feedback")]`. The branch's
  shields/ammo/crosshair nodes were **not** brought back: main's `hud.gd` builds those widgets in
  code and exposes no `%Ammo`/`%Weapon`/`%Health`, which is exactly why the bridge had nothing to
  write to.

Re-derived the two commits that only ever existed on the dead device: the merge of main is
`644b694`, and `game/scripts/combat/feedback/hud_combat_bridge.gd` (+ `.uid`) is deleted with its
`CombatBridge` node — no other file referenced `HudCombatBridge`.

Graft gate: 1617 checks (UI 66, smoke 406, hacking 101, levels 70, structures 121, audio 853),
0 failures, 0 errors. Main moved twice while I worked (`6cd7723` structures signage, `3ca0786`
capture rig); each time Root merged it and the full suite was re-run before pushing.

### Landing 2 — mission systems (`wip/CAPY-13-r2`, `7931e3b`)

Graft `mission-land`, base `0b79bfd`, merge commit `2b58262`; landed `7931e3b` and `2b58262`.
The local integrate commit the author had (`ba721f6`) is not in the pushed history — its content is
inside `7931e3b`, as the Captain's handoff said. Verified: `git cat-file -t ba721f6` → not a valid
object here.

Conflicts, 15 total:

- 14 `game/assets/**/*.import` add/add conflicts — Godot import metadata that both trees generated
  independently. Main's copies won; only the `uid=` line differed. Main already tracks every one of
  these files, so the branch's generated duplicates were dropped rather than re-added, and no file
  main tracks was deleted.
- `game/tests/run_smoke_tests.sh` — union: main's step list plus the mission step, each suite call
  exactly once, in the order import, editor, ui, smoke, hacking, levels, structures, **mission**,
  audio, with the matching `grep` line for `MISSION`.

Stale path fix re-derived from the device: `game/scenes/mission/mission_test_level.tscn` pointed its
`28_e7e12` ext_resource at `res://scripts/mission/objective_marker.gd`, which the branch renamed;
repointed to `res://scripts/mission/mission_marker.gd` (the script the branch ships and the one
`game/tools/build_mission_test.gd:426` already sets). No other `objective_marker.gd` reference
remained (the group name `objective_marker` is intentional and unchanged).

Gate: first pass failed with **1 gate hit that was not a merge defect** — the import step on the
fresh graft did not finish the font import before the editor step loaded the theme
(`Cannot open file 'res://.godot/imported/SpaceMono-Regular.ttf-*.fontdata'`, 13 such lines).
Warm re-run: **ALL GREEN**, 1746 checks — UI 66, smoke 455, hacking 101, levels 70, structures 121,
**mission 80**, audio 853 — 0 failures, 0 errors. The mission suite's own end-to-end objectives,
clearance chip, bomb carry/extraction, belt, checkpoints and takedown counting all pass.

Main moved twice more (`c0ce56c` nm-pass3, `8ed4f18` exterior chroma); Root merged both and the
final green run above is on that merged tree.

### Landing 3 — VFX (`wip/CAPY-11`, `3683e3c`)

**There is nothing left to land: the VFX work is already on main, polish included.**
Evidence, from a merge done in graft `vfx-land` (base `1644f62`) and then aborted rather than
committing an empty commit:

- Every one of `wip/CAPY-11`'s 21 conflicts is import metadata or an older export of an enemy decal
  (`.import` uid churn, `gunner/id_officer/marksman/scout/*_decal.png`, three `enemy_*` weapon
  decals). Resolving to main's side left the staged tree **byte-identical to main**
  (`git diff --cached --stat origin/main` → empty).
- The branch has **zero** files that main lacks (`comm` over both trees).
- Its VFX scenes and scripts are identical to main's, which came from `db4a499` "VFX: pooled GPU
  particle library, sword trails and screen effects" and `4b615fe` "VFX polish: readable impacts,
  crescent sword trail, calmer stage lighting" — i.e. the polish the author still had pending on the
  device is already on main. Nothing was invented to fill the gap, per the brief.
- Every other file where the two trees differ is main being newer: `.gitignore` (harness logs,
  `__pycache__`), `game/project.godot` (audio autoloads, `drop_item`, mission layers), `hud.tscn`,
  the menus, and the enemy GLBs/decals, which main re-exported in `286a49f` after the repaint.

Two things the VFX owner should know (out of scope here — I did not touch VFX behaviour or its tests):

1. `game/tests/vfx_smoke.tscn` is not wired into `run_smoke_tests.sh`, so the VFX suite never runs in
   the gate. Run alone on main it reports **182 checks, 1 failure**:
   `impact_metal particles 25 <= 24`. The budget table says 24 (`game/tests/vfx_smoke.gd:19`) and the
   scene carries 25 (`game/scenes/vfx/impact_metal.tscn`), both last changed by `4b615fe`, so the
   mismatch came in with the polish commit, before any landing of mine. My landings touch no path
   under `game/scenes/vfx`, `game/scripts/vfx` or `game/tests/vfx_smoke.*`
   (`git diff --stat 6536a59 HEAD -- <those paths>` is empty). It is a real over-budget particle count,
   not a flaky check, and I left it failing rather than move the threshold.
2. The "impact re-record" the owner had pending is likewise absent from the branch — no new impact
   decal or texture exists on `wip/CAPY-11` that main does not already have.

## What stayed behind on the branches

- `wip/CAPY-12`: the HUD bridge script and its `CombatBridge` node (deleted deliberately — the new
  HUD has no labels for it); its 47 stale copies of main files.
- `wip/CAPY-13-r2`: 14 duplicate `.import` files and the `.import` uid churn; the old
  `objective_marker.gd` reference; `ba721f6` exists only as content inside `7931e3b`.
- `wip/CAPY-11`: everything it holds is already on main; only its older exports and uid churn are
  left behind.

## Conflicts across all three landings

`game/tests/run_smoke_tests.sh` and `game/tests/smoke_test.gd` are the append-only files every
thread edits. The rule applied: every suite call kept exactly once, in a stable order
(ui, smoke, hacking, levels, structures, mission, audio), and inside `smoke_test.gd` the order
controller → cinematic → combat.

## Needs

Nothing blocking. Three decisions for the Captain:

1. Add `vfx_smoke` to `run_smoke_tests.sh` (and let the VFX owner settle the `impact_metal` budget:
   either the scene's 25 is intended and the table should be 25, or the scene is over budget).
2. `game/.gitignore` covering `*.import` would end the uid-churn conflict class for every future
   landing.
3. The harness needs a two-pass contract on a cold cache (see Lesson); either the import step should
   be repeated while the font cache is cold, or the editor step should run after a re-import.

## Cost

About 40 minutes of machine time: ~4 min provisioning (apt was cold), five full suite runs at
roughly 2.2 min each (1617–1746 checks), plus merges and conflict analysis. The four upstream pushes
that landed under me cost three extra suite runs.

## Lesson

Merge conflicts in this repo are almost never content: they are one branch's wholesale copy of an
older main (47 of the combat merge's 49 conflicts) or Godot import metadata regenerated on both
sides. Triage by asking "did this thread author this file?" — `git diff --name-only <merge-base>
<branch-head>` gives that set in one command — and only then read the conflict. The other half of
the lesson is that a green suite is a claim about a tree, not about a branch: with four other threads
pushing to main every few minutes, each push must be followed by a merge and a fresh suite run, or
the green claim refers to a tree nobody has.

## Graft feedback

Loved: `graft new` + `graft path` give every landing its own honest tree, so one Godot import cache
never confuses another landing, and `graft integrate --update-checkout` landing four commits with
their original messages (`69fad06`, `8e30325`, `14a9be0`, `644b694`) keeps authorship readable in
the history. `graft radar` answering "No overlaps between live grafts" in one line before each
integrate is exactly the reassurance needed.

Pain points (with commands and output):

- **`graft integrate` says "no test gate ran" but nothing wires the gate.** `graft integrate
  combat-land --update-checkout` prints `note: no test gate ran: set [integrate] test in
  graft.toml to test before landing`. Nobody has set `[integrate] test`; a default of
  `game/tests/run_smoke_tests.sh` (or a `graft gate` verb that runs a command in the graft and
  refuses to land on failure) would stop every thread hand-rolling "run the suite, then integrate,
  then run it again on Root".
- **An integrated graft is closed to follow-up work.** After landing, main moved three times; each
  time I had to merge in the Root rather than in the graft. `graft rebase` on an integrated graft
  answers `graft: graft combat-land is integrated; only live grafts can be integrated`. A
  `graft reopen`/`graft continue` (or letting `graft rebase` accept an integrated graft) would keep
  the work in one place.
- **A graft can never be empty, and it hides that fact.** Landing 3 was a merge whose tree equals
  main's; the useful answer is "nothing to land", but `graft integrate vfx-land` would have had to
  either fail or land an empty commit. `graft integrate` printing `nothing to land: tree matches
  main` would make a no-op verification legible.
- **`graft new` copies the whole tree on ext4** (`warning: copied 1527 files instead of reflinking
  them: ext4 does not support reflinks`, 0.08–1.3 s, ~60 MiB each) and does not say which revision it
  based the graft on until the summary line (`Created graft mission-land … (base 0b79bfd)`), which is
  easy to miss in the copy warning.
- **Engine output still counts as graft work.** A Godot import pass inside a graft writes untracked
  `*.import` files; `graft status --no-untracked` would keep that out of the picture. Here the repo
  tracks them, so they collided as merge conflicts instead.
