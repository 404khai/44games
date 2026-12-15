## Autoload "Game": the selected runner and scene flow between menu and levels.
extends Node

const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const CHARACTER_SELECT := "res://scenes/ui/character_select.tscn"
const FIRST_LEVEL := "res://scenes/levels/graybox.tscn"
const INTRO_SCENE := "res://scenes/cinematic/intro_cinematic.tscn"

var characters: Array[CharacterDefinition] = [
	preload("res://characters/killshot.tres"),
	preload("res://characters/sentinel.tres"),
	preload("res://characters/neuromancer.tres"),
]
var selected: CharacterDefinition = characters[0]

## How far the opening sequence has run (IntroCinematic.Beat: 0 intake, 1 pan, 2 drop, 3 landed),
## so a quit mid-sequence resumes at the beat it stopped on instead of replaying from the bay.
var intro_progress := 0
## Where the drop put the runner down. The level that follows spawns the player here.
var spawn_transform := Transform3D.IDENTITY
var spawn_set := false


func select_character(id: StringName) -> void:
	for definition in characters:
		if definition.id == id:
			selected = definition
			return
	push_warning("Unknown character id: %s" % id)


## Play starts the opening sequence; the graybox range stays available for development.
func play() -> void:
	_change_scene(INTRO_SCENE)


func play_graybox() -> void:
	_change_scene(FIRST_LEVEL)


func set_spawn(transform: Transform3D) -> void:
	spawn_transform = transform
	spawn_set = true


func reset_intro() -> void:
	intro_progress = 0
	spawn_set = false


func open_character_select() -> void:
	_change_scene(CHARACTER_SELECT)


func open_main_menu() -> void:
	_change_scene(MAIN_MENU)


func _change_scene(path: String) -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(path)
