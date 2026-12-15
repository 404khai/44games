## Mission HUD: the objective log, the med belt, the carry state, the extraction hold and the state
## banner, in the SECTOR 44 interface language (chamfered panels, mono microtext, acid signal colour).
class_name MissionHud
extends Control

const ACID := Color("#c8ff1e")
const RED := Color("#ff2a3d")
const ORANGE := Color("#ff6a1a")
const STEEL := Color("#8e9499")
const BONE := Color("#e6e8e3")
const DIM := Color("#5b6167")
const MAGENTA := Color("#ff1e9e")
const CYAN := Color("#22e0d6")
const TONE_COLORS := {&"accepted": ACID, &"denied": RED, &"alarm": ORANGE, &"info": STEEL}
const TOAST_LINES := 4
const TITLE_FONT := preload("res://assets/ui/fonts/SairaExtraCondensed-SemiBold.ttf")

var director: MissionDirector

@onready var _list: VBoxContainer = %List
@onready var _count: Label = %Count
@onready var _slots: HBoxContainer = %Slots
@onready var _belt_count: Label = %BeltCount
@onready var _data: Label = %Data
@onready var _carry: PanelContainer = %Carry
@onready var _carry_title: Label = %CarryTitle
@onready var _carry_state: Label = %CarryState
@onready var _extraction: VBoxContainer = %Extraction
@onready var _extract_label: Label = %ExtractLabel
@onready var _extract_bar: ProgressBar = %ExtractBar
@onready var _banner: Label = %Banner
@onready var _toast: VBoxContainer = %Toast
@onready var _prompt: Label = %Prompt


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# One owner per panel: the runner HUD (RunnerHud) draws the objective log, the belt, the carry
	# banner, the extraction hold and the interact prompt from the same director signals, in the
	# style guide's HUD language. This layer keeps only what is mission-specific — the checkpoint
	# banner, the toast queue and the key hint — so a player never sees two objective lists.
	for node: CanvasItem in [get_node_or_null(^"Objectives"), get_node_or_null(^"Belt"),
			get_node_or_null(^"Carry"), get_node_or_null(^"Extraction"),
			get_node_or_null(^"Prompt"), get_node_or_null(^"Hint")]:
		if node:
			node.visible = false
	_banner.modulate = Color(1, 1, 1, 0)
	_prompt.text = ""
	_extraction.visible = false
	_carry.visible = false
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
	director.objective_changed.connect(_on_objective_changed)
	director.objective_progress.connect(func(_id: StringName, _c: int, _r: int) -> void:
		_refresh_objectives())
	director.belt_changed.connect(_refresh_belt)
	director.carrying_changed.connect(_on_carrying_changed)
	director.message_posted.connect(_on_message)
	director.prompt_changed.connect(set_prompt)
	director.mission_started.connect(_refresh_all)
	director.checkpoint_saved.connect(_on_checkpoint)
	director.extraction_changed.connect(set_extraction)
	_refresh_all()


func _try_bind() -> void:
	var found := MissionDirector.find(self)
	if found and found.is_node_ready():
		bind(found)


func _refresh_all() -> void:
	_refresh_objectives()
	_refresh_belt()
	_refresh_carry()


func _on_objective_changed(_id: StringName, _state: int) -> void:
	_refresh_objectives()
	_refresh_belt()
	_refresh_carry()


func _on_carrying_changed(_carrying: bool) -> void:
	_refresh_carry()
	_refresh_belt()


func _on_checkpoint(tag: StringName) -> void:
	_push_toast("CHECKPOINT  %s" % String(tag).to_upper(), &"info")


# --- Objectives ---------------------------------------------------------------

func _refresh_objectives() -> void:
	for child in _list.get_children():
		child.queue_free()
	if director == null or director.mission == null:
		return
	var focus := director.state.focus_objective()
	for one in director.mission.objectives:
		var state := director.state.state_of(one.id)
		if one.optional and state == MissionState.State.LOCKED:
			continue
		_list.add_child(_objective_row(one, state, one == focus))
	_count.text = "COMPLETED %02d / %02d" % [director.state.completed_required(),
			director.state.total_required()]


func _objective_row(one: ObjectiveDefinition, state: int, is_focus: bool) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override(&"separation", 1)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 8)
	var color := _state_color(state)
	var index := _make_label("%02d" % (director.mission.index_of(one.id) + 1), &"Micro", DIM)
	index.custom_minimum_size = Vector2(28.0, 0.0)
	var glyph := _make_label(_glyph(state), &"Micro", color)
	glyph.custom_minimum_size = Vector2(30.0, 0.0)
	var title := Label.new()
	title.text = one.title
	title.add_theme_font_override(&"font", TITLE_FONT)
	title.add_theme_font_size_override(&"font_size", 23)
	title.add_theme_color_override(&"font_color", color)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(index)
	head.add_child(glyph)
	head.add_child(title)
	if one.optional:
		head.add_child(_make_label("OPT", &"MicroAccent", ACID))
	row.add_child(head)
	if state == MissionState.State.ACTIVE and is_focus and one.detail != "":
		var detail := _indent(_make_label(one.detail, &"Micro", STEEL))
		row.add_child(detail)
	if state == MissionState.State.FAILED and one.retry_hint != "":
		row.add_child(_indent(_make_label("RETRY  //  %s" % one.retry_hint, &"Micro", RED)))
	return row


func _indent(label: Label) -> Control:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 66)
	margin.add_child(label)
	return margin


func _glyph(state: int) -> String:
	match state:
		MissionState.State.ACTIVE:
			return "//"
		MissionState.State.COMPLETE:
			return "[x]"
		MissionState.State.FAILED:
			return "!!"
		_:
			return "[ ]"


func _state_color(state: int) -> Color:
	match state:
		MissionState.State.ACTIVE:
			return ACID
		MissionState.State.COMPLETE:
			return STEEL
		MissionState.State.FAILED:
			return RED
		_:
			return DIM


# --- Belt, carry, extraction --------------------------------------------------

func _refresh_belt() -> void:
	if director == null:
		return
	var belt := director.belt
	for child in _slots.get_children():
		child.queue_free()
	for i in belt.medkit_cap:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(64.0, 30.0)
		slot.add_theme_stylebox_override(&"panel", _slot_box(i < belt.medkits))
		var label := _make_label("+", &"Micro", ACID if i < belt.medkits else DIM)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_child(label)
		_slots.add_child(slot)
	_belt_count.text = "%02d / %02d" % [belt.medkits, belt.medkit_cap]
	var total: int = maxi(belt.shard_catalog.size(), 4)
	_data.text = "DATA %02d / %02d" % [belt.shards.size(), total]
	_data.add_theme_color_override(&"font_color", ACID if belt.shards.size() > 0 else STEEL)


func _slot_box(filled: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(ACID, 0.18) if filled else Color("#111316")
	box.border_color = ACID if filled else Color("#2a2e33")
	box.set_border_width_all(1)
	box.corner_radius_top_right = 10
	box.corner_radius_bottom_left = 10
	box.corner_detail = 1
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	return box


func _refresh_carry() -> void:
	if director == null:
		return
	var carrying := director.is_carrying()
	_carry.visible = carrying
	if not carrying:
		return
	_carry_title.text = "CARRYING  //  %s" % director.carry_profile.display_name
	if director.blocks_weapon_use():
		_carry_state.text = "BOTH HANDS  -  SPRINT BURNED  -  WEAPON SAFE"
	else:
		_carry_state.text = "BACK SLUNG  -  SIDEARM LIVE"


func set_extraction(progress: float, remaining: float) -> void:
	var show := progress > 0.001
	_extraction.visible = show
	if not show:
		return
	_extract_label.text = "EXTRACTION  //  HOLD %.1f S" % remaining
	_extract_bar.value = progress * 100.0


func set_prompt(text: String) -> void:
	_prompt.text = ("[E]  " + text) if text != "" else ""


# --- Messages -----------------------------------------------------------------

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
	return label
