# CAPY-16 — HUD, menus and character select

## Outcome

The shell, the shared HUD framework and the runner stages are on `main`, in the style guide's
language, and driven the way gameplay can bind to them.

**Shipped**

- **Character select, properly.** Three real runners (Killshot, Sentinel, Neuromancer) on a live 3D
  turntable stage under the `menu` lighting preset: key light, acid/violet/lime rim, plinth, hazard
  ring, floor marks. The stage frames each rig from its own bounds, relaxes the T-pose into an
  A-pose with a slow breathing sway (no idle clips are shipped yet) and swaps runners with a glitch
  cut plus a camera slide. The pick goes into `Game.selected` — which the mission and the intro
  cinematic already read — and is persisted in the settings profile. A loadout panel lists each
  runner's kit; Neuromancer's reads Cyber Sight / Cyberdeck / Tablet / Dagger, and his HUD skin is
  keyed to the green/lime palette his model shipped with.
- **The full menu set.** Main menu (runner bay, runner card, numbered chamfered rows), character
  select, DROP-01 briefing (five objective hooks, deployment package, live runner stage), settings
  (four lighting presets with a live preview, audio buses, controls with live rebinding,
  accessibility), pause (hosts loadout and settings in place so the mission never unloads), loadout,
  and mission results with a stat table, extraction timeline and rank stamp. All in the shell
  language: chamfer top-right/bottom-left only, Saira ExtraCondensed display, Space Mono microtext,
  acid/steel/red semantics, boot-sequence motion, glitch accents on display type only.
- **The HUD framework.** One scene, `scenes/ui/hud.tscn`, class `RunnerHud`, shared by both runners
  and the mission: vitals with armour segments, ammo with magazine pips (or blade charge), compass
  strip with objective/threat/interact markers, interact prompt with hold progress, objective log,
  belt slots, carry banner, extraction bar, subtitle callouts, damage vignette, crosshair with
  hit/kill markers, and the CONTAINED/UNLEASHED/TRANCE state cluster after `effects.gif` (icon box on
  the frame, glowing sine wave, flicker on change). Gameplay **binds**: `RunnerHud.bind(source)`
  connects every documented signal the source has and ignores the rest, and `unbind()` disconnects
  them again. The contract is written down in `game/ui/README.md`.
- **Runner skins.** `ui/hud/skins/skin_*.tres`: Killshot ice-blue box optics, Sentinel's arched lens
  with the red 丰 glyph, and Neuromancer's ghostwire overlay — segmented bandwidth bar with trace
  state, a visibility meter (CLOAKED / EXPOSED / MARKED), numbered quickhacks with READY/TRACED chips
  and bandwidth costs, a scan-target panel, keycap prompts, network/record/camera furniture and a
  lock-on wireframe on the scanned target. While cloaked the whole frame goes dashed and dim and the
  crosshair steps back, so the cloak state is a state of the interface, not a label.
- **Accessibility.** Colourblind-safe marker shapes in addition to colour (and the switch really
  changes marker drawing), HUD layout scale plus a separate type scale that also reaches
  canvas-drawn text, high-contrast chamfered backing plates for the label clusters over bright fog,
  subtitle-style callouts, reduced-glitch motion, and keybindings saved to
  `user://drop_settings.cfg` and re-applied on boot.
- **Verification.** `game/tests/ui_smoke_test.gd` runs as the `ui` step of
  `tests/run_smoke_tests.sh`: opens every screen, switches all three runners, saves and reloads
  settings, rebinds keys (including a conflict), drives the HUD through its signals, checks the
  Neuromancer bandwidth/cloak state, exercises the pause overlay, and asserts the review regressions
  below. Full suite on the merged tree: **ui 66, smoke 256, levels 70, audio 853 — ALL GREEN.**
- **Renders.** `renders/CAPY-16/` (19 files, 13 MB): every screen and HUD state at 1920×1080, the
  1080p switch clip (`character_select_switch_1080p.mp4`, 54 frames), six reference side-by-sides
  (`sbs_*.png`, style still left, DROP right). Full set including extra states:
  `~/.capy/artifacts/captain-andre/renders/CAPY-16/`.

## PR

No pull request: the crew rule is Graft → Root → `main`.

| Commit | What |
|---|---|
| `9b8b181` | graft `ui-hud` — shell, HUD framework, accessibility, tests, renders |
| `e411e0f` | graft `ui-hud-polish` — effects.gif state cluster, Sentinel lens, compact kit panel, Neuromancer lime skin once CAPY-18's model landed |
| `5246004` | graft `ui-hud-review` — every verified review defect fixed, six regression checks added, captures and renders rebuilt |

All three landed after `graft radar` reported no overlaps; conflicts resolved after `graft rebase`
(`project.godot` autoload union, `tests/run_smoke_tests.sh` step union).

## Review

An `anthropic/claude-opus-5-5` subagent was asked for an independent pass against
`docs/style-guide.md`, the style refs, the captures and the code. **Caveat:** the organization's
included usage is exhausted, so that subagent was routed onto `particle/particle-1` — a separate
machine, context and toolchain, but not the Opus cross-check the crew rule wants. A real Opus pass
should run when usage resets.

It returned 19 findings (4 high, 10 medium, 5 low) and confirmed the palette, chamfer direction,
state colours and signal-colour share were clean, and that all 27 documented signal names match their
handlers. All 19 were verified against the code and fixed:

| # | Sev | Defect | Fix |
|---|---|---|---|
| 1 | high | Crosshair never reached screen centre: boot animation and centre anchors fought, leaving a 2 px stub at the top edge | crosshair positioned from the scale container each resize, no boot slide, **regression check asserts (960,540)** |
| 2 | high | 232 px wordmark overflowed its box; tagline drawn through it | 196 px, 214 px box, tagline below the descender |
| 3 | high | `set_bandwidth()` never pushed to the cyber overlay, so the bar read 00/12 beside "07 BW / 12" | pushes bandwidth + max, **regression check** |
| 4 | high | steel microtext measured 1.01:1 over exterior fog | meaningful microtext is bone, plus optional backing plates |
| 5 | medium | `compact` set after `_init()` built the full panel, so the kit overran FIELD NOTES | compact passed to the constructor |
| 6 | medium | stage readouts anchored into the loadout panel and clipped | repositioned under the stage frame |
| 7 | medium | Sentinel's lens dome swept across the health and shield bars | shallow arch over the block |
| 8 | medium | results timeline collided with the stat table | below the table |
| 9 | medium | `unbind()` never disconnected handlers | handler table drives bind and unbind, **regression check** |
| 10 | medium | HUD's own clock overwrote `mission_time_changed` | signal clock wins, **regression check** |
| 11 | medium | HUD decremented its own ammo on `fire`, double-counting once weapons report | HUD no longer simulates rounds, **regression check** |
| 12 | medium | colourblind switch was cosmetic | off draws colour-only dots, on draws shapes |
| 13 | medium | type scale never reached canvas-drawn text | `DropUi.type_scale` + `DropUi.fs()` in every drawer |
| 14 | medium | high-contrast plates missing for the Label HUD | chamfered backing plates, toggled live |
| 15 | low | objective list could reach the scan-target panel | capped at five rows with "+N MORE" |
| 16 | low | compass objective label sat above the 40 px margin | labels hang under the tape |
| 17 | low | top instruments off the 16 px grid | compass/state panel at 32, clusters at the 40 px margin |
| 18 | low | "1 WEAPONS" | singular/plural |
| 19 | low | damage callout attributed to the wrong runner | speaker comes from the definition |

Remaining gaps are honest design calls, not defects: the stages have no idle clips yet (the stage
prefers an `idle` clip the moment one exists), and the stage lighting follows the style guide's
`menu` preset, which is more neutral than the captured Marathon lobby still.

## Needs

Nothing blocking. Three notes for the Captain:

1. The Opus review above did not run on Opus (see the caveat); schedule a real one when usage resets.
2. Idle animations: CAPY-4/8 can land idle clips with no UI change — `CharacterStage` picks up an
   `idle` animation automatically and drops the turntable sway.
3. The `menu` lighting preset is shared with other threads; pushing the stage lighting closer to the
   reference still means changing that preset, not the stage.

## Cost

~2 h 40 min of machine time on a 2 vCPU cloud box: Godot import/test passes ~10 min, 1080p captures
~22 min of frame time across four passes, the switch clip 54 frames in **69 s (1.28 s/frame at
1920×1080, 0.78 fps — ~38× real time for a 30 fps clip)**, the rest authoring and iteration. No
Blender, no GPU.

## Lesson

- The panel language is code, not scene layout: one chamfer/type/chip factory (`drop_ui.gd`) kept
  seven screens consistent and made the effects.gif state cluster a small component.
- A 3D preview inside a Control must render at its own on-screen size. Fixed `preview_width/height`
  with `STRETCH_KEEP_ASPECT_COVERED` silently crops the character whenever the frame aspect drifts;
  sizing the `SubViewport` from `resized` and auto-framing from the model AABB fixed both the crop
  and the "off-centre model" look in one change.
- Tweening `position` inside a `Container` fights layout (every row stacked in one spot), and a boot
  animation that slides an anchor-positioned control leaves it wherever it started. Animations that
  move controls need to know how the control is positioned.
- An autoload that applies user settings can quietly break the shared suites: restoring the saved
  runner at boot made the controller suite spawn Neuromancer. The shell now restores it only when the
  menu is the current scene, and the regression suite covers the HUD's own clock/ammo/binding drift.

## Graft feedback

Loved: `graft rebase <name>` was the whole answer to "main moved three times while I was building" —
one command merged the graft onto the new head and named exactly the files that needed a human.
`graft radar` before each `integrate` never surprised me, and per-graft working trees kept Godot's
import cache honest while audio, level, VFX, cinematic and Neuromancer work landed underneath me.

Pain points (with commands):

- **An integrated graft can't take follow-up work.** After landing, fixes made in the same graft hit
  `graft: graft ui-hud is integrated; only live grafts can be integrated` with no way to reopen it; I
  had to `graft new` twice and copy changed files across by hand. A `graft continue`/`graft reopen`,
  or an integrate that re-opens an integrated graft whose tree has changed, would have saved ~20 min.
- **Conflicts surface only after integrate.** `graft integrate ui-hud --update-checkout` printed
  `conflict ui-hud → main: game/project.godot: line merge conflicts (Mergiraf is not installed)` and
  left the graft untouched; nothing pointed at `graft rebase`, which resolved it in one step. Put
  that hint in the conflict output or in `integrate --help`.
- **The conflicting files are always append-only.** `project.godot` (autoload lines) and
  `tests/run_smoke_tests.sh` (test steps) are what every thread touches; a union-merge rule for files
  the repo marks append-only (or bundling Mergiraf) would remove this whole class of conflict.
- **Untracked engine output counts as graft work.** One `godot --import` inside a graft leaves ~120
  untracked `*.glb.import`/decal PNGs that must be deleted before integrating:
  `git status --porcelain | grep '^??' | … | xargs rm`. `graft status --no-untracked`, or a shared
  `.gitignore` for `*.import`, would keep the picture honest for everyone.
- **`graft path` is the command everything shells out to**, but it prints a bare line among blueprint
  noise; `graft path <name> --export` (ready-made `cd "$(graft path x)"`) would remove a papercut
  from every single invocation.
