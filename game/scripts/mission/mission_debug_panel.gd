## Test bench for the mission chain: jump any objective to any state, grant items and clearance.
## F3 toggles it. It only talks to the director's debug API, so nothing here can ship in a build.
class_name MissionDebugPanel
extends Control

const STATES := [
	{"label": "L", "state": MissionState.State.LOCKED},
	{"label": "A", "state": MissionState.State.ACTIVE},
	{"label": "C", "state": MissionState.State.COMPLETE},
	{"label": "F", "state": MissionState.State.FAILED},
]

const ARCHETYPES := [
	"res://combat/archetypes/scout.tres",
	"res://combat/archetypes/gunner.tres",
	"res://combat/archetypes/marksman.tres",
	"res://combat/archetypes/id_officer.tres",
]

var director: MissionDirector

var _ammo_label: Label

@onready var _rows: VBoxContainer = %Rows


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if director == null:
		var found := MissionDirector.find(self)
		if found and found.is_node_ready():
			director = found
	if visible and is_instance_valid(_ammo_label):
		_ammo_label.text = _ammo_text()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"mission_debug"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if director == null:
		return
	_rebuild()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _rebuild() -> void:
	for child in _rows.get_children():
		if child != _header():
			child.queue_free()
	_rows.add_child(_spacer())
	_rows.add_child(_section("AMMO ECONOMY"))
	_ammo_label = Label.new()
	_ammo_label.theme_type_variation = &"Micro"
	_ammo_label.add_theme_color_override(&"font_color", Color("#c8ff1e"))
	_ammo_label.text = _ammo_text()
	_rows.add_child(_ammo_label)
	_rows.add_child(_spacer())
	_rows.add_child(_section("OBJECTIVES  -  SET STATE"))
	for one in director.mission.objectives:
		_rows.add_child(_objective_row(one))
	_rows.add_child(_spacer())
	_rows.add_child(_section("ITEMS AND ACCESS"))
	_rows.add_child(_action_row([
		_action("+MED KITS", func() -> void: director.grant_items(3)),
		_action("+CHIP", func() -> void: _grant_chip()),
		_action("T3 CLEARANCE", func() -> void: director.force_clearance(3)),
	]))
	_rows.add_child(_action_row([
		_action("TAKEDOWN", func() -> void: director.register_takedown()),
		_action("DAMAGE 25", func() -> void: director.damage_player(25.0)),
		_action("DIE", func() -> void: director.damage_player(500.0)),
	]))
	_rows.add_child(_spacer())
	_rows.add_child(_section("CHECKPOINT"))
	_rows.add_child(_action_row([
		_action("SAVE CP", func() -> void: _save()),
		_action("LOAD CP", func() -> void: director.load_checkpoint()),
		_action("COMPLETE ALL", func() -> void: director.debug_complete_all()),
	]))
	_rows.add_child(_action_row([
		_action("RESTART", func() -> void: director.restart()),
		_action("CLEAR SAVE", func() -> void: MissionSave.clear_progress()),
		_action("TELEPORT NEXT", func() -> void: _teleport_focus()),
	]))


## The gunner's whole economy on one line per reserve: what is loaded, the pouch, the pouch's cap,
## and what is still lying about to be picked up.
func _ammo_text() -> String:
	if director == null:
		return "NO DIRECTOR"
	var snapshot := director.ammo_snapshot()
	var lines := PackedStringArray()
	for entry in snapshot.get(&"types", []):
		lines.append("%s  %02d + %03d/%03d" % [entry[&"name"], entry[&"loaded"], entry[&"reserve"],
				entry[&"cap"]])
	if lines.is_empty():
		lines.append("NO AMMUNITION RESERVE")
	lines.append("DROPS %d  PLACED %d" % [snapshot.get(&"drops", 0), snapshot.get(&"placed", 0)])
	lines.append(_drop_rates())
	return "\n".join(lines)


## The drop table itself, read from the archetypes so the readout cannot drift from the game.
func _drop_rates() -> String:
	var parts := PackedStringArray()
	for path in ARCHETYPES:
		var archetype := load(path) as EnemyArchetype
		if archetype == null or archetype.ammo_drop_type == &"":
			continue
		parts.append("%s %d%%/%d" % [String(archetype.id).to_upper(),
				roundi(archetype.ammo_drop_chance * 100.0), archetype.ammo_drop_rounds])
	return "DROP  " + "  ".join(parts)


func _objective_row(one: ObjectiveDefinition) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	var state := director.state.state_of(one.id)
	var title := Label.new()
	title.text = "%02d %s" % [director.mission.index_of(one.id) + 1, one.title]
	title.theme_type_variation = &"Micro"
	title.add_theme_color_override(&"font_color", Color("#e6e8e3") if state == MissionState.State.COMPLETE
			else Color("#8e9499"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	row.add_child(title)
	for entry in STATES:
		var button := _small(str(entry.label))
		button.pressed.connect(func() -> void: director.debug_force_objective(one.id, entry.state))
		row.add_child(button)
	return row


func _action_row(buttons: Array) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	for button in buttons:
		var node := button as Button
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(node)
	return row


func _action(text: String, callable: Callable) -> Button:
	var button := _small(text)
	button.pressed.connect(callable)
	return button


func _small(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override(&"font_size", 14)
	button.custom_minimum_size = Vector2(56.0, 28.0)
	return button


func _section(text: String) -> Control:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"MicroAccent"
	return label


func _spacer() -> Control:
	var control := Control.new()
	control.custom_minimum_size = Vector2(0.0, 6.0)
	return control


func _header() -> Node:
	return _rows.get_node_or_null(^"Header")


func _grant_chip() -> void:
	director.belt.add_item(BeltInventory.ITEM_CHIP)
	director.report(&"retrieve_chip")
	director.belt_changed.emit()


func _save() -> void:
	director.save_checkpoint(director.checkpoint_tag if director.checkpoint_tag != &""
			else &"debug", director.player.global_transform if director.player else Transform3D.IDENTITY,
			"CHECKPOINT // DEBUG")


func _teleport_focus() -> void:
	var focus := director.state.focus_objective()
	if focus == null or director.player == null:
		return
	for node in get_tree().get_nodes_in_group(&"objective_marker"):
		var marker := node as MissionMarker
		if marker and marker.objective_id == focus.id:
			director.player.global_position = marker.global_position + Vector3(0.0, 0.2, 1.6)
			director.player.reset_physics_interpolation()
			return
