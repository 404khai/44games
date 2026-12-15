## Scene routes for the shell. Game (the autoload) owns the runner and the mission entry point; the
## UI owns everything between them, including which screen a sub-screen returns to.
class_name ScreenNav
extends RefCounted

const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const CHARACTER_SELECT := "res://scenes/ui/character_select.tscn"
const BRIEFING := "res://scenes/ui/mission_briefing.tscn"
const SETTINGS := "res://scenes/ui/settings_screen.tscn"
const LOADOUT := "res://scenes/ui/loadout_screen.tscn"
const RESULTS := "res://scenes/ui/mission_results.tscn"
const MISSION := "res://scenes/levels/graybox.tscn"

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
		"mission": "DROP-01",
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
