## The campaign level: the island and the facility, assembled from the level kit, with the mission
## graph, the fights, the hackables, the pickups, the checkpoints and the extraction wired onto its
## real anchor hooks. The loop runs menu -> cinematic -> this level -> results; `Game.enter_level()`
## brings the runner here, `Game.take_drop_spawn()` says whether to put them on the drop zone.
##
## The level's own geometry is authoritative: nothing here moves or rebuilds a wall, a deck or a
## prop the level kit placed. This script only adds what the mission needs on top of it.
class_name CampaignLevel
extends Node3D

signal level_ready

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
## Metres of slack on the interior test once the interior preset is in force, so the environment
## cannot flip back and forth while the runner stands on a doorway threshold.
const HYSTERESIS := 1.5
const SECTOR_DOOR := preload("res://scenes/mission/sector_door.tscn")
const BOMB := preload("res://scenes/mission/bomb_cradle.tscn")
const MEDKIT := preload("res://scenes/mission/pickup_medkit.tscn")
const CHIP := preload("res://scenes/mission/pickup_chip.tscn")
const SHARD := preload("res://scenes/mission/pickup_shard.tscn")
const MAGAZINE := preload("res://scenes/mission/pickup_magazine.tscn")
const AMMO_PLAN_PATH := "res://resources/mission/ammo_plan.tres"
const ENEMY := preload("res://scenes/combat/enemy.tscn")
const CRATE_STD := preload("res://assets/props/crate_std/crate_std.glb")
const CRATE_TALL := preload("res://assets/props/crate_tall/crate_tall.glb")

const ARCH_SCOUT := preload("res://combat/archetypes/scout.tres")
const ARCH_GUNNER := preload("res://combat/archetypes/gunner.tres")
const ARCH_MARKSMAN := preload("res://combat/archetypes/marksman.tres")
const ARCH_OFFICER := preload("res://combat/archetypes/id_officer.tres")

const PRESETS: Array[Dictionary] = [
	{"name": "Exterior Haze", "scene": "res://environments/preset_exterior_haze.tscn"},
	{"name": "Drop Storm", "scene": "res://environments/preset_drop_storm.tscn"},
	{"name": "Interior Facility", "scene": "res://environments/preset_interior_facility.tscn"},
]

## Spawn anchors the debug entry can name with `area=`; the drop zone is the default.
const AREAS := {
	"drop": "drop",
	"gate": "compound_gate",
	"entry": "entrance",
	"l0": "facility_l0",
	"sector_b": "sector_b",
	"boiler": "chamber",
	"service": "deep_service",
	"vault": "deep_secure",
	"extraction": "extraction",
}

@export var kill_height := -70.0
@export var start_area := "drop"
## The camera settles on the mission report this long after extraction; 0 skips straight to it.
@export var results_delay := 2.2
@export var spawn_enemies := true
## Where the route's magazines sit. The default plan is the campaign's own; a level can pass another.
@export var ammo_plan: AmmoPlan
@export var objective_debug := false

var player: ThirdPersonCharacter
var director: MissionDirector
var mission_layer: MissionLayer
var terrain: IslandTerrain
var hooks: Dictionary = {}
var kills := 0
var shots := 0
var hits := 0
var headshots := 0
var medkits_found := 0
var finished := false

var _world: Node3D
var _mission_world: Node3D
var _markers: Dictionary = {}
var _trackers: Array[EncounterTracker] = []
var _enemies: Array[EnemyAgent] = []
var _officer: EnemyAgent
var _chip: PickupItem
var _bomb: CarryableBomb
var _door: SectorDoor
var _extraction: ExtractionZone
var _network: HackNetwork
var _vault: SectorDoor
var _lift: ServiceLift
var _spawner: Node3D
var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _world_envs: Array[WorldEnvironment] = []
var _exterior_env: Environment
var _interior_env: Environment
var _inside := false
var _preset_index := 0
## A capture rig holds the area lighting still so a still of a sub-level is rendered under the
## interior preset: `_physics_process` otherwise re-applies the player's own area every frame and the
## camera's view of the gallery would be lit by the island sun it is 32 m under.
var hold_area_lighting := false

@onready var _hud: RunnerHud = get_node_or_null(^"UI/HUD")
@onready var _pause: CanvasLayer = get_node_or_null(^"PauseMenu")


func _ready() -> void:
	start_area = String(Game.cli_value("area", start_area))
	# The hack bus belongs to this level: a fresh bus per run keeps a second drop from inheriting the
	# first run's compromised readers, traces and dark sectors, and the node leaves with the level.
	Hacknet.attach(self)
	# The hacking layer registers its own actions at runtime; the level polls the tablet key on every
	# unhandled input whether or not the runner carries the deck, so register them once here. Without
	# it a gunner's run logs "InputMap action tablet doesn't exist" on every key event.
	HackInput.ensure()
	_build_world()
	# The graphics tab has to reach the mission, not only the menu stages: the chosen lighting preset
	# is what loads, and the fog/glow/quality toggles land on the environments the level swaps between.
	apply_preset(DropSettings.graphics_preset)
	# ...and they keep landing while the run is live: a change made from the pause menu re-applies to
	# the environments this level is rendering under.
	DropSettings.subscribe(_apply_display_settings)
	if mission_layer == null:
		mission_layer = get_node_or_null(^"MissionLayer") as MissionLayer
	director = mission_layer.director if mission_layer else null
	_spawn_player()
	_build_mission_world()
	if director:
		_wire_mission()
	_apply_debug_objective()
	call_deferred(&"_late_wiring")
	if _hud:
		_bind_hud()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	level_ready.emit()


# --- World ------------------------------------------------------------------------

func _build_world() -> void:
	_world = Node3D.new()
	_world.name = "World"
	add_child(_world)
	terrain = LevelParts.make_terrain(_world)
	_merge(LevelParts.make_exterior(_world, terrain))
	_merge(LevelParts.make_facility(_world))
	LevelParts.make_vegetation(_world, terrain)
	LevelParts.tune_environment(_world)
	_dress_hooks()


func _merge(part: Dictionary) -> void:
	for key in part:
		hooks[key] = part[key]


## Crates from the props kit at the anchors the mission uses, so the world reads as dressed rather
## than as a kit demo. The crates are the level's own prop set; nothing structural is added.
func _dress_hooks() -> void:
	var places := [
		["drop", Vector3(3.2, 0.0, 1.4), 0.35],
		["drop", Vector3(4.4, 0.0, 0.6), -0.2],
		["entrance", Vector3(-3.6, 0.0, 1.6), 0.1],
		["facility_l0", Vector3(0.0, 0.0, 0.0), 0.0],
	]
	for entry in places:
		var anchor: Variant = hooks.get(String(entry[0]))
		if not (anchor is Vector3):
			continue
		var at: Vector3 = anchor + (entry[1] as Vector3)
		_prop(CRATE_STD, at, float(entry[2]))


func _prop(scene: PackedScene, at: Vector3, yaw: float, parent: Node3D = null) -> Node3D:
	var node := scene.instantiate() as Node3D
	if node == null:
		return null
	node.position = at
	node.rotation.y = yaw
	(parent if parent else _world).add_child(node)
	var body := node.get_node_or_null(^"StaticBody3D") as StaticBody3D
	if node.find_children("*", "StaticBody3D", true, false).is_empty():
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.9, 0.9, 0.9)
		var body_node := StaticBody3D.new()
		body_node.collision_layer = 1
		body_node.collision_mask = 0
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = Vector3(0.0, 0.45, 0.0)
		body_node.add_child(collider)
		node.add_child(body_node)
	elif body:
		body.collision_layer = 1
	return node


func _lighting() -> void:
	var preset := 0
	for node in get_children():
		if node.name == &"Lighting":
			preset = mini(_preset_index, PRESETS.size() - 1)
			break
	_world_env = null
	_sun = null
	# The preset brings its own WorldEnvironment and sun and hangs them off the level root, not off
	# `_world`, so the search has to start here or the interior/exterior split never finds them.
	_world_envs.clear()
	for node in find_children("*", "WorldEnvironment", true, false):
		_world_envs.append(node as WorldEnvironment)
	_world_env = _world_envs[0] if not _world_envs.is_empty() else null
	for node in find_children("*", "DirectionalLight3D", true, false):
		_sun = node as DirectionalLight3D
		break
	if _world_env == null:
		return
	# The preset scene's environment is a shared resource; the level takes a copy so the player's
	# graphics switches can be written onto the frame it is actually rendering without editing the
	# preset other levels load.
	_exterior_env = _world_env.environment.duplicate()
	_interior_env = (load(LevelParts.ENV_INTERIOR) as Environment).duplicate()
	for key in LevelParts.INTERIOR_FOG:
		_interior_env.set(key, LevelParts.INTERIOR_FOG[key])
	_world_env.environment = _exterior_env
	_apply_display_settings()


## The player's own display switches (fog, glow, quality) on the presets this level renders under.
## Subscribed to DropSettings, so a change made from the pause menu lands mid-mission.
func _apply_display_settings() -> void:
	for env in [_exterior_env, _interior_env]:
		DropSettings.apply_to_environment(env)


func apply_preset(index: int) -> void:
	_preset_index = clampi(index, 0, PRESETS.size() - 1)
	var old := get_node_or_null(^"Lighting")
	if old:
		remove_child(old)
		old.queue_free()
	var lighting := (load(PRESETS[_preset_index].scene) as PackedScene).instantiate()
	lighting.name = "Lighting"
	add_child(lighting)
	move_child(lighting, 0)
	_lighting()
	for env in [_exterior_env, _interior_env]:
		if env is Environment:
			DropSettings.apply_to_environment(env)
	if _hud:
		_hud.set_lighting_name(PRESETS[_preset_index].name)


# --- Player -----------------------------------------------------------------------

func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.name = "Player"
	var definition := _runner_definition(Game.selected)
	if definition:
		player.definition = definition
	add_child(player)
	player.add_to_group(&"player")
	player.global_position = _spawn_position()
	player.model_root.rotation.y = _spawn_yaw()
	player.camera_rig.snap_to(_spawn_yaw(), deg_to_rad(-9.0))
	# The runner's lamp is on for the whole mission: it is what lights the ground between the
	# apron's pools (style guide §3.7), and it is off in the stages that build their own key.
	var lamp := player.get_node_or_null(^"ModelRoot/SuitLamp") as SuitLamp
	if lamp:
		lamp.set_on(true)
	player.reset_physics_interpolation()


## The runner as this level plays them: the definition plus the rigged model scene built for it
## (scenes/characters/<id>.tscn carries the model, the animation library and the tree). The shared
## controller keeps working from a bare definition, so anything that does not attach a model still
## falls back to the placeholder.
func _runner_definition(source: CharacterDefinition) -> CharacterDefinition:
	if source == null:
		return null
	if source.model_scene != null:
		return source
	var path := "res://scenes/characters/%s.tscn" % source.id
	if not ResourceLoader.exists(path):
		return source
	var custom := source.duplicate() as CharacterDefinition
	custom.model_scene = load(path)
	return custom


func _spawn_anchor() -> Vector3:
	if Game.cli_flag("checkpoint") and director and director.has_checkpoint():
		var data := MissionSave.read_checkpoint(director.mission.id)
		var saved: Dictionary = data.get("transform", {})
		var pos: Array = saved.get("pos", [])
		if pos.size() == 3:
			return Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
	var key := String(AREAS.get(start_area, "drop"))
	var anchor: Variant = hooks.get(key)
	if anchor is Vector3:
		return anchor
	var drop: Variant = hooks.get("drop")
	return drop if drop is Vector3 else Vector3.ZERO


func _spawn_position() -> Vector3:
	# A run that came through the opening lands where the player actually brought the runner down:
	# the cinematic hands over the touchdown transform, not just "the drop zone". A debug entry or a
	# checkpoint has no cinematic spawn and uses the level's own anchors.
	var from_drop := Game.take_drop_spawn() and Game.spawn_set
	if from_drop:
		return Game.spawn_transform.origin + Vector3(0.0, 0.35, 0.0)
	return _spawn_anchor() + Vector3(0.0, 1.1, 0.0)


## Face the facility from the drop zone; face the way the level runs from anywhere else.
func _spawn_yaw() -> float:
	var target: Variant = hooks.get("entrance")
	var here := _spawn_anchor()
	if not (target is Vector3) or here.distance_to(target) < 2.0:
		return PI
	var to: Vector3 = (target as Vector3) - here
	return atan2(-to.x, -to.z)


# --- Mission world ------------------------------------------------------------------

func _build_mission_world() -> void:
	_mission_world = Node3D.new()
	_mission_world.name = "MissionWorld"
	add_child(_mission_world)
	_build_markers()
	_build_triggers()
	_build_checkpoints()
	_build_pickups()
	_build_ammo_pickups()
	_build_officer()
	_build_door()
	_build_vault()
	_build_lift()
	_build_charge()
	_build_extraction()
	_build_hacking()
	if spawn_enemies:
		_build_encounters()
	_build_pressure()


func _at(key: String, offset := Vector3.ZERO) -> Vector3:
	var anchor: Variant = hooks.get(key)
	if anchor is Vector3:
		return (anchor as Vector3) + offset
	return offset


func _marker(objective_id: StringName, key: String, kind := MissionMarker.Kind.WAYPOINT,
		offset := Vector3.ZERO, caption := "") -> MissionMarker:
	var mission_id: StringName = objective_id
	var definition: ObjectiveDefinition = director.mission.objective(mission_id) if director else null
	var marker := MissionMarker.new()
	marker.name = "Marker_%s" % mission_id
	marker.objective_id = mission_id
	marker.caption = caption if caption != "" else (definition.title if definition else String(mission_id))
	marker.kind = kind
	marker.color = Color("#ff6a1a") if kind == MissionMarker.Kind.ITEM else Color("#c8ff1e")
	marker.position = _at(key, offset)
	_mission_world.add_child(marker)
	_markers[mission_id] = marker
	return marker


func _build_markers() -> void:
	_marker(&"reach_facility", "entrance", MissionMarker.Kind.DOOR, Vector3(0.0, 2.4, 0.0))
	_marker(&"takedown_officer", "carrier", MissionMarker.Kind.WAYPOINT, Vector3(0.0, 2.0, 0.0))
	_marker(&"retrieve_chip", "carrier", MissionMarker.Kind.ITEM, Vector3(0.0, 1.2, 0.0),
			"ID CHIP  //  WD-00")
	_marker(&"sector_clearance", "gate_door", MissionMarker.Kind.DOOR, Vector3(0.0, 2.6, 0.0))
	_marker(&"descend_levels", "industrial", MissionMarker.Kind.WAYPOINT, Vector3(0.0, 2.2, 0.0))
	_marker(&"sector_clearance", "vault_gate", MissionMarker.Kind.DOOR, Vector3(0.0, 2.4, 0.0))
	_marker(&"bomb_chamber", "chamber", MissionMarker.Kind.WAYPOINT, Vector3(0.0, 2.2, 0.0))
	_marker(&"retrieve_bomb", "bomb", MissionMarker.Kind.ITEM, Vector3(0.0, 1.2, 0.0))
	var exit := _marker(&"extraction", "extraction", MissionMarker.Kind.EXIT, Vector3(0.0, 2.0, 0.0))
	exit.persist_after_complete = false
	_marker(&"duty_log", "facility_l0", MissionMarker.Kind.WAYPOINT, Vector3(-6.0, 2.0, 0.0))


func _build_triggers() -> void:
	_trigger(&"reach_facility", _at("entrance", Vector3(0.0, 1.0, 0.0)), 8.0)
	_trigger(&"bomb_chamber", _at("chamber", Vector3(0.0, 1.0, 4.0)), 7.0)
	for key in ["sector_b", "industrial", "deep_service"]:
		_descend_trigger(_at(key, Vector3(0.0, 1.0, 0.0)))
	_trigger(&"bomb_chamber", _at("chamber", Vector3(0.0, 1.0, 2.0)), 5.0)
	_report_terminal(&"duty_log", _at("facility_l0", Vector3(-6.0, 0.9, -1.0)))


func _trigger(objective_id: StringName, at: Vector3, radius: float) -> MissionTrigger:
	var area := MissionTrigger.new()
	area.name = "Trigger_%s" % objective_id
	area.objective_id = objective_id
	area.mode = MissionTrigger.Mode.REPORT
	# A trigger the runner crosses before its objective is live stays armed: the report is refused
	# by the mission graph, not spent by the volume.
	area.once = false
	area.position = at
	area.add_child(_sphere_shape(radius))
	_mission_world.add_child(area)
	return area


func _descend_trigger(at: Vector3) -> MissionTrigger:
	var area := MissionTrigger.new()
	area.name = "Trigger_descend_%d" % int(at.y)
	area.objective_id = &"descend_levels"
	area.mode = MissionTrigger.Mode.PROGRESS
	area.count = 1
	area.position = at
	area.add_child(_sphere_shape(7.0))
	_mission_world.add_child(area)
	return area


func _report_terminal(objective_id: StringName, at: Vector3) -> ReportInteractable:
	var terminal := ReportInteractable.new()
	terminal.name = "Terminal_%s" % objective_id
	terminal.objective_id = objective_id
	terminal.display = "DUTY LOG  //  WD-00 SHIFT"
	terminal.confirmation = "SHIFT RECORD SPLICED"
	terminal.position = at
	var screen := MeshInstance3D.new()
	var panel := BoxMesh.new()
	panel.size = Vector3(0.5, 0.7, 0.08)
	screen.mesh = panel
	screen.position = Vector3(0.0, 0.55, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#22e0d6")
	material.emission_enabled = true
	material.emission = Color("#22e0d6")
	material.emission_energy_multiplier = 2.4
	screen.material_override = material
	terminal.add_child(screen)
	terminal.add_child(_sphere_shape(0.9, Vector3(0.0, 0.5, 0.0)))
	_mission_world.add_child(terminal)
	return terminal


func _sphere_shape(radius: float, at := Vector3.ZERO) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	shape.position = at
	return shape


func _build_checkpoints() -> void:
	_checkpoint(&"apron", "APRON", _at("entrance", Vector3(0.0, 1.0, 4.0)))
	_checkpoint(&"sec02", "SEC-02", _at("sector_b", Vector3(0.0, 1.0, 0.0)))
	_checkpoint(&"service", "SERVICE DECK", _at("deep_service", Vector3(0.0, 1.0, 0.0)))
	_checkpoint(&"vault", "SECURE DECK", _at("deep_secure", Vector3(0.0, 1.0, 0.0)))


func _checkpoint(tag: StringName, display: String, at: Vector3) -> CheckpointZone:
	var zone := CheckpointZone.new()
	zone.name = "Checkpoint_%s" % tag
	zone.tag = tag
	zone.display = display
	zone.position = at
	zone.add_child(_sphere_shape(3.2))
	_mission_world.add_child(zone)
	return zone


func _pickup(scene: PackedScene, at: Vector3, kind: PickupItem.Kind, id: StringName, caption: String,
		objective_id: StringName = &"") -> PickupItem:
	var node := scene.instantiate() as PickupItem
	node.position = at
	node.kind = kind
	node.shard_id = id if kind == PickupItem.Kind.SHARD else &""
	node.item_id = id if kind != PickupItem.Kind.SHARD and kind != PickupItem.Kind.CHIP else &""
	node.caption = caption
	node.objective_id = objective_id
	_mission_world.add_child(node)
	return node


func _build_pickups() -> void:
	# Data shards: one per region, so the optional collect objective spans the whole level.
	for entry in [
		[&"shard_drop", "drop", Vector3(2.2, 0.4, -1.6)],
		[&"shard_marsh", "marsh", Vector3(1.6, 0.4, 0.0)],
		[&"shard_atrium", "facility_l0", Vector3(4.0, 0.4, -3.0)],
		[&"shard_boiler", "industrial", Vector3(-3.0, 0.5, 2.0)],
		[&"shard_service", "deep_service", Vector3(6.0, 0.5, 1.0)],
		[&"shard_vault", "deep_secure", Vector3(6.0, 0.5, -2.0)],
	]:
		var shard := _pickup(SHARD, _at(String(entry[1]), entry[2] as Vector3),
				PickupItem.Kind.SHARD, entry[0] as StringName, "SECTOR LOG",
				&"data_shards")
		shard.name = String(entry[0])
	for entry in [
		["entrance", Vector3(-4.2, 0.4, 2.2)],
		["sector_b", Vector3(3.6, 0.4, 1.8)],
		["chamber", Vector3(-3.2, 0.4, -1.6)],
		["deep_service", Vector3(-2.0, 0.4, 1.0)],
		["deep_secure", Vector3(2.4, 0.4, 1.6)],
	]:
		_pickup(MEDKIT, _at(String(entry[0]), entry[1] as Vector3), PickupItem.Kind.MEDKIT,
				&"medkit", "M-2")


## Magazines along the intended route, straight out of the plan resource: the level thread moves a
## pickup by editing the plan's anchor and offset, never this file.
func _build_ammo_pickups() -> void:
	var plan: AmmoPlan = ammo_plan if ammo_plan else load(AMMO_PLAN_PATH) as AmmoPlan
	if plan == null:
		return
	var placed := 0
	for entry in plan.placements():
		var anchor := String(entry.anchor)
		if not hooks.has(anchor):
			push_warning("AmmoPlan: no anchor %s for a %s magazine" % [anchor, entry.label()])
			continue
		var node := MAGAZINE.instantiate() as MagazinePickup
		node.name = "Ammo_%s_%02d" % [String(entry.ammo_type()), placed]
		node.ammo_type = entry.ammo_type()
		node.count = entry.rounds
		node.source = &"placed"
		node.lifetime = 0.0
		node.position = _at(anchor, entry.offset)
		_mission_world.add_child(node)
		placed += 1


func _build_officer() -> void:
	_officer = _spawn_enemy(ARCH_OFFICER, _at("carrier", Vector3(0.0, 0.05, 0.0)), 0.6)
	if _officer == null:
		return
	_officer.name = "Officer_WD00"
	_chip = _pickup(CHIP, _at("carrier", Vector3(0.0, 0.35, 0.0)), PickupItem.Kind.CHIP,
			&"chip", "CAPTAIN CHIP // WD-00", &"retrieve_chip")
	_chip.name = "Chip_WD00"
	_chip.visible = false
	_chip.set_available(false)
	if _officer.has_signal(&"died"):
		_officer.died.connect(_on_officer_down)
	if player and player.has_node(^"Combat"):
		var combat := player.get_node(^"Combat")
		if combat.has_signal(&"takedown_performed"):
			combat.takedown_performed.connect(_on_takedown)
		if combat.has_signal(&"id_chip_collected"):
			combat.id_chip_collected.connect(_on_chip_collected)


## The carrier is down: the chip comes off the body and the takedown objective is satisfied,
## whether the runner put him down with the blade, the dagger or a magazine.
func _on_officer_down(_agent: EnemyAgent) -> void:
	if _chip:
		_chip.visible = true
		_chip.set_available(true)
	if director:
		director.report(&"takedown_officer")


func _on_takedown(target: Node) -> void:
	if director == null:
		return
	director.post_message("TAKEDOWN // WARDEN DOWN", &"accepted")
	director.register_takedown(&"takedown_officer" if target == _officer else &"")


func _on_chip_collected(chip_id: StringName) -> void:
	if director == null:
		return
	if not director.belt.has_item(BeltInventory.ITEM_CHIP):
		director.belt.add_item(BeltInventory.ITEM_CHIP)
		director.post_message("ID CHIP RECOVERED // %s" % String(chip_id).to_upper(), &"accepted")
		director.report(&"retrieve_chip")
		director.belt_changed.emit()


func _build_door() -> void:
	_door = SECTOR_DOOR.instantiate() as SectorDoor
	_door.name = "SectorDoor"
	_door.required_clearance = 2
	_door.objective_id = &"sector_clearance"
	_door.position = _at("gate_door", Vector3(0.0, 0.0, 0.0))
	_door.rotation.y = -PI * 0.5
	_mission_world.add_child(_door)


## The secure deck's lock: the same sector airlock the mission already uses, set two decks below
## the surface and wired to the same T2 chip. The ID is what opens the way to the charge.
func _build_vault() -> void:
	var anchor: Variant = hooks.get("vault_gate")
	if not (anchor is Vector3):
		return
	var door := SECTOR_DOOR.instantiate() as SectorDoor
	door.name = "VaultDoor"
	door.required_clearance = 2
	door.clearance_label = "T2 // VAULT 02"
	door.room_code = "U2-VAULT"
	door.objective_id = &"sector_clearance"
	door.position = anchor
	door.rotation.y = -PI * 0.5
	_mission_world.add_child(door)
	_vault = door


## The service lift: yard, core deck and service deck, called from any landing.
func _build_lift() -> void:
	var anchor: Variant = hooks.get("lift_shaft")
	if not (anchor is Vector3):
		return
	_lift = ServiceLift.new()
	_lift.name = "ServiceLift"
	_lift.position = anchor
	_mission_world.add_child(_lift)


func _build_charge() -> void:
	_bomb = BOMB.instantiate() as CarryableBomb
	_bomb.name = "BreachCharge"
	_bomb.objective_id = &"retrieve_bomb"
	_bomb.position = _at("bomb", Vector3(0.0, 0.0, 0.0))
	_mission_world.add_child(_bomb)


func _build_extraction() -> void:
	_extraction = ExtractionZone.new()
	_extraction.name = "ExtractionPad"
	_extraction.objective_id = &"extraction"
	_extraction.required_item = &"bomb"
	_extraction.hold_seconds = 14.0
	_extraction.position = _at("extraction", Vector3(0.0, 0.6, 0.0))
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 3.6
	cylinder.height = 3.0
	shape.shape = cylinder
	_extraction.add_child(shape)
	_extraction.add_child(_pad_ring())
	_mission_world.add_child(_extraction)


func _pad_ring() -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = "PadRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 3.1
	torus.outer_radius = 3.5
	ring.mesh = torus
	ring.position = Vector3(0.0, -0.55, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#c8ff1e")
	material.emission_enabled = true
	material.emission = Color("#c8ff1e")
	material.emission_energy_multiplier = 2.6
	ring.material_override = material
	return ring


func _build_hacking() -> void:
	_network = HackNetwork.new()
	_network.name = "HackNetwork"
	_network.auto_link_radius = 46.0
	_mission_world.add_child(_network)
	_hackable(&"sec_reader", HackTypes.Kind.DOOR, &"A", "SEC-02 READER",
			_at("gate_door", Vector3(0.0, 1.4, 0.6)), _door)
	_hackable(&"atrium_cam", HackTypes.Kind.CCTV, &"A", "ATRIUM CAM 02",
			_at("facility_l0", Vector3(0.0, 3.2, 0.0)), null)
	_hackable(&"grid_l1", HackTypes.Kind.GRID, &"B", "L1 LIGHT GRID",
			_at("sector_b", Vector3(-2.0, 2.2, 0.0)), null)
	_network.refresh()
	if player and _is_netrunner():
		var rig := HackerRig.new()
		rig.name = "HackingRig"
		player.add_child(rig)


func _hackable(id: StringName, kind: int, sector: StringName, label: String, at: Vector3,
		receiver: Node) -> HackableNode:
	var node := HackableNode.new()
	node.name = "Hackable_%s" % id
	node.node_id = String(id)
	node.kind = kind
	node.sector = sector
	node.label = label
	node.position = at
	if kind == HackTypes.Kind.DOOR:
		# A reader is a quiet, quick job: the deck opens the sector without a coin-flip.
		var reader := HackDefinition.for_kind(kind)
		reader.seconds = 1.2
		reader.risk = 0.0
		node.definition = reader
	_mission_world.add_child(node)
	if receiver:
		# The node resolves its receiver in _ready, so it is handed the object as well as the path.
		node.receiver_path = node.get_path_to(receiver)
		node.receiver = receiver
	var lamp := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.12, 0.12, 0.12)
	lamp.mesh = box
	node.add_child(lamp)
	node.set_meta(&"lamp", lamp)
	return node


func _is_netrunner() -> bool:
	return Game.selected != null and Game.selected.role == "NETRUNNER"


# --- Encounters ---------------------------------------------------------------------

func _build_encounters() -> void:
	_fight(&"approach", "MARSH APPROACH", [
		[ARCH_SCOUT, _at("marsh", Vector3(-5.0, 0.05, 2.0)), 0.4],
		[ARCH_SCOUT, _at("marsh", Vector3(6.0, 0.05, -1.0)), -1.2],
	])
	_fight(&"atrium", "ATRIUM", [
		[ARCH_GUNNER, _at("facility_l0", Vector3(5.0, 0.05, 3.0)), 1.4],
		[ARCH_SCOUT, _at("facility_l0", Vector3(-5.0, 0.05, 2.0)), -1.0],
		[ARCH_SCOUT, _at("facility_l0", Vector3(0.0, 0.05, -5.0)), 0.0],
	])
	_fight(&"sec02", "SEC-02 CORRIDOR", [
		[ARCH_MARKSMAN, _at("sector_b", Vector3(6.0, 0.05, 4.0)), 2.2],
		[ARCH_SCOUT, _at("sector_b", Vector3(-4.0, 0.05, 5.0)), -0.6],
	])
	_fight(&"boiler", "BOILER DECK", [
		[ARCH_GUNNER, _at("chamber", Vector3(4.0, 0.05, 3.0)), 2.0],
		[ARCH_MARKSMAN, _at("chamber", Vector3(-4.0, 0.05, 3.0)), -1.8],
	])
	# Warden posted above the service gate: the fence walkway is a firing position, and the
	# runner who climbs it arrives on the guard's own deck.
	_fight(&"fence_walk", "FENCE WALK", [
		[ARCH_MARKSMAN, _at("fence_walk", Vector3(1.5, -0.05, 0.5)), PI],
		[ARCH_SCOUT, _at("compound_gate", Vector3(2.0, 0.05, 2.5)), -0.4],
	])
	_fight(&"yard", "GATE YARD", [
		[ARCH_SCOUT, _at("yard", Vector3(3.0, 0.05, 2.0)), 1.1],
		[ARCH_GUNNER, _at("motor_door", Vector3(-2.0, 0.05, -1.0)), -0.8],
	])
	_fight(&"service_deck", "SERVICE DECK", [
		[ARCH_GUNNER, _at("pump_hall", Vector3(2.0, 0.05, 2.0)), 2.4],
		[ARCH_SCOUT, _at("deep_service", Vector3(6.0, 0.05, 1.0)), -1.2],
	])
	_fight(&"secure_deck", "SECURE DECK", [
		[ARCH_MARKSMAN, _at("containment", Vector3(3.0, 0.05, 2.0)), 2.8],
		[ARCH_GUNNER, _at("containment", Vector3(-3.0, 0.05, -2.0)), -0.6],
	])


func _fight(id: StringName, display: String, units: Array) -> EncounterTracker:
	var tracker := EncounterTracker.new()
	tracker.name = "Encounter_%s" % id
	tracker.encounter_id = id
	tracker.display = display
	# Units are parented before the tracker enters the tree, so EncounterTracker._ready counts them.
	for i in units.size():
		var entry: Array = units[i]
		var agent := _spawn_enemy(entry[0] as EnemyArchetype, entry[1] as Vector3, float(entry[2]),
				tracker, "Unit_%d" % i)
		if agent == null:
			continue
		tracker.units.append(tracker.get_path_to(agent))
		if agent.has_signal(&"died"):
			agent.died.connect(_on_enemy_died)
	_mission_world.add_child(tracker)
	_trackers.append(tracker)
	return tracker


func _spawn_enemy(archetype: EnemyArchetype, at: Vector3, yaw: float, parent: Node = null,
		unit_name := "") -> EnemyAgent:
	var agent := ENEMY.instantiate() as EnemyAgent
	if agent == null:
		return null
	agent.archetype = archetype
	if unit_name != "":
		agent.name = unit_name
	agent.position = at
	agent.rotation.y = yaw
	(parent if parent else _mission_world).add_child(agent)
	if agent.is_inside_tree():
		agent.global_position = at
	_enemies.append(agent)
	return agent


func _on_enemy_died(agent: EnemyAgent) -> void:
	kills += 1
	var director := MissionDirector.find(self)
	for tracker in _trackers:
		tracker.notify_defeated(agent)
	if agent == _officer and _chip:
		_chip.visible = true
		_chip.set_available(true)
	if director:
		director.post_message("WARDEN DOWN // %02d" % kills, &"info")


## Answers the extraction pad's pressure beats with the real WARDEN archetypes.
func _build_pressure() -> void:
	_spawner = Node3D.new()
	_spawner.name = "PressureSpawner"
	_spawner.set_script(load("res://scripts/mission/pressure_spawner.gd"))
	_spawner.set(&"unit_scene", ENEMY)
	_spawner.set(&"wave_sizes", [2, 2, 3])
	_mission_world.add_child(_spawner)


# --- Wiring -------------------------------------------------------------------------

func _wire_mission() -> void:
	director.mission_started.connect(_on_mission_started)
	director.mission_finished.connect(_on_mission_finished)
	director.message_posted.connect(_on_message)
	director.objective_changed.connect(_on_objective_changed)
	director.carrying_changed.connect(_on_carrying_changed)
	director.extraction_changed.connect(_on_extraction_changed)
	director.belt_changed.connect(_on_belt_changed)
	director.health_changed.connect(_on_health_changed)
	director.checkpoint_saved.connect(_on_checkpoint)
	# The interact prompt ("hold to seal", "take the chip") comes from the mission graph; the runner
	# HUD owns the prompt panel, so the level forwards it rather than a second HUD drawing its own.
	director.prompt_changed.connect(_on_prompt)
	if _pause and _pause.has_signal(&"resumed"):
		_pause.resumed.connect(_on_resumed)
	_bind_combat_health()
	# The director already owns the heal key, so the level must not answer it as well: one press
	# spends one kit.
	director.fallback_transform = Transform3D(Basis(Vector3.UP, _spawn_yaw()),
			_spawn_anchor() + Vector3(0.0, 1.1, 0.0))
	director.has_fallback = true
	# The map's fog is per run: cleared here, restored below only when this entry is a continue.
	MapReveal.reset()
	_apply_continue_point()
	_sync_map()
	if Game.cli_flag("debug"):
		director.debug_enabled = true


## The mission's health model takes over the runner's real combat health, so the HUD, the medkit
## and the death path all speak about the same body.
## The combat kit builds itself deferred, after the controller has its model; the bind waits for it.
## A restart and `checkpoint=1` both re-enter at the saved continue point, with the mission graph
## and the belt the runner had, instead of only standing them on the saved transform.
func _apply_continue_point() -> void:
	if director == null:
		return
	if Game.take_resume_checkpoint() or Game.cli_flag("checkpoint"):
		director.load_checkpoint()


func _late_wiring() -> void:
	if not is_inside_tree():
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	# Emitters are built with the level, so the particle budget has to be re-applied once they exist.
	DropSettings.apply_particle_budget()
	_bind_combat_health()
	_build_vision()


## The visor is suit technology, so every runner gets it: the thermal rig, the light tube and the
## scan pulse come with `VisionRig` and report to the HUD. Machinery the heat pass should show warm
## is tagged here rather than inside the rig, so a level-thread adds a group and nothing else.
func _build_vision() -> void:
	if player == null or player.has_node(^"VisionRig"):
		return
	var rig := VisionRig.new()
	rig.name = "VisionRig"
	player.add_child(rig)
	for node in [_lift, _door, _vault, _bomb]:
		if node is Node3D and not node.is_in_group(&"thermal_machinery"):
			node.add_to_group(&"thermal_machinery")


func _bind_combat_health() -> void:
	if director == null or player == null:
		return
	var combat := player.get_node_or_null(^"Combat")
	if combat == null:
		return
	var health: HealthComponent = combat.get(&"health")
	if health == null:
		return
	director.bridge.bind_component(health)
	if combat.has_signal(&"died"):
		combat.died.connect(_on_player_died)
	if combat.has_signal(&"hit_confirmed"):
		combat.hit_confirmed.connect(_on_hit_confirmed)
	var gun: Node = combat.get(&"gun")
	if gun and gun.has_signal(&"fired"):
		gun.fired.connect(_on_shot_fired)
	# The ammunition readout is fed by the same signal the gun already emits, so a magazine pickup
	# shows on the HUD the frame it lands.
	if _hud:
		_hud.bind_ammo(combat)


func _bind_hud() -> void:
	if player == null:
		return
	_hud.bind_player(player)
	if director:
		_on_objective_changed(&"", MissionState.State.LOCKED)
		_hud.set_belt(_belt_slots())


func _on_mission_started() -> void:
	if _hud:
		_hud.set_zone("// 01  //  DROP  -  FIELD", "SECTOR ENTRY")
		_hud.set_state(&"contained")


func _on_message(text: String, tone: StringName) -> void:
	if _hud:
		_hud.push_callout(text, tone)
	if tone == &"alarm" and _hud:
		_hud.set_state(&"unleashed")


func _on_prompt(text: String) -> void:
	if _hud:
		_hud.set_prompt(text)


func _on_objective_changed(_id: StringName, state: int) -> void:
	if _hud == null or director == null:
		return
	var list: Array[Dictionary] = []
	var focus := &""
	for definition in director.mission.objectives:
		var objective_state := director.state.state_of(definition.id)
		if definition.optional and objective_state == MissionState.State.LOCKED:
			continue
		list.append({
			"id": String(definition.id),
			"text": definition.title,
			"state": _state_word(objective_state),
			"meta": definition.kind_label(),
		})
		if focus == &"" and objective_state == MissionState.State.ACTIVE:
			focus = definition.id
	_hud.set_objectives(list)
	_sync_map()
	if focus != &"":
		var definition := director.mission.objective(focus)
		if definition:
			_hud.set_zone("// %s  //  %s" % [definition.code(director.mission.index_of(focus) + 1),
					definition.title], definition.kind_label())


func _state_word(state: int) -> StringName:
	match state:
		MissionState.State.ACTIVE:
			return &"active"
		MissionState.State.COMPLETE:
			return &"complete"
		MissionState.State.FAILED:
			return &"failed"
		_:
			return &"locked"


func _on_carrying_changed(carrying: bool) -> void:
	if _hud == null or director == null:
		return
	var label := director.carry_profile.display_name if director.carry_profile else "CHARGE"
	_hud.set_carry(label, carrying)


func _on_extraction_changed(progress: float, _remaining: float) -> void:
	if _hud:
		_hud.set_extraction(progress, progress > 0.0)


func _on_belt_changed() -> void:
	if _hud and director:
		_hud.set_belt(_belt_slots())
	# The results row reads used / carried: the belt's high-water mark is what the runner ever held.
	if director:
		medkits_found = maxi(medkits_found, director.belt.medkits)


func _on_health_changed(health: float, max_health: float, shield: float) -> void:
	if _hud == null:
		return
	var ratio := clampf(health / maxf(max_health, 0.001), 0.0, 1.0)
	_hud.set_vitals(ratio, int(round(shield / 10.0)), 4)
	if health <= 0.0:
		_hud.set_state(&"unleashed")


func _on_checkpoint(tag: StringName) -> void:
	if _pause and _pause.has_method(&"set_checkpoint"):
		_pause.call(&"set_checkpoint", tag)


func _on_resumed() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_shot_fired(_definition: Variant = null) -> void:
	shots += 1


func _on_hit_confirmed(result: Dictionary) -> void:
	hits += 1
	# The zone is a DamageInfo.Zone enum, not a string: a string cast here aborted the handler on
	# every hit that landed, so no run ever counted a headshot.
	if int(result.get(&"zone", -1)) == DamageInfo.Zone.HEAD:
		headshots += 1


func _on_player_died() -> void:
	# The mission director owns the respawn; the overlay has nothing to flash for it.
	pass


# --- Extraction, results -------------------------------------------------------------

func _on_mission_finished(stats: Dictionary) -> void:
	if finished:
		return
	finished = true
	if director and director.player:
		director.player.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ScreenNav.last_result = result_payload(stats)
	if results_delay <= 0.0:
		_open_results()
		return
	var timer := get_tree().create_timer(results_delay)
	timer.timeout.connect(_open_results)


func _open_results() -> void:
	if not is_inside_tree():
		return
	ScreenNav.return_path = ScreenNav.BRIEFING
	ScreenNav.go(ScreenNav.RESULTS)


## The results screen's rows, from the run that just happened. Nothing here is a sample.
func result_payload(stats: Dictionary) -> Dictionary:
	var required := 0
	var complete := 0
	var optional := 0
	var optional_done := 0
	if director:
		for definition in director.mission.objectives:
			var state := director.state.state_of(definition.id)
			if definition.optional:
				optional += 1
				if state == MissionState.State.COMPLETE:
					optional_done += 1
				continue
			required += 1
			if state == MissionState.State.COMPLETE:
				complete += 1
	var accuracy := 0.0 if shots == 0 else clampf(float(hits) / float(shots), 0.0, 1.0)
	var medkits_used := int(stats.get("medkits_used", 0))
	return {
		"mission": String(stats.get("codename", "DROP 01")),
		"title": String(stats.get("title", "SALT VAULT")),
		"outcome": "extraction complete",
		"time": float(stats.get("time", 0.0)),
		"objectives": [complete, required],
		"hostiles": kills,
		"accuracy": accuracy,
		"headshots": headshots,
		"collectibles": [int(stats.get("shards", 0)), int(stats.get("shard_total", 0))],
		"medkits": [medkits_used, maxi(medkits_found, medkits_used)],
		"damage": int(round(float(stats.get("damage_taken", 0.0)))),
		"optional": [optional_done, optional],
		"deaths": int(stats.get("deaths", 0)),
		"rank": _rank(float(stats.get("time", 0.0)), complete, required, medkits_used),
	}


func _rank(seconds: float, complete: int, required: int, medkits_used: int) -> String:
	if required > 0 and complete < required:
		return "C"
	var score := 100.0
	score -= maxf(seconds - 600.0, 0.0) / 24.0
	score -= float(medkits_used) * 5.0
	score -= float(kills) * 0.0
	if score >= 88.0:
		return "S"
	if score >= 74.0:
		return "A"
	if score >= 58.0:
		return "B"
	return "C"


# --- Debug ---------------------------------------------------------------------------

func _apply_debug_objective() -> void:
	if director == null:
		return
	var id := Game.cli_value("objective", "")
	if id != "":
		director.debug_enabled = true
		director.debug_force_objective(StringName(id), MissionState.State.ACTIVE)


# --- Frame ---------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if player and player.global_position.y < kill_height:
		_respawn()
	if player == null or hold_area_lighting:
		return
	apply_area_environment(player.global_position)


## The exterior/interior split is a function of where the viewer is, so the capture camera and the
## runner share one rule and a still can never show an interior under the exterior preset.
func apply_area_environment(at: Vector3) -> void:
	if _world_env == null:
		return
	var local := at - LevelParts.FACILITY_ORIGIN
	# Underground (below the yard) or inside one of the works' buildings: the compound's yards
	# stay in the exterior preset. The test band widens by `HYSTERESIS` once the interior preset is
	# in force: standing exactly on a threshold while the body idles would otherwise flip the
	# environment and the sun every frame, and a whole-frame flash reads as the floor strobing.
	var slack := HYSTERESIS if _inside else 0.0
	var underground := local.y < -1.0 - slack
	var in_works := local.y < 1.5 + slack and local.x > -0.5 - slack and local.x < 36.5 + slack \
			and local.z > -0.5 - slack and local.z < 32.5 + slack
	var in_annex := local.y < 1.5 + slack and ((local.x > -32.5 - slack and local.x < -11.5 + slack \
			and local.z > -0.5 - slack and local.z < 20.5 + slack) or (local.x > 43.5 - slack \
			and local.x < 64.5 + slack and local.z > -0.5 - slack and local.z < 20.5 + slack))
	var inside := underground or in_works or in_annex
	if inside != _inside:
		_inside = inside
		_world_env.environment = _interior_env if inside else _exterior_env
		if _sun:
			_sun.visible = not inside
		# Every WorldEnvironment in the level takes the same resource: the preset scene brings one
		# and the assembled world can bring another, and only one of them ends up driving the frame.
		for node in _world_envs:
			node.environment = _world_env.environment
		if _hud:
			_hud.set_lighting_name("Facility interior" if inside else "Island exterior")


## Which preset the level is rendering under, for the suites and the capture rig.
func area_is_interior() -> bool:
	return _inside


func active_environment() -> Environment:
	return _world_env.environment if _world_env else null


func _respawn() -> void:
	if director and director.player:
		director.respawn_now()
		return
	player.global_position = _spawn_position()
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause") and _hud and _hud.map_open():
		_hud.set_map_open(false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"pause") and _pause and _pause.has_method(&"open"):
		_pause.call(&"open")
		get_viewport().set_input_as_handled()
	elif _hud and not _is_netrunner() and InputMap.has_action(&"tablet") \
			and event.is_action_pressed(&"tablet"):
		# On a pad, the sheet is the tablet: BACK brings it up for the two runners who have no
		# cyberdeck. Neuromancer's BACK belongs to his rig, so he keeps the keyboard key.
		_hud.toggle_map()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"facility_map") and _hud:
		_hud.toggle_map()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"objective_log") and _hud:
		_hud.toggle_objectives()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"debug_cycle_environment"):
		apply_preset((_preset_index + 1) % PRESETS.size())
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Everything the facility map draws that the level owns: the works' own origin, the live clearance
## doors (so a gate on the sheet states the clearance the door actually enforces), the objective
## waypoints the mission is on, every pickup the level placed, and the extraction pad. The plan's
## rooms come from `FacilityPlan`, which quotes the layout constants the geometry is built with.
func _sync_map() -> void:
	if _hud == null:
		return
	var map := _hud.map_node()
	if map == null:
		return
	var waypoints: Array[Dictionary] = []
	if director:
		for definition in director.mission.objectives:
			if director.state.state_of(definition.id) != MissionState.State.ACTIVE:
				continue
			var marker: MissionMarker = _markers.get(definition.id)
			if marker == null:
				continue
			waypoints.append({"position": marker.global_position, "kind": &"objective",
					"label": short_label(definition.title)})
	var gates: Array[Dictionary] = []
	for door: SectorDoor in [_door, _vault]:
		if door == null:
			continue
		gates.append({"id": StringName(door.name), "position": door.global_position,
				"clearance": door.required_clearance, "title": door.clearance_label})
	var amenities: Array[Dictionary] = []
	for node in _mission_world.get_children():
		var item := node as PickupItem
		if item == null:
			continue
		amenities.append({"id": StringName(item.name), "position": item.global_position,
				"kind": _amenity_kind(item.kind)})
	map.set_world({
		"origin": hooks.get("origin", Vector3.ZERO),
		"gates": gates,
		"amenities": amenities,
		"extraction": _extraction.global_position if _extraction else Vector3(INF, INF, INF),
		"waypoints": waypoints,
	})


## A waypoint's label as the map has room for it: the objective's own words, cut at the first
## clause so a long mission line does not run across the sheet.
func short_label(title: String) -> String:
	var text := title.to_upper()
	for separator in [" // ", " - ", "  "]:
		if text.find(separator) > 0:
			text = text.substr(0, text.find(separator))
	return text.substr(0, 18)


func _amenity_kind(kind: PickupItem.Kind) -> StringName:
	match kind:
		PickupItem.Kind.SHARD:
			return &"shard"
		PickupItem.Kind.MAGAZINE:
			return &"magazine"
		PickupItem.Kind.CHIP:
			return &"chip"
		_:
			return &"medkit"


## The runner HUD's belt strip: one entry per belt item, in the order the belt holds them.
func _belt_slots() -> Array:
	var out: Array = []
	if director == null:
		return out
	var belt := director.belt
	for id in belt.item_ids():
		var item_id := StringName(id)
		out.append({"kind": item_id, "count": belt.item_count(item_id)})
	if belt.medkits > 0:
		out.append({"kind": &"medkit", "count": belt.medkits})
	if belt.shards.size() > 0:
		out.append({"kind": &"shard", "count": belt.shards.size()})
	return out


## An anchor of the level by its hook name, lifted to standing height. The debug entry and the
## flow test use it to stand somewhere real without a walk-on.
func spawn_point(key: String) -> Vector3:
	return _at(key, Vector3(0.0, 1.1, 0.0))


## Test and capture hook: the live mission director, once the level has been assembled.
func mission() -> MissionDirector:
	return director


func extraction_zone() -> ExtractionZone:
	return _extraction


func officer() -> EnemyAgent:
	return _officer


func charge() -> CarryableBomb:
	return _bomb


func vault_door() -> SectorDoor:
	return _vault


func lift() -> ServiceLift:
	return _lift


func trackers() -> Array[EncounterTracker]:
	return _trackers
