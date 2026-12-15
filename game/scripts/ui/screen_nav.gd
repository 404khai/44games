## Scene routes for the SECTOR 44 shell, and the one table that states how they connect.
## Game (the autoload) owns the runner and the mission entry point; the UI owns everything between
## them, including which screen a sub-screen returns to.
class_name ScreenNav
extends RefCounted

const BOOT := "res://scenes/ui/boot_screen.tscn"
const FIRST_BOOT := "res://scenes/ui/first_boot.tscn"
const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const CHARACTER_SELECT := "res://scenes/ui/character_select.tscn"
const BRIEFING := "res://scenes/ui/mission_briefing.tscn"
const SETTINGS := "res://scenes/ui/settings_screen.tscn"
const CONTROLS := "res://scenes/ui/controls_help.tscn"
const CREDITS := "res://scenes/ui/credits.tscn"
const LOADOUT := "res://scenes/ui/loadout_screen.tscn"
const RESULTS := "res://scenes/ui/mission_results.tscn"
const MISSION := "res://scenes/levels/graybox.tscn"

## Every screen the shell owns, by route id, with the screen it exits to. The smoke suite walks this
## graph; docs/ui-shell.md draws it. `MISSION` is the only route that leaves the shell.
const ROUTES: Dictionary = {
	"boot": {"path": BOOT, "back": "", "title": "BOOT"},
	"first_boot": {"path": FIRST_BOOT, "back": MAIN_MENU, "title": "FIRST BOOT SETUP"},
	"main_menu": {"path": MAIN_MENU, "back": "", "title": "MAIN MENU"},
	"character_select": {"path": CHARACTER_SELECT, "back": MAIN_MENU, "title": "CHARACTER SELECT"},
	"briefing": {"path": BRIEFING, "back": MAIN_MENU, "title": "MISSION BRIEFING"},
	"loadout": {"path": LOADOUT, "back": MAIN_MENU, "title": "LOADOUT"},
	"settings": {"path": SETTINGS, "back": MAIN_MENU, "title": "SETTINGS"},
	"controls": {"path": CONTROLS, "back": MAIN_MENU, "title": "CONTROLS"},
	"credits": {"path": CREDITS, "back": MAIN_MENU, "title": "CREDITS"},
	"results": {"path": RESULTS, "back": MAIN_MENU, "title": "MISSION RESULTS"},
}

## Directed edges of the shell, for the navigation map and the smoke suite. Each entry is
## `from -> [to...]`; a key that appears as a target is reachable.
const EDGES: Dictionary = {
	"boot": ["main_menu", "first_boot"],
	"first_boot": ["main_menu"],
	"main_menu": ["character_select", "briefing", "loadout", "settings", "controls", "credits"],
	"character_select": ["briefing", "main_menu"],
	"briefing": ["character_select", "main_menu", "mission"],
	"mission": ["results"],
	"results": ["briefing", "main_menu"],
	"loadout": ["character_select", "main_menu"],
	"settings": ["main_menu"],
	"controls": ["settings", "main_menu"],
	"credits": ["main_menu"],
}

## Where a screens-panel Back button goes. Set before opening a sub-screen.
static var return_path := MAIN_MENU
## Last mission result payload, read by the results screen. Gameplay can fill it; the UI seeds a
## sample so the screen is reachable before combat exists.
static var last_result: Dictionary = {}


static func go(path: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree_safe().paused = false
	get_tree_safe().change_scene_to_file(path)


static func back() -> void:
	go(return_path)


static func open_from(from_path: String, target: String) -> void:
	return_path = from_path
	go(target)


static func sample_result() -> Dictionary:
	if not last_result.is_empty():
		return last_result
	return {
		"mission": "OPERATION DROP-01",
		"outcome": "extraction complete",
		"time": 842.0,
		"objectives": [5, 5],
		"hostiles": 11,
		"accuracy": 0.63,
		"headshots": 4,
		"collectibles": [3, 5],
		"medkits": [2, 3],
		"damage": 74,
		"rank": "A",
	}


## change_scene_to_file needs a tree; static helpers cannot touch it directly. The executing scene
## passes itself in the uses that matter, and this fallback finds the active scene tree.
static func get_tree_safe() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
