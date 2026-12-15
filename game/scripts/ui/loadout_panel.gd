## Loadout panel: the runner's weapon slots, belt, colourway and stat profile in the shell language.
## Used compact in character select and full in the loadout screen and pause overlay. Weapon names
## come from the CharacterDefinition, so a new runner needs no UI change.
class_name LoadoutPanel
extends PanelContainer

const BELT_DEFAULT: Array[Dictionary] = [
	{"kind": "medkit", "count": 2, "label": "MEDKIT"},
	{"kind": "id_chip", "count": 1, "label": "ID CHIP"},
	{"kind": "collectible", "count": 0, "label": "ARTIFACT"},
	{"kind": "misc", "count": 0, "label": "SPARE"},
]

var definition: CharacterDefinition
var compact := false
var belt: Array[Dictionary] = BELT_DEFAULT.duplicate(true)
var _weapons_box: VBoxContainer
var _stats_box: VBoxContainer
var _swatch_box: HBoxContainer
var _attach_box: VBoxContainer
var _belt_row: Container
var _header: Label
var _weapons_title: Label
var _role: Label


func _init(is_compact := false) -> void:
	compact = is_compact
	add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.92), DropUi.LINE_BRIGHT, 1, 18, Vector4(22, 16, 22, 16)))
	_build()


func _build() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 8)
	add_child(column)

	_header = DropUi.mono_bold("LOADOUT  //  FIELD KIT", 12, DropUi.STEEL)
	column.add_child(_header)

	_role = DropUi.display("ASSAULT", 34, DropUi.BONE)
	column.add_child(_role)

	_rule(column)

	var weapons_title := DropUi.mono_bold("WEAPONS", 11, DropUi.STEEL)
	_weapons_title = weapons_title
	column.add_child(weapons_title)
	_weapons_box = VBoxContainer.new()
	_weapons_box.add_theme_constant_override(&"separation", 5)
	column.add_child(_weapons_box)

	_rule(column)
	column.add_child(DropUi.mono_bold("BELT", 11, DropUi.STEEL))
	if compact:
		# The compact panel sits in a 400 px rail on character select: two columns keep the chips
		# inside the card instead of pushing it off the right edge of the screen.
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override(&"h_separation", 6)
		grid.add_theme_constant_override(&"v_separation", 6)
		_belt_row = grid
	else:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 6)
		_belt_row = row
	column.add_child(_belt_row)

	# The compact panel is a summary: weapons and belt. The full profile belongs to the loadout screen,
	# which has the room for it, so the card never grows into the field-notes panel below it.
	if not compact:
		_rule(column)
		column.add_child(DropUi.mono_bold("PROFILE", 11, DropUi.STEEL))
	if not compact:
		_stats_box = VBoxContainer.new()
		_stats_box.add_theme_constant_override(&"separation", 6)
		column.add_child(_stats_box)

	if not compact:
		_rule(column)
		column.add_child(DropUi.mono_bold("ATTACHMENTS", 11, DropUi.STEEL))
		_attach_box = VBoxContainer.new()
		_attach_box.add_theme_constant_override(&"separation", 2)
		column.add_child(_attach_box)
	# The colourway is short enough to earn its place in the compact card too: three blocks carry a
	# runner's palette faster than any line of text.
	_rule(column)
	column.add_child(DropUi.mono_bold("COLOURWAY", 11, DropUi.STEEL))
	_swatch_box = HBoxContainer.new()
	_swatch_box.add_theme_constant_override(&"separation", 6)
	column.add_child(_swatch_box)


func _rule(parent: VBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Color(DropUi.LINE, 0.9)
	line.custom_minimum_size = Vector2(0, 1)
	parent.add_child(line)


func show_runner(source: CharacterDefinition) -> void:
	definition = source
	if definition == null or _weapons_box == null:
		return
	_role.text = definition.role
	_role.add_theme_color_override(&"font_color", definition.primary_color.lightened(0.45))
	_header.text = "LOADOUT  //  %s" % definition.designation
	if _weapons_title:
		_weapons_title.text = RosterMeta.kit_title(definition)

	for child in _weapons_box.get_children():
		child.queue_free()
	for i in definition.weapons.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		var code := DropUi.mono_bold("S%d" % (i + 1), 12, definition.accent_color)
		code.custom_minimum_size.x = 24.0
		row.add_child(code)
		var split := definition.weapons[i].split(" // ")
		var name_text := split[1] if split.size() > 1 else definition.weapons[i]
		var kind_text := split[0] if split.size() > 1 else "GEAR"
		if RosterMeta.is_netrunner(definition) and split.size() > 1:
			# A netrunner leads with the tool and qualifies it with what it does.
			var swap_text := name_text
			name_text = kind_text
			kind_text = swap_text
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override(&"separation", -3)
		stack.add_child(DropUi.display(name_text, 22 if not compact else 20, DropUi.BONE))
		stack.add_child(DropUi.mono(kind_text, 10, DropUi.STEEL))
		row.add_child(stack)
		_weapons_box.add_child(row)

	for child in _belt_row.get_children():
		child.queue_free()
	for slot in belt:
		var chip_holder := PanelContainer.new()
		var filled := int(slot.count) > 0
		var tint := DropUi.ACID if filled else DropUi.LINE_BRIGHT
		chip_holder.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.VOID, 0.7), Color(tint, 0.7), 1, 8, Vector4(8, 4, 8, 4)))
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override(&"separation", -2)
		stack.add_child(DropUi.mono_bold(String(slot.label), 10, DropUi.BONE if filled else DropUi.STEEL))
		stack.add_child(DropUi.mono("x%d" % int(slot.count), 11, DropUi.ACID if filled else DropUi.TEXT_OFF))
		chip_holder.add_child(stack)
		_belt_row.add_child(chip_holder)

	if _stats_box:
		for child in _stats_box.get_children():
			child.queue_free()
	if not compact:
		_stat("MOBILITY", definition.stat_mobility, definition.primary_color)
		_stat("ARMOUR", definition.stat_armor, definition.primary_color)
		_stat("RANGE", definition.stat_range, definition.primary_color)

	if _attach_box:
		for child in _attach_box.get_children():
			child.queue_free()
		for line in RosterMeta.attachments(definition):
			_attach_box.add_child(DropUi.mono(String(line), 11, DropUi.STEEL))

	if _swatch_box:
		for child in _swatch_box.get_children():
			child.queue_free()
		for color: Color in [definition.primary_color, definition.secondary_color, definition.accent_color]:
			var block := ColorRect.new()
			block.color = color
			block.custom_minimum_size = Vector2(52, 10)
			_swatch_box.add_child(block)


func _stat(label: String, value: float, tint: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var name_label := DropUi.mono(label, 11, DropUi.STEEL)
	name_label.custom_minimum_size.x = 86.0
	row.add_child(name_label)
	var bar := ProgressBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	DropUi.apply_bar(bar, tint.lightened(0.2), 7)
	bar.value = value * 100.0
	row.add_child(bar)
	var number := DropUi.mono_bold("%02d" % int(round(value * 100.0)), 11, DropUi.BONE)
	number.custom_minimum_size.x = 26.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	_stats_box.add_child(row)
