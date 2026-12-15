## Autoload "Game": the selected runner and scene flow between menu and levels.
extends Node

const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const CHARACTER_SELECT := "res://scenes/ui/character_select.tscn"
const FIRST_LEVEL := "res://scenes/levels/graybox.tscn"

var characters: Array[CharacterDefinition] = [
	preload("res://characters/killshot.tres"),
	preload("res://characters/sentinel.tres"),
]
var selected: CharacterDefinition = characters[0]


func select_character(id: StringName) -> void:
	for definition in characters:
		if definition.id == id:
			selected = definition
			return
	push_warning("Unknown character id: %s" % id)


func play() -> void:
	_change_scene(FIRST_LEVEL)


func open_character_select() -> void:
	_change_scene(CHARACTER_SELECT)


func open_main_menu() -> void:
	_change_scene(MAIN_MENU)


func _change_scene(path: String) -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(path)
