# SECTOR 44 shell — proof set

34 shots at 1920x1080, captured with `godot --path game --resolution 1920x1080
res://ui/capture/ui_capture.tscn` on main `4e15ced`. Two screens per process for the shell, one runner
per process for the field and the level: software Vulkan on this machine renders a level frame in
minutes, not milliseconds.

## The shell, in navigation order

| Shot | What it proves |
|---|---|
| `01_boot.png` | The product wordmark SECTOR 44 with the self-test log and runner registry; the boot screen is the project's main scene |
| `02_first_boot_display.png` | First-run setup, step 1: display, applied live |
| `03_first_boot_audio.png` | First-run setup, step 2: the six real buses |
| `04_first_boot_confirm.png` | First-run setup, step 3: confirm and write the profile |
| `05_main_menu.png` | The menu wordmark reads SECTOR 44; PLAY carries OPERATION DROP-01; seven rows; live runner bay |
| `06_character_select_killshot.png` | Killshot's card and stage — his own rig, crimson palette |
| `07_character_select_sentinel.png` | Sentinel's card and stage — cobalt cloak, longsword |
| `08_character_select_neuromancer.png` | Neuromancer's card and stage — green kit, deck |
| `09_briefing_killshot.png` | Header reads OPERATION DROP-01 under SECTOR 44; the package panel stages the runner |
| `10_briefing_sentinel.png` | The briefing re-stages for a different runner |
| `11_loadout_killshot.png`, `12_loadout_neuromancer.png` | The loadout screen's belt, weapons and profile for two runners |
| `13_settings_graphics.png` | Graphics tab: four lighting presets, display, the render preset, the effects list with a scrollbar |
| `14_settings_audio.png` | Audio tab: six buses with reference tones |
| `15_settings_controls.png` | Controls tab: keyboard and pad slots per action |
| `16_settings_accessibility.png` | Accessibility tab: scale, markers, contrast, motion |
| `17_controls_help.png` | The whole bind table with pad glyphs |
| `18_credits.png` | Credits |
| `19_results.png` | Mission report: stat table, timeline, rank stamp and the runner who earned it staged in the card |

## The mission's own interface

| Shot | What it proves |
|---|---|
| `hud_contained_killshot.png`, `hud_combat_sentinel.png`, `hud_low_health_killshot.png`, `hud_bandwidth_neuromancer.png`, `hud_cloak_neuromancer.png`, `hud_trance_sentinel.png` | The HUD states, and that each runner's own skin (accent, kit label, netrunner panels) is what draws |
| `pause.png`, `pause_loadout.png`, `pause_settings.png` | The pause overlay and the two panels it hosts |

## The runners in the game

| Shot | What it proves |
|---|---|
| `level_killshot.png`, `level_sentinel.png`, `level_neuromancer.png` | The real campaign level, the real player, seen from behind at the spawn: each runner's own body, palette and HUD skin, standing the right way round |
| `runner_killshot.png`, `runner_sentinel.png`, `runner_neuromancer.png` | The same three bodies isolated on a bare field, so the model is unobstructed by level geometry |

The per-runner guarantee is not these pictures alone: `game/tests/ui_smoke_test.gd::_runner_models()`
asserts, for every runner, the model scene each of the card, the player, the intro model and the report
stage loads, that it is that runner's own glb, that its materials are nearest to that runner's own
palette, that the level mounts it facing the controller's forward, that the HUD skin is its own, and
that the shared animation state machine resolves every clip it names against that runner's library.
