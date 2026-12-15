## The hacking lab: one small facility that exercises the whole layer in the real world.
##
##	Sector A  hall        camera 01, a standard door, a turret, three WARDENs, a Faraday cage
##	                      around camera 03, the satellite uplink mast
##	Sector B  vault       blast door, camera 02, the power grid cabinet, a security drone
##
## Everything is placed the way a level thread would place it: actors register their own
## HackableNode, the level owns the sectors, the lighting and the alarm. Run it with
## `game/tests/run_smoke_tests.sh` for the headless pass and tools/hacking_capture for the frames.
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const PRESET := "res://environments/preset_interior_facility.tscn"
const M := FacilityKit.MODULE

@export var spawn_player := true
@export var spawn_enemies := true
## Captures and tests run on a bare window where grabbing the mouse fails loudly; turn it off there.
@export var capture_mouse := true

var player: ThirdPersonCharacter
var rig: HackerRig
var network: HackNetwork
var hud: RunnerHud
var cameras: Array[SecurityCamera] = []
var doors: Array[SecurityDoor] = []
var turrets: Array[SecurityTurret] = []
var drones: Array[SecurityDrone] = []
var grids: Array[PowerGrid] = []
var uplinks: Array[SatelliteUplink] = []
var enemies: Array[LabEnemy] = []
var faraday: FaradayZone

var _lights: Dictionary = {}
var _alarm_lights: Array[OmniLight3D] = []
var _environment: Environment
var _base_ambient := 1.0
var _alarm_t := 0.0


func _ready() -> void:
	Hacknet.attach(self)
	_build_room()
	_build_actors()
	network = HackNetwork.new()
	network.name = "Network"
	network.auto_link_radius = 30.0
	add_child(network)
	_build_lighting()
	if spawn_player:
		_spawn_player()
	Hacknet.instance.alert_changed.connect(_on_alert_changed)
	Hacknet.instance.sector_power_changed.connect(_on_sector_power)
	Hacknet.instance.satellite_jam_changed.connect(_on_jam_changed)


# --- sector model -------------------------------------------------------------------------------

## Which sector a world point belongs to. The vault is the far room; anything else is the hall.
func sector_at(point: Vector3) -> StringName:
	return &"B" if point.x > 16.0 else &"A"


func sector_powered(sector: StringName) -> bool:
	return Hacknet.sector_powered(sector)


# --- build --------------------------------------------------------------------------------------

func _build_room() -> void:
	var hall := Rect2i(0, 0, 4, 3)
	var vault := Rect2i(4, 0, 2, 3)
	var builder := RoomBuilder.new(self)
	builder.grid_origin = Vector3.ZERO
	builder.floor_rect(hall, 0.0)
	builder.floor_rect(vault, 0.0, true)
	builder.ceiling_rect(hall, 4.2)
	builder.ceiling_rect(vault, 4.2)
	for side in [RoomBuilder.Side.NORTH, RoomBuilder.Side.SOUTH, RoomBuilder.Side.WEST]:
		builder.wall_run(hall, side, 0.0)
	builder.wall_run(vault, RoomBuilder.Side.NORTH, 0.0, "wall_4x4_teal")
	builder.wall_run(vault, RoomBuilder.Side.SOUTH, 0.0, "wall_4x4_teal")
	builder.wall_run(vault, RoomBuilder.Side.EAST, 0.0, "wall_4x4_cobalt")
	# The hall's east wall carries the blast door into the vault, one cell in from the corner.
	builder.wall_run(hall, RoomBuilder.Side.EAST, 0.0, "wall_4x4", [1])
	# An internal partition with a standard door splits the hall, so a plain door hack reads too.
	builder.wall_run(Rect2i(1, 0, 1, 3), RoomBuilder.Side.EAST, 0.0, "wall_4x4", [2])
	builder.wall_run(Rect2i(1, 0, 1, 3), RoomBuilder.Side.WEST, 0.0, "wall_4x4", [2])
	# Cover, so the hall is not an empty box and the sight has occlusion to work with.
	builder.prop("cover_high", Vector3(9.6, 0, 1.0))
	builder.prop("cover_low", Vector3(14.6, 0, 1.2))
	builder.prop("crate_1_2", Vector3(6.5, 0, 10.6))
	builder.prop("rack_industrial", Vector3(17.0, 0, 1.4))
	builder.prop("rack_industrial", Vector3(19.4, 0, 1.4))
	builder.prop("terminal_console", Vector3(4.4, 0, 5.6), PI)
	# Room signage in the style guide's lettering.
	builder.sign("// 14 SECTOR A", Vector3(8.0, 3.2, 0.16), 0.0, 120, Color("#E6E8E3"))
	builder.sign("CAM 01", Vector3(5.5, 2.4, 0.16), 0.0, 64, Color("#22E0D6"), true)
	builder.sign("// BLAST", Vector3(15.9, 2.6, 5.0), -PI * 0.5, 90, Color("#FFD21F"))
	builder.sign("SECTOR B", Vector3(18.0, 3.2, 0.16), 0.0, 100, Color("#D9DCD6"))
	builder.commit()


func _build_actors() -> void:
	# Camera 01 looks down the hall from the north wall.
	var cam1 := SecurityCamera.new()
	cam1.name = "Camera01"
	cam1.sector = &"A"
	cam1.cam_label = "CAM 01"
	cam1.position = Vector3(6.0, 3.3, 0.45)
	cam1.rotation.y = PI
	add_child(cam1)
	cameras.append(cam1)

	# Camera 02 covers the vault from its far corner.
	var cam2 := SecurityCamera.new()
	cam2.name = "Camera02"
	cam2.sector = &"B"
	cam2.cam_label = "CAM 02"
	cam2.position = Vector3(19.2, 3.3, 0.6)
	cam2.rotation.y = PI * 0.75
	add_child(cam2)
	cameras.append(cam2)

	# Camera 03 sits inside the Faraday cage: the sight and the deck both refuse it, readably.
	var cam3 := SecurityCamera.new()
	cam3.name = "Camera03"
	cam3.sector = &"A"
	cam3.cam_label = "CAM 03"
	cam3.position = Vector3(2.0, 2.6, 10.4)
	cam3.rotation.y = -PI * 0.5
	add_child(cam3)
	cameras.append(cam3)
	faraday = FaradayZone.new()
	faraday.name = "FaradayCage"
	faraday.zone_label = "SHIELDED STORE"
	faraday.position = Vector3(2.0, 2.0, 10.4)
	var cage_shape := CollisionShape3D.new()
	var cage_box := BoxShape3D.new()
	cage_box.size = Vector3(3.2, 4.0, 3.2)
	cage_shape.shape = cage_box
	faraday.add_child(cage_shape)
	add_child(faraday)
	# The cage itself: a mesh cage and hazard signage, so the refusal is legible in the world.
	var cage_material := HackKit.paint(HackKit.STEEL, 0.4)
	for corner in [Vector3(-1.5, 0, -1.5), Vector3(1.5, 0, -1.5), Vector3(-1.5, 0, 1.5), Vector3(1.5, 0, 1.5)]:
		HackKit.box(faraday, Vector3(0.08, 4.0, 0.08), corner + Vector3(0, 0, 0), cage_material, "Post")
	HackKit.box(faraday, Vector3(3.1, 0.06, 0.06), Vector3(0, 3.9, -1.5), cage_material, "Rail")
	HackKit.box(faraday, Vector3(3.1, 0.06, 0.06), Vector3(0, 3.9, 1.5), cage_material, "Rail")
	HackKit.label(faraday, "FARADAY", Vector3(0, 3.6, -1.55), 0, 70, HackKit.HAZARD_YELLOW)
	HackKit.label(faraday, "SHIELDED // DECK LINK REFUSED", Vector3(0, 3.35, -1.55), 0, 30, HackKit.STEEL)

	# The standard door through the hall partition.
	var door := SecurityDoor.new()
	door.name = "Door01"
	door.sector = &"A"
	door.door_label = "DR-01"
	door.position = Vector3(8.0, 0.0, 10.0)
	door.rotation.y = PI * 0.5
	add_child(door)
	doors.append(door)

	# The blast door into the vault.
	var blast := SecurityDoor.new()
	blast.name = "BlastDoor"
	blast.sector = &"A"
	blast.door_label = "BL-02"
	blast.heavy = true
	blast.position = Vector3(16.0, 0.0, 6.0)
	blast.rotation.y = PI * 0.5
	add_child(blast)
	doors.append(blast)

	var turret := SecurityTurret.new()
	turret.name = "Turret01"
	turret.sector = &"A"
	turret.turret_label = "TRT-01"
	turret.position = Vector3(12.6, 0.0, 2.6)
	turret.rotation.y = PI
	add_child(turret)
	turrets.append(turret)

	var drone := SecurityDrone.new()
	drone.name = "Drone01"
	drone.sector = &"B"
	drone.drone_label = "DRN-01"
	drone.position = Vector3(18.0, 0.0, 9.0)
	drone.patrol_axis = Vector3(0, 0, 1)
	drone.patrol_length = 3.0
	add_child(drone)
	drones.append(drone)

	var grid := PowerGrid.new()
	grid.name = "Grid01"
	grid.sector = &"B"
	grid.grid_label = "PWR-B"
	grid.position = Vector3(20.6, 0.0, 6.0)
	grid.rotation.y = -PI * 0.5
	add_child(grid)
	grids.append(grid)

	var uplink := SatelliteUplink.new()
	uplink.name = "Uplink01"
	uplink.sector = &"A"
	uplink.uplink_label = "SAT-01"
	uplink.position = Vector3(13.6, 0.0, 10.6)
	add_child(uplink)
	uplinks.append(uplink)

	if spawn_enemies:
		_spawn_enemy("WARDEN // HUNTER", "HUNTER", 2, ["BURST FIRE", "PRESSES COVER"], Vector3(10.5, 0, 8.4),
				Vector3(1, 0, 0), 2.4, "res://assets/characters/enemies/gunner/gunner.glb")
		_spawn_enemy("WARDEN // SPOTTER", "SPOTTER", 1, ["MARKSMAN", "SENSOR SWEEP"], Vector3(5.6, 0, 7.0),
				Vector3(0, 0, 1), 2.0, "res://assets/characters/enemies/marksman/marksman.glb")
		_spawn_enemy("WARDEN // SCOUT", "SCOUT", 1, ["FAST", "CALLS BACKUP"], Vector3(12.8, 0, 6.4),
				Vector3(0, 0, 1), 1.6, "res://assets/characters/enemies/scout/scout.glb")


func _spawn_enemy(label: String, archetype: String, threat: int, abilities: Array, at: Vector3,
		axis: Vector3, patrol: float, model: String) -> void:
	var enemy := LabEnemy.new()
	enemy.name = "Warden%d" % (enemies.size() + 1)
	enemy.display_name = label
	enemy.archetype = archetype
	enemy.threat = threat
	enemy.abilities = PackedStringArray(abilities)
	enemy.model_path = model
	enemy.position = at
	enemy.patrol_axis = axis
	enemy.patrol_length = patrol
	add_child(enemy)
	enemies.append(enemy)


func _build_lighting() -> void:
	var preset: PackedScene = load(PRESET)
	if preset:
		var lighting := preset.instantiate()
		lighting.name = "Lighting"
		add_child(lighting)
		move_child(lighting, 0)
		_environment = LevelParts.tune_environment(lighting, true)
		if _environment == null:
			for node in lighting.find_children("*", "WorldEnvironment", true, false):
				var world := node as WorldEnvironment
				if world.environment:
					_environment = world.environment
					break
		if _environment:
			_base_ambient = _environment.ambient_light_energy
	# Practicals per sector, grouped so a grid cut can find them.
	_sector_light(&"A", Vector3(4.0, 3.7, 4.0), Color("#DCE6EA"))
	_sector_light(&"A", Vector3(11.0, 3.7, 3.0), Color("#DCE6EA"))
	_sector_light(&"A", Vector3(11.0, 3.7, 9.5), Color("#22E0D6"))
	_sector_light(&"A", Vector3(14.6, 3.7, 7.0), Color("#FF6A1A"))
	_sector_light(&"B", Vector3(17.0, 3.7, 3.0), Color("#DCE6EA"))
	_sector_light(&"B", Vector3(19.5, 3.7, 9.0), Color("#1E35C8"))
	# Alarm strobes, off until a sector escalates.
	for at in [Vector3(8.0, 3.9, 6.0), Vector3(18.0, 3.9, 6.0)]:
		var strobe := OmniLight3D.new()
		strobe.name = "AlarmStrobe"
		strobe.light_color = HackKit.SIGNAL_RED
		strobe.light_energy = 0.0
		strobe.omni_range = 14.0
		strobe.light_volumetric_fog_energy = 1.2
		strobe.position = at
		add_child(strobe)
		_alarm_lights.append(strobe)


func _sector_light(sector: StringName, at: Vector3, colour: Color) -> void:
	var lamp := OmniLight3D.new()
	lamp.name = "Practical_%s" % String(sector)
	lamp.light_color = colour
	lamp.light_energy = 2.4
	lamp.omni_range = 11.0
	lamp.omni_attenuation = 1.1
	lamp.light_volumetric_fog_energy = 1.6
	lamp.position = at
	lamp.add_to_group(&"sector_lights_" + String(sector))
	add_child(lamp)
	if not _lights.has(sector):
		_lights[sector] = []
	_lights[sector].append(lamp)


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.name = "Player"
	var game := get_node_or_null(^"/root/Game")
	if game and game.selected:
		player.definition = game.selected
	player.position = Vector3(10.2, 0.15, 2.4)
	add_child(player)
	player.model_root.rotation.y = PI
	player.camera_rig.snap_to(PI, -0.08)
	rig = HackerRig.new()
	rig.name = "HackingRig"
	player.add_child(rig)
	hud = HUD_SCENE.instantiate() as RunnerHud
	hud.name = "HUD"
	add_child(hud)
	hud.bind_player(player)
	hud.set_lighting_name("Interior Facility")
	# Only grab the pointer when there is a focused window to grab it in (a headless or unfocused
	# X server logs "NO GRAB" and the lab scene stops reading as clean).
	if capture_mouse and DisplayServer.get_name() != "headless" and get_window() != null and get_window().has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- world consequences -------------------------------------------------------------------------

## The grid's contract with the level: lights off, ambient down, readers and turrets dead. The
## nodes themselves go offline through HackableNode; this is the room's own response.
func _on_sector_power(sector: StringName, powered: bool) -> void:
	for lamp in _lights.get(sector, []):
		if is_instance_valid(lamp):
			lamp.visible = powered
	if _environment:
		_environment.ambient_light_energy = _base_ambient if powered else _base_ambient * 0.12
		_environment.volumetric_fog_density = 0.011 if powered else 0.02


## The alarm reads out in the room: strobes rise with the sector's alert, and the sector's lights
## drop to a red cast at lockdown.
func _on_alert_changed(_sector: StringName, level: int) -> void:
	for strobe in _alarm_lights:
		if is_instance_valid(strobe):
			strobe.light_energy = level * 1.6
	# The alarm reads as strobes in the room, not as a colour wash over the practicals: the sector's
	# designed lighting stays legible, which is what lets a reviewer see what the lights are doing.


func _on_jam_changed(jammed: bool, _seconds: float) -> void:
	for uplink in uplinks:
		if is_instance_valid(uplink) and jammed and uplink.global_position.distance_to(
				player.global_position if player else Vector3.ZERO) < 40.0:
			HackVFX.jam_ring(self, uplink.global_position + Vector3.UP * 2.4)


func _process(delta: float) -> void:
	# The strobes pulse while a sector is hot: the alarm has to be felt, not read.
	_alarm_t += delta
	var pulse := 0.5 + 0.5 * sin(_alarm_t * 6.0)
	for i in _alarm_lights.size():
		var strobe := _alarm_lights[i]
		if is_instance_valid(strobe) and strobe.light_energy > 0.0:
			strobe.light_energy = maxf(strobe.light_energy * 0.92, 0.4) + pulse * 0.8
