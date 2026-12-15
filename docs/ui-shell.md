# SECTOR 44 shell: screens, navigation and settings

The shell is the product around the mission: boot, first-run setup, the main menu, the runner bay, the
briefing, the loadout, settings, controls, credits, the in-mission pause overlay and the mission
report. Every screen is built from the same helpers in `game/scripts/ui/drop_ui.gd` and follows
[docs/style-guide.md](style-guide.md) §6, so the shell and the HUD cannot drift apart.

Routes live in `game/scripts/ui/screen_nav.gd` (`ROUTES` and `EDGES`). Those two tables are the source
of truth: `tests/ui_smoke_test.tscn` loads every route, checks every edge and proves every screen is
reachable from boot, so a map that drifts from the code fails the build.

## Navigation map

```mermaid
flowchart TD
    boot["BOOT<br/>wordmark, self-test log, any key"] -->|fresh profile| first_boot["FIRST BOOT SETUP<br/>display → audio → confirm"]
    boot -->|profile set up| main_menu
    first_boot --> main_menu

    main_menu["MAIN MENU<br/>7 rows, active runner bay"] --> character_select
    main_menu --> briefing
    main_menu --> loadout
    main_menu --> settings
    main_menu --> controls
    main_menu --> credits
    main_menu -->|quit| quit([EXIT])

    character_select["CHARACTER SELECT<br/>three runners on the stage"] --> briefing
    character_select -->|back| main_menu

    briefing["MISSION BRIEFING<br/>operation DROP-01, five hooks"] --> mission
    briefing --> character_select
    briefing -->|back| main_menu

    loadout["LOADOUT<br/>belt, weapons, mission fit"] --> character_select
    loadout --> briefing
    loadout -->|back| main_menu

    settings["SETTINGS<br/>graphics / audio / controls / accessibility"] -->|back| return_path
    controls["CONTROLS<br/>keys, pad, contextual verbs"] --> settings
    controls -->|back| main_menu
    credits["CREDITS"] -->|back| main_menu

    mission(["MISSION<br/>the island, the facility, extraction"]) --> results
    results["MISSION RESULTS<br/>stats, timeline, rank"] --> main_menu
    results --> briefing
    results --> mission

    pause["PAUSE OVERLAY<br/>resume / restart / loadout / settings / menu / quit"] -.->|over the mission| mission
    pause -.-> loadout
    pause -.-> settings

    return_path{"return_path<br/>set by the caller"}
    settings -.-> return_path
```

`Back` inside a sub-screen goes to `ScreenNav.return_path`, which the opening screen sets, so settings
opened from the pause overlay returns to the pause overlay and settings opened from the main menu
returns to the main menu. `Tests` and `Controls` set it explicitly.

## Screens

| Screen | Route | Enters from | Leaves to | Controls |
|---|---|---|---|---|
| Boot | `scenes/ui/boot_screen.tscn` | project start | first boot (fresh profile) or main menu | any key, any pad button, click |
| First boot setup | `scenes/ui/first_boot.tscn` | boot | main menu | ← → next/back, ↑ ↓ move, enter, esc skips |
| Main menu | `scenes/ui/main_menu.tscn` | boot, first boot, every back | play, select, loadout, settings, controls, credits, quit | ↑ ↓ select, enter confirm, ← → runner |
| Character select | `scenes/ui/character_select.tscn` | main menu, loadout, briefing | briefing, main menu | ← → switch runner, enter deploy, esc back |
| Mission briefing | `scenes/ui/mission_briefing.tscn` | main menu, character select, results | mission, character select, main menu | enter deploy, esc back |
| Loadout | `scenes/ui/loadout_screen.tscn` | main menu, pause overlay | briefing, character select, main menu | esc back |
| Settings | `scenes/ui/settings_screen.tscn` | main menu, pause overlay, controls | `return_path` | tab row, mouse, pad focus, esc back |
| Controls | `scenes/ui/controls_help.tscn` | main menu | settings, main menu | esc back |
| Credits | `scenes/ui/credits.tscn` | main menu | main menu | esc back |
| Pause overlay | `scenes/ui/pause_menu.tscn` | the mission, focus loss | resume, restart from the named checkpoint, loadout, settings, menu, quit | esc/pad start resume, ↑ ↓ select |
| Mission results | `scenes/ui/mission_results.tscn` | the mission | mission, briefing, main menu | esc main menu |

The pause overlay is not a `ScreenNav` route: it is a `CanvasLayer` in each level's own scene that
registers in the `pause_overlay` group, so the graph above draws it as an overlay over the mission
rather than as a node the router can navigate to. It carries the same rows the router knows how to
follow (loadout, settings, main menu) plus resume, restart and quit, which the level owns.

Every screen: full-bleed backdrop (`grid_backdrop.gdshader` + hazard band), corner registration
marks, a kicker, one glitch-accented hero title, a lowercase mono note and an acid rule, staged in with
`BootSequence` (the first-run setup and the loadout build their columns while the screen is already up,
so they fade in as a whole rather than element by element). Every screen takes a focus on entry (`DropUi.focus_first`), so keyboard and controller
navigation always have a starting point, and mouse hover lights the same acid state as focus.

## Shipping checklist

| Item | Where | State |
|---|---|---|
| Boot screen with the SECTOR 44 wordmark | `boot_screen.tscn` | done |
| First-run setup: resolution + volume before play | `first_boot.tscn` | done |
| Main menu with every screen reachable | `main_menu.tscn` | done |
| Character select, three runners, live stage | `character_select.tscn` | done |
| Mission briefing (operation DROP-01) | `mission_briefing.tscn` | done |
| Loadout | `loadout_screen.tscn` | done |
| Settings, four tabs, live preview | `settings_screen.tscn` | done |
| Controls / help | `controls_help.tscn` | done |
| Credits, including licences | `credits.tscn` | done |
| Pause overlay in mission (also on focus loss) | `pause_menu.tscn` | done |
| Mission results with rank and timeline | `mission_results.tscn` | done |
| Dead buttons | — | none: every row and button resolves to a route or a settings write |
| Keyboard, mouse and gamepad focus | all screens | done, checked by the suite |

## Settings and what they drive

`game/scripts/ui/drop_settings.gd` owns all of it and writes `user://drop_settings.cfg`.

| Tab | Setting | Drives |
|---|---|---|
| Graphics | Lighting preset (P-01 … P-04) | `environments/preset_*.tscn`: the live preview stage and `campaign_level.apply_preset`, which is what the mission loads |
| Graphics | Window mode | `DisplayServer.window_set_mode` (windowed, borderless, fullscreen) |
| Graphics | Resolution | `DisplayServer.window_set_size` and the centred window position |
| Graphics | Vertical sync | `DisplayServer.window_set_vsync_mode` |
| Graphics | FPS cap | `Engine.max_fps` |
| Graphics | Render scale | root `Viewport.scaling_3d_scale` |
| Graphics | MSAA | root `Viewport.msaa_3d` |
| Graphics | Render preset | the scale and MSAA pair together, so the two cannot drift |
| Graphics | Quality | environment SSAO and the fog density multiplier on the live environment |
| Graphics | Volumetric fog, bloom | `Environment.volumetric_fog_enabled` / `glow_enabled`, over every environment the level swaps between (applied on level load, not only in the preview) |
| Graphics | Particles | `GPUParticles3D.amount_ratio` on every emitter, re-applied once a level's emitters exist |
| Graphics | Motion blur | `MotionBlur` pass mounted under the HUD, strength from camera turn |
| Audio | Master / music / SFX / UI / ambience / voice | the six buses of `audio/default_bus_layout.tres`, plus a generated reference tone per bus |
| Controls | Every action, keyboard and pad slot | `InputMap`, with conflict detection and a restore-defaults |
| Accessibility | HUD scale, text scale | the HUD layout scale and every drawn font size |
| Accessibility | Colourblind marker shapes | shape codes on markers instead of colour alone |
| Accessibility | Subtitles | the HUD callout subtitles |
| Accessibility | Reduce motion | glitch bursts, state-panel flicker and screen transitions |
| Accessibility | Pause on focus loss | pauses the mission when the window loses focus |
| Accessibility | High contrast plates, marker labels, compass hostiles, damage vignette | the HUD rendering switches |
| Profile | Last runner, first-boot done | which runner the shell stages and whether boot asks for setup |

## Proof

```sh
# whole shell graph, every setting, rebinding, brand guard
godot --headless --path game res://tests/ui_smoke_test.tscn
# persistence across a real restart (two processes)
godot --headless --path game res://tests/settings_restart_test.tscn -- phase=write
godot --headless --path game res://tests/settings_restart_test.tscn -- phase=read
# every screen and HUD state to 1920x1080 PNG
godot --path game --resolution 1920x1080 res://ui/capture/ui_capture.tscn -- out=/abs/dir
```

`game/tests/run_smoke_tests.sh` runs the UI suite and both restart phases as part of the full gate.
