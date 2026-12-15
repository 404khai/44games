## Builds the mission test bed: a placeholder vault that runs the whole objective chain from the
## apron to extraction, for testing and for the recorded systems demo.
## Run: tools/run_tool.sh build_mission_test
extends RefCounted

const OUT := "res://scenes/mission/mission_test_level.tscn"
const LEVEL_SCRIPT := "res://scripts/mission/mission_test_level.gd"
const DOOR := preload("res://scenes/mission/sector_door.tscn")
const BOMB := preload("res://scenes/mission/bomb_cradle.tscn")
const MEDKIT := preload("res://scenes/mission/pickup_medkit.tscn")
const CHIP := preload("res://scenes/mission/pickup_chip.tscn")
const SHARD := preload("res://scenes/mission/pickup_shard.tscn")
const HUD := preload("res://scenes/ui/hud.tscn")
const PAUSE := preload("res://scenes/ui/pause_menu.tscn")
const GUNNER := preload("res://assets/characters/enemies/gunner/gunner.glb")
const OFFICER := preload("res://assets/characters/enemies/id_officer/id_officer.glb")
const CRATE_STD := preload("res://assets/props/crate_std/crate_std.glb")
const CRATE_TALL := preload("res://assets/props/crate_tall/crate_tall.glb")

const MAT_CONCRETE := preload("res://materials/gb_concrete.tres")
const MAT_HULL := preload("res://materials/gb_hull_white.tres")
const MAT_GRAPHITE := preload("res://materials/gb_graphite.tres")
const MAT_HAZARD := preload("res://materials/gb_hazard.tres")
const MAT_ACID := preload("res://materials/gb_signal_acid.tres")
const MAT_COBALT := preload("res://materials/gb_cobalt.tres")
const MAT_ORANGE := preload("res://materials/gb_safety_orange.tres")
const MAT_RED := preload("res://materials/gb_signal_alarm_red.tres")
const FONT_MONO := preload("res://assets/ui/fonts/SpaceMono-Bold.ttf")
const FONT_DISPLAY := preload("res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf")

var root: Node3D


func run() -> int:
	root = Node3D.new()
	root.name = "MissionTestLevel"
	root.set_script(load(LEVEL_SCRIPT))
	_spawn_point()
	_apron()
	_facility()
	_door()
	_deck_one()
	_deck_two()
	_deck_three()
	_extraction()
	_pressure()
	_markers()
	_checkpoints()
	_ui()
	_own(root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		printerr("mission test: pack failed (%d)" % err)
		return 1
	err = ResourceSaver.save(packed, OUT)
	if err != OK:
		printerr("mission test: save failed (%d)" % err)
		return 1
	print("mission test level written: %s" % OUT)
	return 0


# --- Shell of the level -------------------------------------------------------

func _spawn_point() -> void:
	var marker := Marker3D.new()
	marker.name = "SpawnPoint"
	marker.position = Vector3(0.0, 0.25, 48.0)
	root.add_child(marker)


func _apron() -> void:
	var apron := _group("Apron")
	_box(apron, "Slab", Vector3(52.0, 0.6, 40.0), Vector3(0.0, -0.3, 38.0), MAT_CONCRETE)
	_box(apron, "WallEast", Vector3(1.0, 2.4, 40.0), Vector3(26.0, 1.2, 38.0), MAT_HULL)
	_box(apron, "WallWest", Vector3(1.0, 2.4, 40.0), Vector3(-26.0, 1.2, 38.0), MAT_HULL)
	_box(apron, "WallSouth", Vector3(52.0, 2.4, 1.0), Vector3(0.0, 1.2, 58.0), MAT_HULL)
	_box(apron, "PadRailWest", Vector3(0.4, 0.5, 9.0), Vector3(-22.0, 0.25, 40.0), MAT_HAZARD)
	_box(apron, "PadRailEast", Vector3(0.4, 0.5, 9.0), Vector3(-10.0, 0.25, 40.0), MAT_HAZARD)
	_label(apron, "Label_DROP_01", "DROP 01 // NORTH APRON", Vector3(0.0, 3.4, 56.5),
			Vector3(0.0, 0.0, 0.0), FONT_DISPLAY, 220, 0.02, Color("#e6e8e3"))
	_label(apron, "Label_EXTRACTION", "EXTRACTION  EXT.01", Vector3(-16.0, 2.6, 46.0),
			Vector3(0.0, 0.0, 0.0), FONT_DISPLAY, 150, 0.012, Color("#c8ff1e"))
	_crate(apron, "Crate_A", CRATE_STD, Vector3(9.0, 0.0, 44.0), 18.0)
	_crate(apron, "Crate_B", CRATE_STD, Vector3(11.5, 0.0, 41.5), -32.0)
	_crate(apron, "Crate_C", CRATE_TALL, Vector3(-13.0, 0.0, 30.0), 62.0)
	_pickup(apron, "Medkit_Apron", MEDKIT, Vector3(6.0, 0.0, 50.0))
	_pickup(apron, "Shard_Apron", SHARD, Vector3(-20.0, 0.0, 30.0), {"shard_id": &"shard_01"})


func _facility() -> void:
	var facility := _group("Facility")
	# Entrance wall at z = 20 with a 6 m opening.
	_box(facility, "WallNorthLeft", Vector3(9.0, 7.0, 0.8), Vector3(-7.5, 3.5, 20.0), MAT_HULL)
	_box(facility, "WallNorthRight", Vector3(9.0, 7.0, 0.8), Vector3(7.5, 3.5, 20.0), MAT_HULL)
	_box(facility, "EntranceLintel", Vector3(6.0, 2.0, 0.8), Vector3(0.0, 6.0, 20.0), MAT_HULL)
	_box(facility, "EntranceHazard", Vector3(6.0, 0.18, 0.9), Vector3(0.0, 5.0, 20.0), MAT_HAZARD)
	_label(facility, "Label_SALT_VAULT", "SALT VAULT // SEC-02", Vector3(0.0, 5.6, 20.6),
			Vector3(0.0, 0.0, 0.0), FONT_DISPLAY, 260, 0.02, Color("#c8ff1e"))
	# Atrium floor and walls.
	_box(facility, "AtriumFloor", Vector3(24.0, 0.6, 28.0), Vector3(0.0, -0.3, 6.0), MAT_CONCRETE)
	_box(facility, "AtriumEast", Vector3(0.8, 7.0, 28.0), Vector3(12.0, 3.5, 6.0), MAT_HULL)
	_box(facility, "AtriumWest", Vector3(0.8, 7.0, 28.0), Vector3(-12.0, 3.5, 6.0), MAT_HULL)
	_box(facility, "AtriumCeiling", Vector3(24.0, 0.5, 28.0), Vector3(0.0, 7.2, 6.0), MAT_GRAPHITE)
	_box(facility, "FeatureWall", Vector3(6.0, 4.0, 0.4), Vector3(-8.5, 2.0, -6.0), MAT_COBALT)
	_box(facility, "NorthLeft", Vector3(10.7, 7.0, 0.8), Vector3(-6.65, 3.5, -8.0), MAT_HULL)
	_box(facility, "NorthRight", Vector3(10.7, 7.0, 0.8), Vector3(6.65, 3.5, -8.0), MAT_HULL)
	_box(facility, "DoorLintel", Vector3(2.6, 4.0, 0.8), Vector3(0.0, 5.0, -8.0), MAT_HULL)
	_label(facility, "Label_SEC_02", "SEC-02", Vector3(4.0, 4.4, -7.5), Vector3.ZERO,
			FONT_DISPLAY, 340, 0.02, Color("#e6e8e3"))
	_practical(facility, "Strip_C", Vector3(0.0, 6.4, 2.0), Color("#22e0d6"))
	_practical(facility, "Strip_W", Vector3(-10.0, 5.2, 6.0), Color("#c8ff1e"))
	_officer(facility)
	_terminal(facility)
	_pickup(facility, "Medkit_Atrium", MEDKIT, Vector3(8.0, 0.0, 12.0))
	_pickup(facility, "Shard_Atrium", SHARD, Vector3(10.4, 0.0, -2.0), {"shard_id": &"shard_02"})
	_crate(facility, "Crate_Atrium_A", CRATE_STD, Vector3(-8.0, 0.0, 10.0), 24.0)
	_crate(facility, "Crate_Atrium_B", CRATE_STD, Vector3(-9.6, 0.0, 8.2), -12.0)


func _door() -> void:
	var door := DOOR.instantiate()
	door.name = "SectorDoor"
	door.position = Vector3(0.0, 0.0, -8.0)
	root.add_child(door)


func _deck_one() -> void:
	var deck := _group("DeckOne")
	_box(deck, "Floor", Vector3(12.0, 0.6, 12.0), Vector3(0.0, -0.3, -14.0), MAT_CONCRETE)
	_box(deck, "East", Vector3(0.6, 5.0, 12.0), Vector3(6.0, 2.5, -14.0), MAT_HULL)
	_box(deck, "West", Vector3(0.6, 5.0, 12.0), Vector3(-6.0, 2.5, -14.0), MAT_HULL)
	_box(deck, "Ceiling", Vector3(12.0, 0.4, 12.0), Vector3(0.0, 5.2, -14.0), MAT_GRAPHITE)
	_practical(deck, "Strip", Vector3(0.0, 4.6, -12.0), Color("#c8ff1e"))
	_ramp(deck, "Ramp_1", Vector3(0.0, 0.0, -20.0), Vector3(0.0, -4.0, -28.0), 8.0)
	_label(deck, "Label_L03", "L03", Vector3(4.6, 2.4, -12.0), Vector3.ZERO, FONT_DISPLAY, 260, 0.02,
			Color("#8e9499"))
	_trigger(deck, "DeckOne", Vector3(0.0, 2.0, -11.0), Vector3(6.0, 4.0, 2.0), &"descend_levels",
			MissionTrigger.Mode.PROGRESS)
	_trigger(deck, "Airlock", Vector3(0.0, 2.0, 17.0), Vector3(6.0, 4.0, 3.0), &"reach_facility",
			MissionTrigger.Mode.REPORT)


func _deck_two() -> void:
	var deck := _group("DeckTwo")
	_box(deck, "Floor", Vector3(18.0, 0.6, 18.0), Vector3(0.0, -4.3, -36.0), MAT_CONCRETE)
	_box(deck, "East", Vector3(0.6, 6.0, 18.0), Vector3(9.0, -1.2, -36.0), MAT_HULL)
	_box(deck, "West", Vector3(0.6, 6.0, 18.0), Vector3(-9.0, -1.2, -36.0), MAT_HULL)
	_box(deck, "South", Vector3(18.0, 6.0, 0.6), Vector3(0.0, -1.2, -27.0), MAT_HULL)
	_box(deck, "NorthLeft", Vector3(6.0, 6.0, 0.6), Vector3(-6.0, -1.2, -45.0), MAT_HULL)
	_box(deck, "NorthRight", Vector3(6.0, 6.0, 0.6), Vector3(6.0, -1.2, -45.0), MAT_HULL)
	_box(deck, "NorthLintel", Vector3(6.0, 2.4, 0.6), Vector3(0.0, 1.2, -45.0), MAT_HULL)
	_practical(deck, "Strip", Vector3(0.0, 0.6, -36.0), Color("#ff6a1a"))
	_ramp(deck, "Ramp_2", Vector3(0.0, -4.0, -45.0), Vector3(0.0, -8.0, -53.0), 6.0)
	_label(deck, "Label_L02", "L02  //  PUMP", Vector3(-7.4, -1.4, -40.0), Vector3.ZERO, FONT_DISPLAY,
			180, 0.016, Color("#8e9499"))
	_trigger(deck, "DeckTwo", Vector3(0.0, -2.0, -31.0), Vector3(8.0, 4.0, 2.0), &"descend_levels",
			MissionTrigger.Mode.PROGRESS)
	_pickup(deck, "Medkit_DeckTwo", MEDKIT, Vector3(6.0, -4.0, -36.0))
	_pickup(deck, "Shard_DeckTwo", SHARD, Vector3(7.6, -4.0, -42.0), {"shard_id": &"shard_03"})
	_crate(deck, "Crate_DeckTwo", CRATE_TALL, Vector3(-6.0, -4.0, -32.0), 34.0)


func _deck_three() -> void:
	var deck := _group("DeckThree")
	_box(deck, "Floor", Vector3(20.0, 0.6, 22.0), Vector3(0.0, -8.3, -64.0), MAT_CONCRETE)
	_box(deck, "East", Vector3(0.6, 6.0, 22.0), Vector3(10.0, -5.2, -64.0), MAT_HULL)
	_box(deck, "West", Vector3(0.6, 6.0, 22.0), Vector3(-10.0, -5.2, -64.0), MAT_HULL)
	_box(deck, "North", Vector3(20.0, 6.0, 0.6), Vector3(0.0, -5.2, -74.0), MAT_HULL)
	_box(deck, "FeatureWall", Vector3(7.0, 4.0, 0.4), Vector3(-5.0, -6.0, -73.6), MAT_ORANGE)
	_practical(deck, "Strip", Vector3(0.0, -2.6, -66.0), Color("#ff2a3d"))
	_label(deck, "Label_L01", "L01  //  BOILER", Vector3(-8.2, -4.2, -66.0), Vector3.ZERO, FONT_DISPLAY,
			190, 0.016, Color("#e6e8e3"))
	_label(deck, "Label_CHARGE", "C-1  BREACH CHARGE", Vector3(0.0, -5.2, -71.6), Vector3.ZERO,
			FONT_DISPLAY, 150, 0.012, Color("#ff6a1a"))
	_box(deck, "Cradle", Vector3(2.0, 0.5, 1.4), Vector3(0.0, -8.05, -69.0), MAT_GRAPHITE)
	_box(deck, "CradleBand", Vector3(2.1, 0.08, 1.5), Vector3(0.0, -7.78, -69.0), MAT_HAZARD)
	var bomb := BOMB.instantiate()
	bomb.name = "Bomb"
	bomb.position = Vector3(0.0, -7.8, -69.0)
	root.add_child(bomb)
	_trigger(deck, "DeckThree", Vector3(0.0, -6.0, -55.0), Vector3(8.0, 4.0, 2.0), &"descend_levels",
			MissionTrigger.Mode.PROGRESS)
	_trigger(deck, "Chamber", Vector3(0.0, -6.0, -61.0), Vector3(10.0, 4.0, 2.0), &"bomb_chamber",
			MissionTrigger.Mode.REPORT)
	_pickup(deck, "Shard_DeckThree", SHARD, Vector3(8.4, -8.0, -70.0), {"shard_id": &"shard_04"})


func _extraction() -> void:
	var group := _group("Extraction")
	var pad := MeshInstance3D.new()
	pad.name = "Pad"
	var box := BoxMesh.new()
	box.size = Vector3(8.0, 0.12, 8.0)
	pad.mesh = box
	pad.material_override = MAT_GRAPHITE
	pad.position = Vector3(-16.0, 0.06, 40.0)
	group.add_child(pad)
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var ring_mesh := BoxMesh.new()
	ring_mesh.size = Vector3(8.4, 0.1, 0.3)
	ring.mesh = ring_mesh
	ring.material_override = MAT_ACID
	ring.position = Vector3(-16.0, 0.14, 44.2)
	group.add_child(ring)
	var ring_south := ring.duplicate() as MeshInstance3D
	ring_south.position = Vector3(-16.0, 0.14, 35.8)
	group.add_child(ring_south)
	var zone := Area3D.new()
	zone.name = "Zone"
	zone.set_script(load("res://scripts/mission/extraction_zone.gd"))
	zone.position = Vector3(-16.0, 1.2, 40.0)
	zone.set(&"hold_seconds", 14.0)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(8.0, 2.4, 8.0)
	shape.shape = box_shape
	zone.add_child(shape)
	group.add_child(zone)


func _pressure() -> void:
	var spawner := Node3D.new()
	spawner.name = "Pressure"
	spawner.set_script(load("res://scripts/mission/pressure_spawner.gd"))
	spawner.set(&"unit_scene", GUNNER)
	spawner.set(&"unit_script", load("res://scripts/mission/pressure_unit.gd"))
	var paths: Array[NodePath] = []
	var spots: Array[Vector3] = [
		Vector3(-4.0, 0.1, 26.0), Vector3(-28.0, 0.1, 30.0), Vector3(0.0, 0.1, 56.0),
		Vector3(-24.0, 0.1, 50.0), Vector3(-8.0, 0.1, 22.0), Vector3(14.0, 0.1, 34.0),
	]
	for i in spots.size():
		var marker := Marker3D.new()
		marker.name = "Spawn_%02d" % (i + 1)
		marker.position = spots[i]
		spawner.add_child(marker)
		paths.append(spawner.get_path_to(marker))
	spawner.set(&"spawners", paths)
	root.add_child(spawner)


func _markers() -> void:
	var group := _group("Markers")
	_marker(group, "Marker_Airlock", &"reach_facility", "APRON GATE", ObjectiveMarker.Kind.DOOR,
			Vector3(0.0, 5.4, 19.4))
	_marker(group, "Marker_Officer", &"takedown_officer", "WD-00", ObjectiveMarker.Kind.WAYPOINT,
			Vector3(5.0, 0.0, 6.0))
	_marker(group, "Marker_Door", &"sector_clearance", "SEC-02", ObjectiveMarker.Kind.DOOR,
			Vector3(0.0, 3.4, -7.6))
	_marker(group, "Marker_DeckThree", &"descend_levels", "BOILER DECK", ObjectiveMarker.Kind.WAYPOINT,
			Vector3(0.0, -8.0, -56.0))
	_marker(group, "Marker_Chamber", &"bomb_chamber", "C-1 CHAMBER", ObjectiveMarker.Kind.WAYPOINT,
			Vector3(0.0, -8.0, -66.0))
	var bomb_marker := _marker(group, "Marker_Bomb", &"retrieve_bomb", "BREACH CHARGE",
			ObjectiveMarker.Kind.ITEM, Vector3(0.0, -7.8, -69.0))
	bomb_marker.set(&"persist_after_complete", true)
	bomb_marker.set(&"hide_on_hold", &"bomb")
	_marker(group, "Marker_Extraction", &"extraction", "EXT.01", ObjectiveMarker.Kind.EXIT,
			Vector3(-16.0, 0.0, 40.0))


func _checkpoints() -> void:
	var group := _group("Checkpoints")
	_checkpoint(group, "CP_Airlock", &"airlock", "APRON", Vector3(0.0, 1.5, 16.0))
	_checkpoint(group, "CP_Sec02", &"sec_02", "SEC-02", Vector3(0.0, 1.5, -10.5))
	_checkpoint(group, "CP_L02", &"level_02", "L02", Vector3(0.0, -2.5, -30.0))
	_checkpoint(group, "CP_L01", &"level_01", "L01", Vector3(0.0, -6.5, -54.0))


func _ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UI"
	var hud := HUD.instantiate()
	hud.name = "HUD"
	layer.add_child(hud)
	var pause := PAUSE.instantiate()
	pause.name = "PauseMenu"
	root.add_child(pause)
	root.add_child(layer)


# --- Pieces ------------------------------------------------------------------

func _officer(parent: Node3D) -> void:
	var body := Area3D.new()
	body.name = "Officer"
	body.set_script(load("res://scripts/mission/takedown_target.gd"))
	body.position = Vector3(5.0, 0.0, 6.0)
	body.rotation.y = PI
	var model := Node3D.new()
	model.name = "Model"
	var mesh := OFFICER.instantiate() as Node3D
	mesh.name = "Mesh"
	model.add_child(mesh)
	body.add_child(model)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.5
	capsule.height = 1.9
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.95, 0.0)
	body.add_child(shape)
	var chip := CHIP.instantiate() as Node3D
	chip.name = "Chip"
	chip.position = Vector3(0.28, 0.55, 0.34)
	body.add_child(chip)
	var reveal: Array[NodePath] = [body.get_path_to(chip)]
	body.set(&"reveal", reveal)
	parent.add_child(body)


func _terminal(parent: Node3D) -> void:
	var terminal := Area3D.new()
	terminal.name = "DutyTerminal"
	terminal.set_script(load("res://scripts/mission/report_interactable.gd"))
	terminal.position = Vector3(-7.0, 0.0, 1.0)
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	var box := BoxMesh.new()
	box.size = Vector3(0.7, 1.2, 0.5)
	mesh.mesh = box
	mesh.material_override = MAT_COBALT
	mesh.position = Vector3(0.0, 0.6, 0.0)
	terminal.add_child(mesh)
	var screen := MeshInstance3D.new()
	screen.name = "Screen"
	var screen_box := BoxMesh.new()
	screen_box.size = Vector3(0.6, 0.5, 0.06)
	screen.mesh = screen_box
	screen.material_override = MAT_ACID
	screen.position = Vector3(0.0, 1.05, 0.24)
	terminal.add_child(screen)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var sphere := SphereShape3D.new()
	sphere.radius = 0.5
	shape.shape = sphere
	shape.position = Vector3(0.0, 0.8, 0.0)
	terminal.add_child(shape)
	terminal.set(&"objective_id", &"duty_log")
	terminal.set(&"display", "DUTY LOG")
	terminal.set(&"verb", "SLICE")
	terminal.set(&"confirmation", "DUTY LOG SLICED // %s")
	parent.add_child(terminal)


func _ramp(parent: Node3D, name: String, from: Vector3, to: Vector3, width: float) -> void:
	var delta := to - from
	var length := Vector2(delta.x, delta.z).length()
	var body := StaticBody3D.new()
	body.name = name
	var run := sqrt(length * length + delta.y * delta.y) + 1.0
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	var box := BoxMesh.new()
	box.size = Vector3(width, 0.4, run)
	mesh.mesh = box
	mesh.material_override = MAT_CONCRETE
	body.add_child(mesh)
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, 0.4, run)
	collision.shape = shape
	body.add_child(collision)
	var slope := atan2(delta.y, length)
	body.position = (from + to) * 0.5 + Vector3(0.0, -0.2, 0.0)
	body.rotation.x = -slope
	var rail := MeshInstance3D.new()
	rail.name = "RailEast"
	var rail_box := BoxMesh.new()
	rail_box.size = Vector3(0.22, 0.8, run)
	rail.mesh = rail_box
	rail.material_override = MAT_HAZARD
	rail.position = Vector3(width * 0.5 - 0.1, 0.5, 0.0)
	body.add_child(rail)
	var rail_west := rail.duplicate() as MeshInstance3D
	rail_west.name = "RailWest"
	rail_west.position = Vector3(-width * 0.5 + 0.1, 0.5, 0.0)
	body.add_child(rail_west)
	parent.add_child(body)


func _trigger(parent: Node3D, name: String, at: Vector3, size: Vector3, objective_id: StringName,
		mode: int) -> void:
	var area := Area3D.new()
	area.name = name
	area.set_script(load("res://scripts/mission/mission_trigger.gd"))
	area.position = at
	area.set(&"objective_id", objective_id)
	area.set(&"mode", mode)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	parent.add_child(area)


func _checkpoint(parent: Node3D, name: String, tag: StringName, display: String, at: Vector3) -> void:
	var area := Area3D.new()
	area.name = name
	area.set_script(load("res://scripts/mission/checkpoint_zone.gd"))
	area.position = at
	area.set(&"tag", tag)
	area.set(&"display", display)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 4.0, 3.0)
	shape.shape = box
	area.add_child(shape)
	parent.add_child(area)


func _marker(parent: Node3D, name: String, objective_id: StringName, caption: String, kind: int,
		at: Vector3) -> Node3D:
	var marker := Node3D.new()
	marker.name = name
	marker.set_script(load("res://scripts/mission/objective_marker.gd"))
	marker.position = at
	marker.set(&"objective_id", objective_id)
	marker.set(&"caption", caption)
	marker.set(&"kind", kind)
	parent.add_child(marker)
	return marker


func _pickup(parent: Node3D, name: String, scene: PackedScene, at: Vector3,
		overrides := {}) -> Node3D:
	var node := scene.instantiate() as Node3D
	node.name = name
	node.position = at
	for key in overrides:
		node.set(key, overrides[key])
	parent.add_child(node)
	return node


func _crate(parent: Node3D, name: String, scene: PackedScene, at: Vector3, yaw: float) -> void:
	var node := scene.instantiate() as Node3D
	node.name = name
	node.position = at
	node.rotation.y = deg_to_rad(yaw)
	parent.add_child(node)


func _practical(parent: Node3D, name: String, at: Vector3, color: Color) -> void:
	var light := OmniLight3D.new()
	light.name = name
	light.position = at
	light.light_color = color
	light.light_energy = 2.4
	light.omni_range = 12.0
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 2.0
	parent.add_child(light)


func _box(parent: Node3D, name: String, size: Vector3, at: Vector3, material: Material,
		collide := true) -> Node3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = name
	body.position = at
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	body.add_child(mesh)
	if collide:
		var shape := CollisionShape3D.new()
		shape.name = "Collision"
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		shape.shape = box_shape
		body.add_child(shape)
	parent.add_child(body)
	return body


func _label(parent: Node3D, name: String, text: String, at: Vector3, rotation: Vector3,
		font: Font, size: int, pixel: float, color: Color) -> void:
	var label := Label3D.new()
	label.name = name
	label.text = text
	label.font = font
	label.font_size = size
	label.pixel_size = pixel
	label.outline_size = 14
	label.modulate = color
	label.outline_modulate = Color("#0a0b0d")
	label.position = at
	label.rotation = rotation
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	parent.add_child(label)


## Every node under the root needs an owner to be written, but an instanced child keeps owning
## its own sub-tree.
func _own(node: Node) -> void:
	for child in node.get_children():
		child.owner = root
		if child.scene_file_path == "":
			_own(child)


func _group(name: String) -> Node3D:
	var node := Node3D.new()
	node.name = name
	root.add_child(node)
	return node
