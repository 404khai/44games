## The completion screen: mission stats in the guide's display type.
class_name MissionCompleteScreen
extends Control

const ACID := Color("#c8ff1e")
const STEEL := Color("#8e9499")
const BONE := Color("#e6e8e3")

var director: MissionDirector

@onready var _kicker: Label = %Kicker
@onready var _title: Label = %Title
@onready var _stats: GridContainer = %Stats
@onready var _tagline: Label = %Tagline
@onready var _redeploy: Button = %Redeploy
@onready var _shell: Button = %Shell


func _ready() -> void:
	visible = false
	_redeploy.pressed.connect(_on_redeploy)
	_shell.pressed.connect(_on_shell)
	call_deferred(&"_bind")


func _bind() -> void:
	var found := MissionDirector.find(self)
	if found == null:
		return
	director = found
	if not director.mission_finished.is_connected(show_stats):
		director.mission_finished.connect(show_stats)


func show_stats(stats: Dictionary) -> void:
	for child in _stats.get_children():
		child.queue_free()
	if director and director.mission:
		_kicker.text = "// %s   -   EXTRACTION CONFIRMED" % director.mission.codename
		_title.text = "MISSION COMPLETE"
		_tagline.text = "the manta banks over the marsh. %s goes quiet behind you." % director.mission.title.to_lower()
	var seconds := float(stats.get("time", 0.0))
	_add("TIME", "%02d:%04.1f" % [int(seconds) / 60, fmod(seconds, 60.0)])
	_add("TAKEDOWNS", "%02d" % int(stats.get("takedowns", 0)))
	_add("MED KITS USED", "%02d" % int(stats.get("medkits_used", 0)))
	_add("DATA SHARDS", "%02d / %02d" % [int(stats.get("shards", 0)), int(stats.get("shard_total", 0))])
	_add("DAMAGE TAKEN", "%04.0f" % float(stats.get("damage_taken", 0.0)))
	_add("SHELL LOSSES", "%02d" % int(stats.get("deaths", 0)))
	_add("SIDE OBJECTIVES", "%02d / %02d" % [int(stats.get("optional_done", 0)),
			int(stats.get("optional_total", 0))])
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_redeploy.grab_focus()


func _add(key: String, value: String) -> void:
	var name_label := Label.new()
	name_label.text = key
	name_label.theme_type_variation = &"Micro"
	name_label.add_theme_color_override(&"font_color", STEEL)
	_stats.add_child(name_label)
	var value_label := Label.new()
	value_label.text = value
	value_label.add_theme_font_override(&"font", preload("res://assets/ui/fonts/SairaExtraCondensed-SemiBold.ttf"))
	value_label.add_theme_font_size_override(&"font_size", 40)
	value_label.add_theme_color_override(&"font_color", BONE)
	_stats.add_child(value_label)


func _on_redeploy() -> void:
	visible = false
	if director:
		director.restart()


func _on_shell() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
