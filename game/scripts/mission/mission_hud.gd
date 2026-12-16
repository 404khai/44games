## The mission's own messages over the runner HUD: the checkpoint/event banner with its RGB-split
## glitch, and the toast queue down the right edge.
##
## It deliberately owns no panel that the runner HUD (`RunnerHud`) already draws. It used to carry a
## second objective log, belt, carry banner, extraction bar and interact prompt fed by the same
## director signals, which is why a player saw two objective lists: the duplicate carry banner landed
## on the HUD's compass and the duplicate extraction bar on its carry banner. One owner per panel —
## `hud.gd` for the interface, this class for the messages.
class_name MissionHud
extends Control

const ACID := Color("#c8ff1e")
const RED := Color("#ff2a3d")
const ORANGE := Color("#ff6a1a")
const STEEL := Color("#8e9499")
const BONE := Color("#e6e8e3")
const MAGENTA := Color("#ff1e9e")
const CYAN := Color("#22e0d6")
const TONE_COLORS := {&"accepted": ACID, &"denied": RED, &"alarm": ORANGE, &"info": STEEL}
const TOAST_LINES := 4

var director: MissionDirector
var pointer: ObjectivePointer

@onready var _banner: Label = %Banner
@onready var _toast: VBoxContainer = %Toast


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The frame-edge objective chevron: the waypoint is in the world, and this is what says which
	# way to turn when it is out of frame (a landing in the dark is exactly that case).
	pointer = ObjectivePointer.new()
	pointer.name = "ObjectivePointer"
	add_child(pointer)
	_banner.modulate = Color(1, 1, 1, 0)
	_try_bind()


func _process(_delta: float) -> void:
	if director == null:
		_try_bind()


func bind(target: MissionDirector) -> void:
	if director == target:
		return
	director = target
	if director == null:
		return
	director.message_posted.connect(_on_message)
	director.checkpoint_saved.connect(_on_checkpoint)


func _try_bind() -> void:
	var found := MissionDirector.find(self)
	if found and found.is_node_ready():
		bind(found)


func _on_checkpoint(tag: StringName) -> void:
	_push_toast("CHECKPOINT  %s" % String(tag).to_upper(), &"info")


func _on_message(text: String, tone: StringName) -> void:
	_push_toast(text, tone)
	_show_banner(text, tone)


func _show_banner(text: String, tone: StringName) -> void:
	var color: Color = TONE_COLORS.get(tone, BONE)
	_banner.text = text
	_banner.add_theme_color_override(&"font_color", color)
	_banner.modulate = Color(1, 1, 1, 1)
	_glitch_banner(text)
	var tween := create_tween()
	tween.tween_interval(2.8)
	tween.tween_property(_banner, ^"modulate", Color(1, 1, 1, 0.35), 0.5)


## The guide's 140 ms RGB split, on state changes only.
func _glitch_banner(text: String) -> void:
	var parent := _banner.get_parent()
	if parent == null:
		return
	for pair in [[MAGENTA, -13.0], [CYAN, 13.0]]:
		var ghost := _banner.duplicate() as Label
		ghost.unique_name_in_owner = false
		ghost.name = "BannerGhost"
		ghost.text = text
		ghost.add_theme_color_override(&"font_color", pair[0])
		parent.add_child(ghost)
		ghost.offset_left += pair[1]
		ghost.offset_right += pair[1]
		var tween := create_tween()
		tween.tween_property(ghost, ^"modulate", Color(1, 1, 1, 0), 0.14)
		tween.tween_callback(ghost.queue_free)


func _push_toast(text: String, tone: StringName) -> void:
	var color: Color = TONE_COLORS.get(tone, BONE)
	var line := _make_label(text, &"Micro", color)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_toast.add_child(line)
	while _toast.get_child_count() > TOAST_LINES:
		var oldest := _toast.get_child(0)
		_toast.remove_child(oldest)
		oldest.queue_free()


func _make_label(text: String, variation: StringName, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	if variation != &"":
		label.theme_type_variation = variation
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
