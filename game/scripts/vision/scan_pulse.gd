## The scan pulse: the suit's one active sensor.
##
## Tap the key and the suit fires a radar-class pulse out of the runner's chest. The wave is visible
## as it travels — a shell and a deck ring expanding to the stated radius — and it does not stop at
## walls, because that is the whole point of it: everything inside the radius is resolved, outlined
## through the geometry it is hiding behind, and listed on the HUD's scan panel with its archetype
## and range for a few seconds.
##
## Three things keep it from being free or from breaking stealth (docs/vision-modes.md §4):
##   * it costs the suit's cell and has a cooldown, and both are stated on the HUD;
##   * a contact behind cover or standing in vegetation resolves dimmer (a WARDEN in a shrub is a
##     faint cage, not a firm one), read from the same concealment the AI's perception uses;
##   * a pulse is an emission, so every WARDEN inside it hears it. Gunfire gets you shot; a pulse gets
##     you hunted, which is a fair trade for knowing where the room is.
##
## All three runners carry it as suit technology. The Neuromancer's deck runs it stronger: a wider
## radius, a shorter cooldown, a cheaper charge, and faint contacts resolve firm.
class_name ScanPulse
extends Node3D

## Emitted when a pulse resolves: `contacts` as in `contacts_for()`, `radius` metres, `coherence`
## 1.0 at emission falling to 0 as the picture decays.
signal scan_changed(contacts: Array, radius: float, coherence: float)
signal pulse_sent(radius: float, cost: float)
signal refused(reason: StringName)
## 0..1 while a wave is travelling, -1 when idle. The HUD's scan ring reads this.
signal wave_progress(progress: float)

const SHELL_SHADER := preload("res://resources/vision/vision_pulse_shell.gdshader")
const RING_SHADER := preload("res://resources/vision/vision_pulse_ring.gdshader")

@export var radius := 18.0
@export var cooldown := 10.0
@export var cost := 25.0
## Seconds for the wave to reach the rim.
@export var travel_seconds := 0.7
## How long the resolved contacts stay on the panel and their cages in the world.
@export var hold_seconds := 4.0
## A pulse is an emission: this multiplies the radius to get the radius every WARDEN inside hears it.
@export var emission_radius := 1.45

var player: Node3D
var power: VisionPower
var cooldown_left := 0.0
var last_contacts: Array = []
var last_radius := 0.0
var last_bearing := 0.0

var _resolve_faint := false
var _shell: MeshInstance3D
var _shell_material: ShaderMaterial
var _ring: MeshInstance3D
var _ring_material: ShaderMaterial
var _wave := -1.0
var _hold := 0.0
var _emit_left := 0.0
var _outlines: Array[ScanOutline] = []


func _ready() -> void:
	_shell_material = ShaderMaterial.new()
	_shell_material.shader = SHELL_SHADER
	_ring_material = ShaderMaterial.new()
	_ring_material.shader = RING_SHADER
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	_shell = _wave_mesh("PulseShell", sphere, _shell_material)
	var card := PlaneMesh.new()
	card.size = Vector2(2.0, 2.0)
	_ring = _wave_mesh("PulseRing", card, _ring_material)
	_set_wave_visible(false)


func _wave_mesh(name: String, mesh: Mesh, material: ShaderMaterial) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.extra_cull_margin = 4.0
	add_child(node)
	return node


func bind(target: Node3D, pool: VisionPower) -> void:
	player = target
	power = pool
	if player != null and player.get(&"definition") is CharacterDefinition:
		configure_for(player.get(&"definition"))


## The Neuromancer's pulse is the same suit hardware run through his deck: wider, cheaper, faster,
## and it resolves what the others only get a hint of.
func configure_for(definition: CharacterDefinition) -> void:
	if definition == null:
		return
	_resolve_faint = definition.id == &"neuromancer"
	if _resolve_faint:
		radius = 26.0
		cooldown = 6.0
		cost = 15.0
		emission_radius = 1.6
	else:
		radius = 18.0
		cooldown = 10.0
		cost = 25.0
		emission_radius = 1.45


func ready_now() -> bool:
	return cooldown_left <= 0.0


func can_pulse() -> bool:
	return cooldown_left <= 0.0 and (power == null or power.can_spend(cost))


## Fires a pulse if the cooldown and the cell allow it. Returns:
##   {ok: bool, reason: StringName, contacts: Array, radius: float}
## `reason` is one of &"cooling", &"no_power", &"no_player" — the HUD prints it, so a refusal is
## never silent.
func try_pulse() -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {"ok": false, "reason": &"no_player", "contacts": [], "radius": radius}
	if cooldown_left > 0.0:
		refused.emit(&"cooling")
		return {"ok": false, "reason": &"cooling", "contacts": [], "radius": radius}
	if power != null and not power.spend(cost):
		refused.emit(&"no_power")
		return {"ok": false, "reason": &"no_power", "contacts": [], "radius": radius}
	var origin := global_position
	cooldown_left = cooldown
	last_contacts = contacts_for(origin, radius)
	last_radius = radius
	last_bearing = _facing_degrees()
	_start_wave()
	_take_outlines()
	_emit_to_wardens(origin)
	pulse_sent.emit(radius, cost)
	scan_changed.emit(last_contacts, radius, 1.0)
	return {"ok": true, "reason": &"", "contacts": last_contacts, "radius": radius}


## The detection model, on its own so a test (and the Neuromancer's deck, later) can ask it a
## question without firing a wave. A contact is:
##   {node, id, name, archetype, distance, bearing, confidence, band, through_wall, in_cover,
##    concealed}
## Distance falls off gently, concealment and cover take a bite, a wall costs almost nothing because
## the pulse is built to pass it, and the Neuromancer resolves faint contacts at half their penalty.
func contacts_for(origin: Vector3, reach: float) -> Array:
	var found: Array = []
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state \
			if is_inside_tree() else null
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var agent := node as Node3D
		if agent == null or not _alive(agent):
			continue
		var point := agent.global_position + Vector3.UP * 1.0
		var distance := origin.distance_to(point)
		if distance > reach or distance < 0.05:
			continue
		var concealed := _concealment(agent)
		var in_cover: bool = agent.has_method(&"has_cover") and bool(agent.call(&"has_cover"))
		var wall := false
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(origin, point, CombatTeam.SIGHT_MASK)
			wall = not space.intersect_ray(query).is_empty()
		var confidence := 1.0 - 0.30 * (distance / reach)
		confidence *= 1.0 - concealed * (0.28 if _resolve_faint else 0.55)
		if in_cover:
			confidence *= 0.78
		if wall:
			confidence *= 0.94
		confidence = clampf(confidence, 0.02, 1.0)
		found.append({
			"node": agent,
			"id": 0,
			"name": _callsign(agent),
			"archetype": _archetype(agent),
			"distance": distance,
			"bearing": _bearing_to(origin, point),
			"confidence": confidence,
			"band": VisionTypes.contact_band(confidence),
			"through_wall": wall,
			"in_cover": in_cover,
			"concealed": concealed > 0.15,
		})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["distance"] < b["distance"])
	return found


## The trade: every WARDEN inside the emission hears it. Officers are sensors as well, so the pulse
## also puts them on the runner's position even when they did not hear the suit themselves.
func _emit_to_wardens(origin: Vector3) -> void:
	var heard := radius * emission_radius
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var agent := node as Node3D
		if agent == null or not _alive(agent):
			continue
		if origin.distance_to(agent.global_position) > heard:
			continue
		if agent.has_method(&"receive_sound"):
			agent.call(&"receive_sound", origin)
		elif agent.has_method(&"receive_squad_alert"):
			agent.call(&"receive_squad_alert", origin)


func _alive(agent: Node3D) -> bool:
	if agent.get(&"dead") is bool and bool(agent.get(&"dead")):
		return false
	if agent.has_method(&"is_alive"):
		return bool(agent.call(&"is_alive"))
	if agent.get(&"health") != null:
		var health = agent.get(&"health")
		if health != null and health.get(&"health") is float:
			return float(health.get(&"health")) > 0.0
	return true


func _concealment(agent: Node3D) -> float:
	if agent.has_method(&"stealth_concealment"):
		return clampf(float(agent.call(&"stealth_concealment")), 0.0, 1.0)
	# A WARDEN does not publish concealment, but the vegetation field knows what he is standing in,
	# so the scan reads the same coverage map the stealth model does.
	var crouched: bool = agent.has_method(&"is_crouching") and bool(agent.call(&"is_crouching"))
	var speed := 0.0
	if agent.get(&"velocity") is Vector3:
		var velocity: Vector3 = agent.get(&"velocity")
		speed = Vector2(velocity.x, velocity.z).length()
	return clampf(Vegetation.concealment_at(agent.global_position, crouched, speed), 0.0, 1.0)


func _archetype(agent: Node3D) -> String:
	var archetype = agent.get(&"archetype")
	if archetype != null and archetype.get(&"display_name") is String:
		return String(archetype.get(&"display_name"))
	return "WARDEN"


func _callsign(agent: Node3D) -> String:
	var archetype = agent.get(&"archetype")
	if archetype != null and archetype.get(&"callsign") is String:
		return String(archetype.get(&"callsign"))
	return "WN-??"


func _bearing_to(origin: Vector3, point: Vector3) -> float:
	var facing := _facing_degrees()
	var to_point := point - origin
	var bearing := rad_to_deg(atan2(to_point.x, -to_point.z))
	return wrapf(bearing - facing, -180.0, 180.0)


func _facing_degrees() -> float:
	if player == null or not is_instance_valid(player):
		return 0.0
	var root: Node3D = player
	if player.get(&"model_root") is Node3D:
		root = player.get(&"model_root")
	var forward := -root.global_basis.z
	return rad_to_deg(atan2(forward.x, -forward.z))


# --- the wave -------------------------------------------------------------------

func _start_wave() -> void:
	_wave = 0.0
	_hold = 0.0
	_set_wave_visible(true)


func _set_wave_visible(value: bool) -> void:
	if _shell == null:
		return
	_shell.visible = value
	_ring.visible = value


func _process(delta: float) -> void:
	cooldown_left = maxf(0.0, cooldown_left - delta)
	_emit_left -= delta
	if _wave >= 0.0:
		_wave += delta / maxf(0.05, travel_seconds)
		var progress := clampf(_wave, 0.0, 1.0)
		var scale := maxf(0.4, progress * radius)
		_shell.scale = Vector3.ONE * scale
		_shell.position = Vector3(0.0, 1.0, 0.0)
		_ring.scale = Vector3(scale, 1.0, scale)
		_ring.position = Vector3(0.0, 0.06, 0.0)
		# The wave front is brightest at its rim, and settles as it passes the radius.
		var fade := clampf(1.0 - maxf(0.0, _wave - 1.0) / 0.35, 0.0, 1.0)
		_shell_material.set_shader_parameter("progress", progress)
		_shell_material.set_shader_parameter("fade", fade)
		_ring_material.set_shader_parameter("progress", progress)
		_ring_material.set_shader_parameter("fade", fade)
		wave_progress.emit(progress * fade)
		if _wave >= 1.35:
			_wave = -1.0
			_set_wave_visible(false)
			wave_progress.emit(-1.0)
		_emit_contacts(progress)
		return
	if last_contacts.is_empty():
		return
	# The picture decays: the panel and the cages fade out over `hold_seconds`, and the HUD is told
	# so once every tenth of a second rather than every frame.
	_hold += delta
	var coherence := clampf(1.0 - _hold / maxf(0.1, hold_seconds), 0.0, 1.0)
	_emit_contacts(coherence)
	if coherence <= 0.0:
		last_contacts = []


func _emit_contacts(coherence: float) -> void:
	if _emit_left > 0.0:
		return
	_emit_left = 0.1
	scan_changed.emit(last_contacts, last_radius, coherence)


## One cage per firm or partial contact; faint contacts get a cage too, in the dim tone, so the panel
## and the world agree about what the pulse actually knows.
func _take_outlines() -> void:
	for outline in _outlines:
		if is_instance_valid(outline):
			outline.queue_free()
	_outlines.clear()
	for contact in last_contacts:
		var node: Node3D = contact["node"]
		if node == null or not is_instance_valid(node):
			continue
		var model: Node3D = node.get(&"model") if node.get(&"model") is Node3D else node
		var colour := contact_colour(contact["band"])
		var energy := 2.4 if contact["band"] == &"firm" else 1.5
		var outline := ScanOutline.attach(model, colour, hold_seconds, energy)
		if outline != null:
			_outlines.append(outline)


static func contact_colour(band_name: StringName) -> Color:
	match band_name:
		&"firm":
			return Color("#22e0d6")
		&"partial":
			return Color("#eddd5c")
	return Color("#8e9499")
