## The tendril lash lab: the attack, its range, its chain and its counters on one stage.
##
##	origin            the runner (the Neuromancer, facing -Z)
##	4.1 m             WARDEN "NEAR"     — the first valid target the wires meet
##	1.5 m beside it   WARDEN "PAIR"     — well inside the chain radius, so the current wraps it
##	8.4 m             WARDEN "MID"      — still inside reach, off to the left
##	7.2 m behind cover WARDEN "COVERED" — the wire catches the block instead
##	12.6 m            WARDEN "FAR"      — outside reach: the cable falls short
##	6.4 m, caged      WARDEN "SHIELDED" — a Faraday cage refuses the link
##
## `tests/tendril_smoke.gd` drives it headless; `tools/capture.tscn` renders it. The runner carries
## his own `HackerRig`, which builds the tendril lash on the right forearm.
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const RUNNER := preload("res://characters/neuromancer.tres")
const GUNNER := preload("res://combat/archetypes/gunner.tres")
const PRESET := preload("res://environments/preset_interior_facility.tscn")
const CONCRETE := preload("res://materials/gb_concrete.tres")
const GRAPHITE := preload("res://materials/gb_graphite.tres")
const HAZARD := preload("res://materials/gb_hazard.tres")

## Warden stations: the range the test asserts against.
const STATIONS := {
	&"near": Vector3(0.2, 0.0, -4.1),
	&"pair": Vector3(1.6, 0.0, -4.6),
	&"mid": Vector3(-3.4, 0.0, -7.8),
	&"far": Vector3(1.0, 0.0, -12.6),
	&"covered": Vector3(6.6, 0.0, -3.0),
	&"shielded": Vector3(-6.4, 0.0, -2.6),
}

@export var spawn_player := true
@export var spawn_enemies := true
## Captures and tests run on a bare window where grabbing the mouse fails loudly.
@export var capture_mouse := true

var player: ThirdPersonCharacter
var rig: HackerRig
var tendril: TendrilLash
var bundle: TendrilBundle
var hud: RunnerHud
var wardens: Dictionary = {}       # &"near" -> EnemyAgent
var cage: FaradayZone
var preset: Node

var _environment: Environment


func _ready() -> void:
	Hacknet.attach(self)
	_build_room()
	_build_lighting()
	if spawn_enemies:
		_spawn_enemies()
	if spawn_player:
		_spawn_player()


func sector_at(_point: Vector3) -> StringName:
	return &"A"


# --- build ------------------------------------------------------------------------------------


func _build_room() -> void:
	_box(Vector3(36, 0.6, 36), Vector3(0, -0.3, -6), CONCRETE, "Floor")
	_box(Vector3(36, 5.0, 0.6), Vector3(0, 2.5, -18), GRAPHITE, "BackWall")
	_box(Vector3(0.6, 5.0, 36), Vector3(-11, 2.5, -6), GRAPHITE, "WestWall")
	_box(Vector3(0.6, 5.0, 36), Vector3(11, 2.5, -6), GRAPHITE, "EastWall")
	# the cover the COVERED warden stands behind: 1.6 m high, wide enough to hide a body
	_box(Vector3(3.2, 1.6, 0.5), Vector3(6.6, 0.8, -2.2), GRAPHITE, "Cover")
	_strip(Vector3(3.2, 0.02, 0.06), Vector3(6.6, 1.61, -2.45))
	# hazard marks on the floor at the edge of the lash's reach, so the range reads on screen
	for x in [-3.0, 3.0]:
		_strip(Vector3(0.06, 0.02, 6.0), Vector3(x, 0.01, -6.0))


func _box(size: Vector3, at: Vector3, material: Material, label: String) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = CombatTeam.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = size
	mesh.mesh = cube
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(mesh)


func _strip(size: Vector3, at: Vector3) -> void:
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = size
	mesh.mesh = cube
	mesh.material_override = HAZARD
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	mesh.position = at


func _build_lighting() -> void:
	preset = PRESET.instantiate()
	preset.name = "Preset"
	add_child(preset)
	# The stage is a test bench as much as a level: practicals over every station and one over the
	# runner, so the device, the wires and the arcs are all readable in a captured frame.
	var fill := DirectionalLight3D.new()
	fill.name = "BenchKey"
	fill.light_color = Color("#cfe2ee")
	fill.light_energy = 1.15
	fill.rotation = Vector3(deg_to_rad(-52.0), deg_to_rad(28.0), 0.0)
	fill.shadow_enabled = true
	fill.directional_shadow_max_distance = 40.0
	add_child(fill)
	var bench := [
		[Vector3(0.0, 0.0, -4.2), Color("#bfe6ff"), 5.5],
		[Vector3(0.0, 0.0, -12.6), Color("#9fd6ea"), 5.0],
		[Vector3(-6.4, 0.0, -2.6), Color("#22e0d6"), 4.0],
		[Vector3(6.6, 0.0, -3.0), Color("#ffd21f"), 4.0],
		[Vector3(0.0, 0.0, 1.2), Color("#dff0ff"), 5.0],
	]
	for entry: Array in bench:
		var at: Vector3 = entry[0]
		var light := OmniLight3D.new()
		light.position = at + Vector3(0, 4.6, 0)
		light.light_color = entry[1]
		light.light_energy = entry[2]
		light.omni_range = 16.0
		light.omni_attenuation = 1.2
		light.light_volumetric_fog_energy = 2.4
		light.shadow_enabled = false
		add_child(light)


func _spawn_enemies() -> void:
	for key: StringName in STATIONS:
		var warden := EnemyAgent.new()
		warden.name = "Warden_%s" % key
		warden.archetype = GUNNER
		add_child(warden)
		warden.global_position = STATIONS[key]
		warden.rotation.y = _facing(STATIONS[key])
		warden.reset_physics_interpolation()
		# A stage, not a firefight: the wardens hold their stations so the ranges the suite asserts
		# against are the ranges the level set.
		warden.set_physics_process(false)
		warden.set_fire(false)
		wardens[key] = warden
	_build_cage()


## The Faraday cage around the SHIELDED warden: a box volume the lash cannot link through.
func _build_cage() -> void:
	cage = FaradayZone.new()
	cage.name = "FaradayCage"
	cage.zone_label = "FARADAY"
	add_child(cage)
	cage.global_position = STATIONS[&"shielded"] + Vector3(0, 1.4, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.8, 2.4)
	shape.shape = box
	cage.add_child(shape)
	# the cage reads on screen: a cold cyan frame around the volume
	var material := StandardMaterial3D.new()
	material.albedo_color = VFX.CYAN
	material.emission_enabled = true
	material.emission = VFX.CYAN
	material.emission_energy_multiplier = 1.4
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in 4:
		var bar := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(0.04, 2.8, 0.04)
		bar.mesh = cube
		bar.material_override = material
		bar.position = Vector3(-1.18 + (2.36 if i % 2 else 0.0), 0.0, -1.18 + (2.36 if i > 1 else 0.0))
		cage.add_child(bar)
	for i in 4:
		var rail := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(2.4, 0.04, 0.04)
		rail.mesh = cube
		rail.material_override = material
		rail.position = Vector3(0.0, 1.4 if i > 1 else -1.4, -1.18 if i % 2 else 1.18)
		cage.add_child(rail)


## Which way a warden looks: back at the runner.
func _facing(at: Vector3) -> float:
	return atan2(at.x - 0.0, at.z - 0.0)


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.name = "Player"
	player.definition = RUNNER
	add_child(player)
	player.global_position = Vector3(0, 0.15, 0)
	# The stations are down -Z, so he starts facing them with the cage on his left and the cover on
	# his right: one frame shows the whole rule set.
	player.model_root.rotation.y = 0.0
	player.camera_rig.snap_to(0.0, deg_to_rad(-6.0))
	rig = HackerRig.new()
	rig.name = "HackingRig"
	rig.auto_run = capture_mouse
	player.add_child(rig)
	hud = HUD_SCENE.instantiate() as RunnerHud
	hud.name = "HUD"
	add_child(hud)
	hud.bind_player(player)
	tendril = rig.tendril


## Called by the capture tool: point the runner at a station and fire, so the frames show the beat.
func attack(target: StringName) -> bool:
	var at: Vector3 = STATIONS.get(target, Vector3.ZERO)
	return attack_point(at + Vector3.UP * 1.2)


## Fire down an arbitrary line, for the cases with no body to aim at (a wire falling short of the
## reach lands on nothing at all).
func attack_point(at: Vector3) -> bool:
	if player == null or tendril == null:
		return false
	var eye := player.global_position + Vector3.UP * 1.6
	var dir := at - eye
	player.camera_rig.snap_to(atan2(-dir.x, -dir.z), atan2(dir.y, Vector2(dir.x, dir.z).length()))
	return tendril.trigger()
