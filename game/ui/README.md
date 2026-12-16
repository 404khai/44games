# SECTOR 44 interface layer

The shell, the HUD framework and the runner stages. Everything here follows
[docs/style-guide.md](../../docs/style-guide.md) §6 and takes its palette, type and chamfer geometry
from `scripts/ui/drop_ui.gd` — screens never hard-code a colour or a corner radius.

## Layout

| Path | What it is |
|---|---|
| `scripts/ui/drop_ui.gd` | Palette, type, chamfer/bar factories, chips, marker shapes, backdrop, the shared screen header and the settings widget factories. |
| `scripts/ui/drop_settings.gd` | Persisted settings (`user://drop_settings.cfg`): display, the four lighting presets, the six mixing buses, controls, accessibility, chosen runner. |
| `scripts/ui/screen_nav.gd` | Every shell route, the route graph the suite walks, and `return_path`. |
| `scripts/ui/boot_screen.gd` | Cold-start wordmark and self-test log; hands off to first boot or the shell. |
| `scripts/ui/first_boot.gd` | First-run setup: display, six audio buses with test tones, confirm. |
| `scripts/ui/controls_help.gd` | The whole input map, keyboard and pad, plus the contextual parkour verbs. |
| `scripts/ui/credits.gd` | Credits and licences. |
| `scripts/ui/drop_ui_boot.gd` | Autoload (`DropUI`) that loads settings before the first scene and re-applies the runner pick. |
| `scripts/ui/hud.gd` | The shared HUD scene (`scenes/ui/hud.tscn`, class `RunnerHud`). |
| `scripts/ui/hud_layout.gd` | Where every HUD cluster sits. One table, measured by the layout suite; the HUD places its elements from it and nothing else hand-positions a cluster. |
| `scripts/ui/hud_objectives.gd` | The objective log: a compact chamfered panel that leads with the objective the runner is on, and opens the whole list on `objective_log` (TAB). |
| `scripts/ui/hud_map.gd` | The facility map: one plan, two presentations (Neuromancer's tablet, the suit's visor). |
| `scripts/ui/map_reveal.gd` | What has been explored; rides the mission checkpoint. |
| `scripts/ui/hud_vitals.gd`, `hud_compass.gd`, `hud_belt.gd`, `hud_subtitles.gd`, `hud_cyber.gd` | HUD components. |
| `scripts/ui/hud_scan.gd` | The visor block (thermal, night vision, the suit cell, the pulse's state) and the scan panel a pulse populates. Fed by `scripts/vision/vision_rig.gd`; see [docs/vision-modes.md](../../docs/vision-modes.md). |
| `scripts/ui/hud_skin.gd` + `ui/hud/skins/*.tres` | Per-runner HUD skins. |
| `scripts/ui/character_stage.gd` | The 3D runner stage (turntable, lighting preset, auto-framing). |
| `scripts/ui/settings_panel.gd` | Settings UI, reused by the settings screen and the pause overlay. |
| `scenes/ui/*.tscn` | Boot, first boot, main menu, character select, briefing, loadout, settings, controls, credits, results, pause, HUD. |
| `scripts/vfx/motion_blur.gd` + `ui/shaders/motion_blur.gdshader` | The camera motion-blur pass the graphics setting drives. |

## Driving the HUD

Gameplay **emits signals; the HUD binds**. `RunnerHud.bind(source)` connects every signal the source
has and ignores the rest, so a mission can land its own set incrementally:

```gdscript
@onready var _hud: RunnerHud = $UI/HUD

func _ready() -> void:
	_hud.bind(self)          # this node emits the signals below
	_hud.bind_player(player) # optional: runner skin + movement readout

signal vitals_changed(health: float, armour: int, armour_max: int)      # health 0..1
signal shield_changed(shield: float)
signal ammo_changed(rounds: int, magazine: int, reserve: int, weapon_name: String)
signal weapon_changed(weapon_name: String, kind: StringName)            # &"gun" / &"blade" / &"deck"
signal objective_set(id: String, text: String, state: StringName, meta: String)
signal objective_state_changed(id: String, state: StringName)          # active / complete / failed / optional
signal objectives_cleared
signal interact_changed(prompt: String, hold_seconds: float)           # "" hides the prompt
signal interact_progress(progress: float)                              # 0..1 hold progress
signal carry_changed(label: String, active: bool)                      # the carry banner
signal extraction_changed(progress: float, active: bool)
signal belt_changed(items: Array)                                      # {kind, count}
signal callout(text: String, tone: StringName)                         # neutral/danger/objective/system/intel
signal markers_changed(waypoints: Array, threats: Array)               # {position, kind, label}
signal zone_changed(code: String, sub: String)
signal hud_state_changed(state: StringName)                            # contained / unleashed / trance
signal mission_time_changed(seconds: float)
signal bandwidth_changed(used: int, capacity: int)                     # Neuromancer
signal tool_state_changed(slot: int, ready: bool)                       # 0 sight, 1 deck, 2 tablet
signal cloak_changed(exposure: float, cloaked: bool, marked: bool)     # Neuromancer's cloak state
signal quickhacks_changed(hacks: Array)                                # {id, name, cost, state, icon}
signal trace_changed(value: float, state: StringName)                  # clear / tracing / traced
signal target_changed(target: Dictionary)                              # {name, archetype, affiliation, range, abilities, logged, resist}
signal prompts_changed(prompts: Array)                                 # {key, label}
signal network_changed(data: Dictionary)                               # {network, cameras, cameras_max, recording, uplink}
signal vision_changed(mode: StringName, active: bool, charge: float, capacity: float)  # thermal / night / none
signal scan_changed(contacts: Array, radius: float, coherence: float)  # {name, archetype, distance, bearing, confidence, band, through_wall, in_cover, concealed}
signal scan_state_changed(ready: bool, cooldown_left: float, cooldown_max: float, cost: float)
signal hit_registered(kind: StringName)                                # &"hit" / &"kill"
signal damage_taken(direction: float, amount: float)
```

For world markers, `track_marker(node, kind, label)` is simpler than computing bearings: the HUD does
the compass maths from the player camera every frame. Neuromancer's lock-on uses `lock_target(node,
radius)`.

HUD → gameplay: `interact_prompt_clicked`, `waypoint_reached(id)`.

## The sheet's layout

`HudLayout.build(virtual_canvas, opts)` returns a `Rect2` for every cluster — zone, status, objective
log, compass, carry banner, vitals, belt, ammo, interact, extraction, subtitles, product mark — plus
`map_panel()` for the map and `rects()` for the suite. The virtual canvas is the viewport divided by
the UI scale, and the scale is capped so that canvas never falls below 1280×720
(`HudLayout.effective_scale`), which is the smallest sheet the table is designed for: MAXIMUM on a
720p screen therefore draws at the 720p sheet rather than piling the corners on top of each other.

Rules the table keeps, and the suite proves at 1920×1080 and 1280×720 across every UI scale:

- every cluster is inside the frame, including the open objective log and Neuromancer's overlay bands
  (the bandwidth strip, the scan readout, the quickhack column and the keycap prompts), which are in
  the same table as the rest;
- no two clusters intersect, with the zone block's measured width swept from 452 to 620 px and nine
  objectives in the log; only the map, which is a full-sheet overlay, is exempt;
- the bottom band is two side blocks with a corridor between them, and the centre column — subtitles,
  extraction, product mark — is fitted to that corridor and sits above the vitals, not under them;
- the compass keeps the screen's centre where the tape fits and moves into the free span between the
  zone block and the status panel where it does not.

## Objectives and the map

| Key | Action | What it does |
|---|---|---|
| `objective_log` (TAB / d-pad right) | `RunnerHud.toggle_objectives()` | Opens the full log in place. Collapsed it is one objective plus a count. |
| `facility_map` (M / right stick click) | `RunnerHud.toggle_map()` | Opens the facility map. `ESC` closes it before it reaches the pause menu. |

One owner per panel: `MissionLayer`'s `MissionHud` keeps only the checkpoint banner and the toast
queue, and the runner HUD draws the log, belt, carry banner, extraction hold and interact prompt from
the same director signals. Before that split the player was looking at two objective lists.

The log numbers objectives with two-digit indices and colours their state as the style guide's state
palette does (acid active, steel complete or optional, signal red failed). The map's data contract —
plan format, runtime snapshot, fog-of-war and the export tool — is
[docs/facility-map.md](../../docs/facility-map.md). Gameplay hands the map its world once per objective
change with `HudMap.set_world()`; the player marker is read from the bound runner's transform every
frame, so nothing duplicates the body.

## Runner skins

`ui/hud/skins/skin_<id>.tres` sets the optic accent, the frame construction (`optics_box` for
Killshot, `arched_lens` for Sentinel) and the resource mode. A skin with `resource_mode = bandwidth`
shows the cyber overlay: top network furniture, a segmented bandwidth bar with the trace state,
numbered quickhacks, the scan-target panel, keycap prompts and the lock-on wireframe.

## Screens and routing

`scripts/ui/screen_nav.gd` holds the routes. `Game` (the autoload) owns the runner and the mission
entry, so the character select pick reaches the mission and the intro cinematic through
`Game.selected`; it is also persisted in the settings profile for the next boot.

## Captures

`ui/capture/ui_capture.tscn` renders every screen and HUD state to 1920x1080 PNG:

```sh
godot --path game --resolution 1920x1080 res://ui/capture/ui_capture.tscn -- out=/abs/dir
godot --path game --resolution 1920x1080 res://ui/capture/ui_capture.tscn -- out=/abs/dir record=switch length=40
godot --path game --resolution 1920x1080 res://ui/capture/ui_capture.tscn -- out=/abs/dir maps
```

`maps` builds the campaign level once and writes the facility map on each deck (suit), the partially
explored sheet (suit and tablet), the bomb chamber on the tablet, the open objective log, and a frame
sequence of the map being opened and closed in play.

## Tests

`godot --headless --path game res://tests/hud_layout_test.tscn` — 8687 checks over the HUD's layout at
both supported resolutions and all five UI scales, plus the objective panel's behaviour and the fact
that the UI scale setting really drives the sheet.

`godot --headless --path game res://tests/facility_map_test.tscn` — 47 checks that the map is true to
the level: every named room and board, every deck, the marker against the runner's transform, a gated
door's clearance, and the reveal across a checkpoint.

`godot --headless --path game res://tests/ui_smoke_test.tscn` — walks the whole shell graph from
`ScreenNav.EDGES`, opens every screen, presses every settings widget, switches all three runners,
rebinds keyboard and pad, drives the HUD through its signals and fails if any file still titles the
game `DROP`. `tests/settings_restart_test.tscn` runs twice (`phase=write`, `phase=read`) to prove the
profile survives a real process restart. Both run inside `tests/run_smoke_tests.sh`.

The screen-by-screen table, the navigation map and the settings checklist are in
[docs/ui-shell.md](../../docs/ui-shell.md).
