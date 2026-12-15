# CAPY-33 — SECTOR 44: the rebrand and the finished shell

## Outcome

The game is **SECTOR 44** everywhere a player or a reader meets its name, and the shell around the
mission is complete: eleven screens, all reachable and escapable, every one of them built from the same
chamfered, acid-and-steel language, with settings that drive the real engine systems and survive a
restart.

**The name.** `project.godot` (`config/name = "SECTOR 44"`, description), the boot screen wordmark, the
main menu wordmark, the HUD's product mark (`SECTOR 44` + `// OPERATION DROP-01`, bottom-centre), the
mission briefing/results/pause kickers (`OPERATION DROP-01`), `docs/style-guide.md`,
`docs/audio-guide.md`, `docs/audio-levels.md`, `docs/godot-project.md`, `docs/structures.md`,
`game/ui/README.md`, the tool scripts' headers, and `README.md` (which was still an unrelated project's
readme: "Saddlebound", Node/npm commands, a browser-game pitch — replaced). `DROP-01` survives as the
operation inside Sector 44, and the in-fiction stencils (`DROP BAY`, `00 // DROP`, the drop-storm
lighting preset, `Beat.DROP`, freefall) are untouched.

**Verification.** `game/tests/run_smoke_tests.sh` on the pushed head: UI smoke 285 checks, core smoke
2570, movement 114, hacking 140, level smoke 70, structures 127, lighting 123, mission 80, flow 129,
audio 891, killshot 262, tendril 70 — zero failures, zero errors, zero warnings, `ALL GREEN`.

**The shell.** Existing screens kept and finished; four new: boot, first-run setup, controls/help,
credits.

| Screen | State |
|---|---|
| Boot (`boot_screen`) | new — wordmark, self-test log, runner registry, any key to continue; now the project's main scene |
| First boot setup (`first_boot`) | new — display → audio → confirm, each step applied live |
| Main menu (`main_menu`) | reworked — seven rows (play, runner, loadout, settings, controls, credits, quit) on a 640 px rail, active-runner strip, live runner bay |
| Character select (`character_select`) | header + framing fixed; focus lands on the *active* runner's card, which previews it |
| Mission briefing (`mission_briefing`) | shared header; package panel filled with mission params; stage reframed |
| Loadout (`loadout_screen`) | rebuilt with a mission-fit panel; compact belt layout so the select rail fits |
| Settings (`settings_screen` + `settings_panel`) | four tabs extended: display, effects, six buses with per-bus test tones, keyboard+pad rebinding, accessibility |
| Controls (`controls_help`) | new — the whole bind table, pad glyphs, contextual parkour verbs |
| Credits (`credits`) | new — team, build, systems, licences |
| Pause (`pause_menu`) | kicker rebranded; loadout/settings hosted as before; registers as `pause_overlay` |
| Results (`mission_results`) | rebuilt layout: no header overlap, rank panel, timeline, three exits |

**Settings that work.** `game/scripts/ui/drop_settings.gd` now carries:

- *Display*: window mode (windowed/borderless/fullscreen), resolution, vsync, fps cap —
  `DisplayServer` + `Engine.max_fps`.
- *Rendering*: the four lighting presets, render scale (`Viewport.scaling_3d_scale`), MSAA, quality,
  volumetric fog, bloom, particle budget (`GPUParticles3D.amount_ratio` on every emitter), motion blur
  (a real full-screen pass under the HUD, `scripts/vfx/motion_blur.gd` + `ui/shaders/motion_blur.gdshader`).
- *Audio*: six sliders — master, music, SFX, UI, ambience, voice — writing the buses that
  `audio/default_bus_layout.tres` actually mixes on, with a generated reference tone per bus.
- *Controls*: every action rebinds keyboard/mouse **and** pad independently, conflicts are stolen with
  a report, defaults restore.
- *Accessibility*: HUD and text scale, colourblind marker shapes, subtitles, high-contrast plates, marker
  labels, compass hostiles, damage vignette, **reduce motion**, **pause on focus loss**.

Everything writes `user://drop_settings.cfg`.

**The bug this thread found and fixed.** The old `DropSettings` listed its buses as
`["Master", "Music", "SFX", "Voice"]` and *created* any that were missing. The layout's buses are
lowercase (`music`, `sfx`, `ui`, `ambience`, `voice`), so the settings screen silently built four
duplicate buses and the sliders controlled ones nothing played through. The six sliders now map to the
real buses, and the suite asserts `AudioServer.bus_count` does not change when settings load.

## The per-runner model audit

The brief asked for proof that every runner shows its own model, materials and HUD skin in every
scene. Auditing that turned up three real defects, none of which any existing test covered.

1. **Killshot had no model scene.** `game/characters/killshot.tres` carried no `model_scene`, so
   character select showed his rig while the level fell back to `CharacterStage.MODEL_FALLBACK` —
   `res://scenes/player/placeholder_model.tscn`, the graybox. He now points at his own wrapper.
2. **The rigs were authored facing +Z.** Blender's -Y forward lands in Godot facing +Z, and this
   controller's forward is -Z (`atan2(-x, -z)` yaw, and the graybox's weapon socket at `-0.34` on Z).
   With the real model in the level the runner ran backwards and the sidearm sat over the wrong
   shoulder; the placeholder's symmetric body had hidden it. `_load_model()` now turns
   definition-supplied models round, and the smoke suite asserts the mounting per runner. The tendril
   lash, which measures its chain from the point the wires landed on, then refused a neighbour because
   that point had moved to the far flank: it now measures reach and line of sight between bodies.
3. **A CanvasItem leaked per character-select visit.** The compact loadout card built a
   `VBoxContainer` for the profile stats and never parented it. Three suites caught it as a quit-time
   RID warning; the box is now built only in the full panel.

The regression guard is `_runner_models()` in `game/tests/ui_smoke_test.gd`. Per runner it asserts: the
definition carries a model scene, the scene path is that runner's wrapper, the wrapper points at that
runner's own glb, the colour on the select stage, on the in-level player and on the intro model is
nearest to that runner's own primary palette and closer to it than to any brother runner's, the level
mounts the rig facing the controller's forward, the HUD skin is that runner's and not a shared one, the
results card names the runner who ran it, and the animation state machine resolves every clip it names
against that runner's library (Killshot and Sentinel deliberately share one state machine; Killshot's
retargeted library keeps Sentinel's clip names on its own rig, so a library that stops naming them
would freeze him where no model check would notice).

The suite's older aim helper was also wrong in a way the model change exposed: it aimed the camera rig
at a target without accounting for the shoulder offset, so it only hit because the placeholder's weapon
socket happened to sit near the camera axis. It now solves yaw and pitch against where the camera
actually looks, after the aiming pose has settled.


## The merge with the rest of the crew's main

`main` had moved 22 commits (the facility expansion and the tendril rebuild) by the time the shell was
ready to land, so the graft was integrated and then `origin/main` merged into it. Four files conflicted
and each was resolved by keeping both sides rather than picking one:

- **`drop_settings.gd`** — main added two shipped render presets (`PERFORMANCE` 0.85 scale + 2x MSAA,
  `NATIVE` native + 4x); the shell added the window/mode/vsync/fps/effects set. Both are kept, with the
  presets writing the same scale/MSAA fields the shell's controls write. Main also renamed `bloom` to
  `glow` to match `Environment.glow_enabled`; the shell adopted that name (all panel rows, the restart
  reader table and both suites updated) and the loader still accepts a `bloom` key from an older profile.
- **`settings_panel.gd`** — the shell's rebuilt tab gains a `PRESET` row from main above its RENDER
  SCALE / MSAA / QUALITY rows, so the shortcut and the fine controls sit together.
- **`drop_ui_boot.gd`** — one `apply_display()` call covers what main's `apply_graphics()` did (window,
  frame cap, render scale, MSAA, particle budget), so the boot screen calls it once.
- **`tendril_lash.gd`** — main added a Faraday gate to the chain; it now tests the arc between the two
  bodies, which is also where the chain's reach is measured.

The merge also exposed a gap the tendril rebuild left: Killshot's rebuilt animation library carries 87
clips but the shared state machine names 95, so thirteen crouch and crouch-combat clips (diagonal
strafes, turns, the stand/crouch transitions, the combat crouch set) have nothing to play. The model now
aliases each to the nearest authored clip (`CLIP_ALIASES` in `sentinel_model.gd`), which keeps him
animating while crouched instead of holding a blank blend point. The shell suite's per-runner animation
check fails if a gap appears that the alias table does not cover, so the debt cannot grow silently.


## The independent review, and what it changed

An `anthropic/claude-opus-5-5` subagent reviewed `main` against `docs/style-guide.md` and the
`docs/ui-shell.md` checklist, with the 31-shot proof set, and reproduced `ui_smoke` (280 checks) and
the settings restart pair (29) itself. Verdict on the core claims: branding clean, navigation sound,
per-runner models genuinely wired, HUD skins distinct, audio/controls/accessibility tabs driving real
buses, `InputMap` and HUD consumers. It then found what the checklist had been allowed to overstate.

| Severity | Finding | What changed |
|---|---|---|
| high | The graphics tab stopped at the settings screen: the mission always loaded the first lighting preset, fog/glow/quality were applied only to menu stages, and the particle budget ran before any level emitter existed | `campaign_level.apply_preset(DropSettings.graphics_preset)` on load; `apply_to_environment()` over both environments the level swaps between, idempotent from a cached base fog density; particle budget re-run in `_late_wiring` once emitters exist |
| medium | The mission report named the runner but never showed him | `RunnerStage` (the menu's CharacterStage) inside the rank card, asserted by `_runner_models()` |
| medium | QUALITY was inert and never saved | `_set_quality` now goes through `_apply_and_save`, and quality drives SSAO and the fog multiplier on the live environment |
| medium | Two RENDERING headings on the graphics tab | one section, preset row under it |
| medium | Settings lists cut a row in half with no scrollbar | `SCROLL_MODE_AUTO`, so the rail shows there is more |
| medium | The pause overlay's RESTART row pointed at nothing (`set_checkpoint` did not exist) | implemented, and the row names the checkpoint; the level's dead `flash_death` call removed |
| low | The doc's nav map drew edges the router does not have, and the pause overlay was not marked as an overlay | mermaid and screen table corrected, the overlay documented as a `pause_overlay`-group CanvasLayer |
| low | "Every screen is staged with BootSequence" was not true of two screens | doc says what those two do instead |
| low | The results screen was exempt from the focus assertion; the boot pair was not in the escape walk | exemption removed, boot hand-off and the first-run exit are checked |
| low | The HUD proof shot labelled the sword runner with a rifle; the `runner_*.png` shots were a harness, not the level | HUD takes the runner's own kit title; `level=1` captures load the real campaign level behind the runner's shoulder |

Every finding was fixed except one in part: the field-harness `runner_*.png` shots stay (they isolate the
body) and the level captures sit beside them as the stronger proof.


## PR

No PR: CREW.md forbids branches and PRs for this crew. Landed on `main` through Graft.

- Graft `sector44-shell` on base `ede25ce` (root `cc0b3f6b4c7d165bfb1958f6ee3c8c90`), integrated with
  `graft integrate sector44-shell --update-checkout`, pushed from the Root with `git push origin main`.
- Remote re-pointed mid-thread after the repository rename: `404khai/44games` → `404khai/sector44`
  (`git remote set-url origin https://git.capy.ai/404khai/sector44.git`).

Commits on main, oldest first:

| Commit | What it lands |
|---|---|
| b7d7256 | Resolve the rebase: shell docs and results layout against the current main |
| be83e49 | prove every runner loads its own model, palette and clips in every scene |
| a3b9407 | stop the compact loadout panel orphaning its profile box |
| 8dc19cf | mount the shipped rigs facing the controller's forward |
| 8f2765e | chain the tendril from the shocked body, not from the point the wires landed on |
| c7ce7ba | capture the runners as the level renders them |
| 644e739, 124a5b7, 2e2ed15 | merges of `origin/main` (facility expansion, tendril rebuild, neuromancer rebuild, animation-event restore) |
| f7897de | stand in the clips the rebuilt runner libraries no longer carry |
| 54f3ba2 | make the graphics tab reach the mission, and stage the runner on the report |
| b680969 | report the SECTOR 44 shell, with the proof set (`reports/CAPY-33.md`, `renders/CAPY-33/`) |
| 03d163c … fbba596 | eight merges of `origin/main` (facility expansion, tendril rebuild, animation-event restore, neuromancer rebuild, macOS packaging, probe lab, release QA) — final push at fbba596 |

`main` was moving under the landing the whole hour — the push was rejected four times and each rejection
was merged and re-verified rather than forced.

## Graft feedback

**What I loved.** `graft path` plus a real filesystem path meant every existing tool — Godot, the
capture batcher, `rg` — worked unchanged, no copy-in/copy-out dance. `graft radar` answering "no
overlaps between live grafts" in a second made the crew's shared `main` feel safe. `graft status`
printing the delta as a file list with `committed since base: 60` was the fastest way to sanity-check
that a rebase had kept the whole shell.

**Pain points.**

- `graft integrate sector44-shell` refused with `main is checked out in Root, so its working tree would
  fall behind; land elsewhere with --onto, or pass --update-checkout to fast-forward Root`. That is a
  hard stop for the crew's workflow, because CREW.md tells us to work in the Root checkout on `main` —
  the Root is always checked out. `--onto` is not a thing for this workflow (no branches).
- With `--update-checkout` the integrate then conflicted and *left the graft unchanged and the queue
  holding two failed entries*:
  ```
  conflict  sector44-shell  main
    README.md: line merge conflicts (Mergiraf is not installed)
    game/scripts/ui/mission_results.gd: line merge conflicts (Mergiraf is not installed)
  ```
  The queue is a useful record, but there is no way to see *what* the conflict is short of
  re-deriving it by hand: no conflict files were written anywhere I could find, and `graft queue` only
  names the paths. I ended up doing the merge myself (`graft rebase` style) inside the graft and
  resolving `README.md`, `docs/godot-project.md` and `game/scripts/ui/mission_results.gd` by hand.
- `graft integrate --help` does not mention that the integrate runs tests, so the first attempt looked
  like it had hung (it was running Godot headless).

**What I would like to see.**

- `graft integrate --dry-run` that merges into a scratch tree and prints per-path conflict hunks, so a
  shell-heavy change can be pre-flighted in seconds instead of a full round trip.
- A flag that lets integrate land into a Root whose checkout has `main` checked out by stashing/
  restoring the checkout, since every crew member is told to work there.
- `graft queue` entry carrying the path to a conflict file (or the raw `git merge-tree` output) for
  each conflicting path.
- `graft radar --json` for scripting; today the success line ("No overlaps between live grafts.") is
  the only machine-checkable output.


## Needs

Nothing that blocks the shell. Two notes for whoever owns the runners next:

- Killshot's own animation export is thirteen clips short of the shared state machine (see below); the
  model stands in the nearest authored clip, and the list is in `CLIP_ALIASES` in
  `game/scripts/characters/sentinel_model.gd`.
- The alias mechanism (`AnimationClipFill`) exists because generated animation libraries and shared
  state machines can now drift apart silently; it is a bridge, not the fix.

No questions were asked of Khai; the decisions below were made in-thread.

## Renders

`~/.capy/artifacts/captain-andre/renders/CAPY-33/` — 34 shots at 1920x1080 with an index
(`README.md`) that says what each one proves. Shell screens in navigation order, the HUD states, the
pause overlay and its panels, the three runners isolated, and the three runners in the campaign level
itself.

## Cost

One cloud Linux machine (`machine_01M9X65A43G2QR758SJV4Y2EEZ`, 8 GB), provisioned with
`scripts/setup-cloud-toolchain.sh`. Godot capture on software Vulkan (llvmpipe) is the expensive part:
~1–2 minutes per 1080p screen with a live character stage, so the 28-screen proof set runs two screens
per process (~12 minutes). Two overlapping capture processes got the machine's memory cap tripped early
on — one process per project path, and small batches, is the fix.

## Lesson

- **Two Godot capture processes on one machine will be OOM-killed**, and the failure looks like a
  silent crash mid-run. Batch by screen, one process at a time, and check `pgrep -c godot` before
  launching.
- **A GDScript parse error in the scene under test does not fail fast**: `godot ... res://x.tscn`
  hangs until the shell timeout instead of exiting. `--check-only` on the changed scripts first saves
  ten minutes a cycle.
- **Static classes have no self-reflection**: `DropSettings.get("key")` is a non-static call, so a
  settings persistence test needs an explicit reader table.
- **Focus is behaviour.** Focusing the first button in character select previewed the first runner and
  silently overrode the staged one; focus has to follow the current selection.
- Godot's theme makes a `Button`'s minimum height (64 px here) larger than the number a layout assumes,
  so a seven-row menu needs measuring, not arithmetic on `custom_minimum_size`.

## Decisions made (no questions asked)

1. **The shell hierarchy.** `SECTOR 44` is the product; `OPERATION DROP-01` is the mission. Every kicker
   that used to read `DROP-01` alone now reads `OPERATION DROP-01`, so the mission never reads as the
   game's name.
2. **Boot is the main scene.** A game with a first-run setup needs the boot screen to own launch, not
   the main menu; `ScreenNav` routes boot → first boot (fresh profile) or main menu.
3. **Six buses, no shadows.** The mixer's own names are the contract; the settings layer never invents
   a bus.
4. **Motion blur is a real pass** rather than a stub toggle: a directional smear along the camera's
   angular velocity, mounted under the HUD so the interface stays crisp, hidden entirely when off.
5. **Particles are a budget**, not a toggle: HIGH/HALF/OFF drive `amount_ratio` on every emitter, which
   is what actually costs fill rate.
6. **The shell's own header helper.** `DropUi.screen_header()` derives the note/rule/content positions
   from the title size, so overlapping headings (results, briefing, loadout all had them) cannot come
   back.
7. **README replaced.** The repository readme described a different project entirely.

## Honest remaining gaps

- Motion blur was verified to mount/refresh and to sample nothing when off (suite), but its *look* at
  speed was not tuned against gameplay footage in this thread — it is a plausible smear, not yet an
  art-directed one.
- The particle budget is applied at level load and on every change to it, but an emitter spawned later
  in a level (a thrown device, a spawned effect) waits for the next settings change rather than being
  picked up as it appears.
- The pad is exercised through the bind slots and focus navigation in headless tests; no physical
  controller was driven.
- The character-stage cameras frame all three runners inside their frames at 1080p, but Killshot's
  shoulder blocks still sit close to the left edge in the wide bay.
- Killshot is still short thirteen crouch clips in his own export; the model stands in the nearest
  authored clip for each. The art export should carry them, and then `CLIP_ALIASES` can go.
- Killshot holds the sidearm low at the hip in the idle pose rather than at a combat-ready height; the
  weapon mount is driven by the rig's hand bone, so a hold-pose offset for the sidearm belongs to
  whoever next touches `weapon_holder.gd`.
