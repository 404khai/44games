## Graybox HUD in the DROP UI language: chamfered dark panels, mono microtext, acid signal colour.
## Bind it to a ThirdPersonCharacter with bind_player().
class_name RunnerHud
extends Control

const TICKER_LINES := 5

var player: ThirdPersonCharacter
var _ticker: PackedStringArray = []

@onready var _crosshair: Control = %Crosshair
@onready var _runner_name: Label = %RunnerName
@onready var _runner_chip: PanelContainer = %RunnerChip
@onready var _health: ProgressBar = %Health
@onready var _shield: ProgressBar = %Shield
@onready var _weapon: Label = %Weapon
@onready var _ammo: Label = %Ammo
@onready var _state: Label = %State
@onready var _lighting: Label = %Lighting
@onready var _ticker_label: Label = %Ticker
@onready var _speed: Label = %Speed
@onready var _gait: Label = %Gait
@onready var _stamina: ProgressBar = %Stamina
@onready var _thruster: Label = %Thruster
@onready var _zone: Label = $TopLeft/Zone


func bind_player(target: ThirdPersonCharacter) -> void:
	player = target
	player.action_triggered.connect(_on_action)
	player.thruster_fired.connect(_on_thruster)
	player.stamina_changed.connect(_on_stamina)
	_stamina.max_value = player.stamina_max
	var definition := player.definition
	if definition:
		_runner_name.text = definition.display_name
		var chip := _runner_chip.get_theme_stylebox(&"panel").duplicate() as StyleBoxFlat
		chip.bg_color = definition.primary_color
		chip.border_color = definition.primary_color
		_runner_chip.add_theme_stylebox_override(&"panel", chip)
		_weapon.text = definition.weapons[definition.weapons.size() - 1] if definition.weapons.size() > 0 else "UNARMED"


## The top-left line naming where the runner is. Levels set it on spawn.
func set_zone(text: String) -> void:
	_zone.text = "// DROP  -  %s" % text.to_upper()


func set_lighting_name(preset_name: String) -> void:
	_lighting.text = "LIGHTING  %s  [F2]" % preset_name.to_upper()


func _process(_delta: float) -> void:
	if player == null:
		return
	var speed := player.get_horizontal_speed()
	_crosshair.spread = clampf(speed / maxf(player.sprint_speed, 0.1), 0.0, 1.0)
	_crosshair.aiming = player.is_aiming
	var flags := PackedStringArray()
	if player.walk_mode:
		flags.append("WALK-LOCK")
	if player.is_crouching:
		flags.append("CROUCH")
	if player.is_aiming:
		flags.append("ADS")
	_state.text = "%s  %4.1f M/S  %s" % [String(player.state).to_upper(), speed, " ".join(flags)]
	_speed.text = "%4.1f" % speed
	_gait.text = _gait_label()
	_stamina.value = player.stamina
	_thruster.text = "THRUST  %s  %s" % ["[#]" if player.thruster_charges > 0 else "[ ]",
			"BURN" if player.thruster_exhaust > 0.0 else ""]


## The gait the runner is actually in, in the HUD's voice.
func _gait_label() -> String:
	if player.state == &"slide":
		return "SLIDE"
	if player.is_sprinting:
		return "SPRINT"
	if player.is_crouching:
		return "CROUCH"
	if player.get_horizontal_speed() > player.walk_speed + 0.2:
		return "RUN"
	if player.get_horizontal_speed() > 0.2:
		return "WALK"
	return "IDLE"


func _on_thruster(_tier: int, _charges_left: int) -> void:
	_ticker.append("> THRUSTER BURST")
	if _ticker.size() > TICKER_LINES:
		_ticker = _ticker.slice(_ticker.size() - TICKER_LINES)
	_ticker_label.text = "\n".join(_ticker)


func _on_stamina(value: float, maximum: float) -> void:
	_stamina.max_value = maximum
	_stamina.value = value


func _on_action(action: StringName) -> void:
	_ticker.append("> %s" % String(action).to_upper().replace("_", " "))
	if _ticker.size() > TICKER_LINES:
		_ticker = _ticker.slice(_ticker.size() - TICKER_LINES)
	_ticker_label.text = "\n".join(_ticker)
	if action == &"fire" and _ammo.text != "":
		var parts := _ammo.text.split(" / ")
		if parts.size() == 2:
			_ammo.text = "%02d / %s" % [maxi(parts[0].to_int() - 1, 0), parts[1]]
	elif action == &"reload":
		_ammo.text = "30 / 120"
	elif action == &"heal":
		_health.value = minf(_health.value + 25.0, _health.max_value)
