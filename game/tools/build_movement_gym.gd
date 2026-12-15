## Bootstraps scenes/tests/movement_gym.tscn: one station per movement mechanic, laid out in the
## order the player learns them, with a named approach marker in front of each so the automated
## movement suite can walk the whole parkour kit.
##
## Run: tools/run_tool.sh build_movement_gym
## Re-running overwrites the scene.
extends RefCounted

const MONO := preload("res://assets/ui/fonts/SpaceMono-Bold.ttf")
const DISPLAY := preload("res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf")
const MATS := [
	"concrete", "hull_white", "graphite", "cobalt", "safety_orange", "crimson", "hazard",
	"signal_acid", "signal_cyan", "signal_alarm_red", "signal_magenta",
]

var level: Node3D
var mats: Dictionary = {}
var geo: Node3D


func run() -> int:
	for key in MATS:
		mats[key] = load("res://materials/gb_%s.tres" % key)
	level = Node3D.new()
	level.name = "MovementGym"
	level.set_script(load("res://scripts/levels/movement_gym.gd"))
	var spawn := Marker3D.new()
	spawn.name = "SpawnPoint"
	_add(level, spawn)
	spawn.position = Vector3(0, 0.05, 5.0)

	geo = _group("Geometry")
	_deck()
	_station_hurdles()
	_station_speed_vault()
	_station_crates()
	_station_window()
	_station_ledges()
	_station_shaft()
	_station_ladder()
	_station_pipe()
	_station_gaps()
	_station_slide()
	_station_drop()
	_sprint_lane()
	_skyline()

	var ui := CanvasLayer.new()
	ui.name = "UI"
	_add(level, ui)
	_instance(ui, "res://scenes/ui/hud.tscn", "HUD")
	_instance(level, "res://scenes/ui/pause_menu.tscn", "PauseMenu")

	var packed := PackedScene.new()
	var err := packed.pack(level)
	if err == OK:
		err = ResourceSaver.save(packed, "res://scenes/tests/movement_gym.tscn")
	level.free()
	print("movement gym written (err %d)" % err)
	return err


# --- Stations -------------------------------------------------------------------------------

## A long floor with hazard edges, so every station sits on the same ground plane.
func _deck() -> void:
	_block(geo, "Deck", Vector3(26, 1, 146), Vector3(0, -0.5, -61), "concrete")
	_block(geo, "DeckEdgeW", Vector3(0.4, 0.12, 146), Vector3(-13.2, 0.02, -61), "hazard", false)
	_block(geo, "DeckEdgeE", Vector3(0.4, 0.12, 146), Vector3(13.2, 0.02, -61), "hazard", false)
	for z in [2.0, -10.0, -18.0, -26.0, -36.0, -44.0, -50.0, -58.0, -66.0, -74.0, -84.0, -96.0,
			-110.0, -120.0]:
		_block(geo, "Warn_%d" % int(-z), Vector3(26, 0.02, 0.24), Vector3(0, 0.01, z), "hazard", false)


## 01: low hurdles over railings. Thin and waist-low, so a jump would clip and a hurdle carries you.
func _station_hurdles() -> void:
	var g := _group("01_Hurdles", geo)
	_marker(g, "Approach_Hurdle", Vector3(0, 0.05, -6.6))
	var specs := [[0.55, -8.0], [0.8, -9.6], [1.0, -11.2]]
	for i in specs.size():
		var h: float = specs[i][0]
		var z: float = specs[i][1]
		_block(g, "Rail_%02d" % i, Vector3(6.0, 0.1, 0.12), Vector3(0, h, z), "safety_orange")
		_block(g, "RailPostL_%02d" % i, Vector3(0.12, h, 0.12), Vector3(-3.0, h * 0.5, z), "graphite")
		_block(g, "RailPostR_%02d" % i, Vector3(0.12, h, 0.12), Vector3(3.0, h * 0.5, z), "graphite")
	_group_mark(g, "01  HURDLE  //  0.55  0.80  1.00 M", Vector3(0, 0.03, -6.9), 0.0)


## 02: speed vaults. Waist-high thin walls, sprint in, one hand down, momentum kept.
func _station_speed_vault() -> void:
	var g := _group("02_SpeedVault", geo)
	_marker(g, "Approach_SpeedVault", Vector3(0, 0.05, -14.6))
	_block(g, "VaultWall", Vector3(6.0, 1.15, 0.34), Vector3(0, 0.575, -16.0), "hull_white")
	_block(g, "VaultWallBand", Vector3(6.02, 0.2, 0.36), Vector3(0, 1.06, -16.0), "cobalt", false)
	_group_mark(g, "02  SPEED VAULT  //  1.15 M", Vector3(0, 0.03, -14.9), 0.0)


## 03: crates. One waist-high cube to take two-handed, and a stack to mantle.
func _station_crates() -> void:
	var g := _group("03_Crates", geo)
	_marker(g, "Approach_Crate", Vector3(0, 0.05, -20.6))
	_block(g, "Crate", Vector3(1.2, 1.2, 1.2), Vector3(0, 0.6, -22.0), "hull_white")
	_block(g, "CrateBand", Vector3(1.22, 0.14, 1.22), Vector3(0, 1.05, -22.0), "safety_orange", false)
	_marker(g, "Approach_Stack", Vector3(0, 0.05, -24.0))
	_block(g, "StackLow", Vector3(1.3, 1.25, 1.3), Vector3(0, 0.625, -25.6), "hull_white")
	_block(g, "StackHigh", Vector3(1.3, 1.0, 1.3), Vector3(0, 1.75, -25.6), "graphite")
	_block(g, "StackBand", Vector3(1.32, 0.14, 1.32), Vector3(0, 2.18, -25.6), "hazard", false)
	_group_mark(g, "03  CRATE VAULT  //  MANTLE", Vector3(0, 0.03, -20.9), 0.0)


## 04: a window to dive through. Sill 0.95 m, head 2.15 m: too low to stand in, too high to step.
func _station_window() -> void:
	var g := _group("04_Window", geo)
	_marker(g, "Approach_Window", Vector3(0, 0.05, -30.6))
	var z := -32.0
	_block(g, "WindowSill", Vector3(6.0, 0.95, 0.34), Vector3(0, 0.475, z), "hull_white")
	_block(g, "WindowHeader", Vector3(6.0, 0.85, 0.34), Vector3(0, 2.575, z), "hull_white")
	_block(g, "WindowJambL", Vector3(2.1, 1.2, 0.34), Vector3(-1.95, 1.55, z), "graphite")
	_block(g, "WindowJambR", Vector3(2.1, 1.2, 0.34), Vector3(1.95, 1.55, z), "graphite")
	_block(g, "WindowSillMark", Vector3(1.8, 0.06, 0.36), Vector3(0, 0.98, z), "signal_acid", false)
	_marker(g, "Approach_WindowHigh", Vector3(0, 0.05, -30.6))
	_group_mark(g, "04  DIVE  //  SILL 0.95 M", Vector3(0, 0.03, -30.9), 0.0)


## 05: two ledge runs. The low one (2.5 m) can be climbed onto; the high one (3.15 m) is a hang.
func _station_ledges() -> void:
	var g := _group("05_Ledges", geo)
	_marker(g, "Approach_Ledge", Vector3(0, 0.05, -38.4))
	var z := -40.4
	_block(g, "LedgeWall", Vector3(9.0, 2.5, 0.4), Vector3(0, 1.25, z), "hull_white")
	_block(g, "LedgeTop", Vector3(9.0, 0.4, 1.6), Vector3(0, 2.3, z - 1.0), "concrete")
	_block(g, "LedgeLip", Vector3(9.02, 0.12, 0.42), Vector3(0, 2.46, z), "signal_acid", false)
	_block(g, "LedgeRun", Vector3(9.0, 0.3, 0.3), Vector3(0, 2.6, z - 1.8), "graphite")
	_marker(g, "Approach_HighLedge", Vector3(0, 0.05, -46.4))
	_block(g, "HighLedgeWall", Vector3(9.0, 3.15, 0.4), Vector3(0, 1.575, -48.4), "hull_white")
	_block(g, "HighLedgeBand", Vector3(9.02, 0.16, 0.42), Vector3(0, 3.08, -48.4), "safety_orange", false)
	_group_mark(g, "05  LEDGE  //  PULL UP / SHIMMY / DROP", Vector3(0, 0.03, -38.7), 0.0)


## 06: a narrow shaft. Two facing walls 1.7 m apart, for the wall slide and wall jump.
func _station_shaft() -> void:
	var g := _group("06_Shaft", geo)
	_marker(g, "Approach_Shaft", Vector3(0, 0.05, -54.6))
	_block(g, "ShaftW", Vector3(0.4, 5.5, 6.0), Vector3(-0.85, 2.75, -58.0), "concrete")
	_block(g, "ShaftE", Vector3(0.4, 5.5, 6.0), Vector3(0.85, 2.75, -58.0), "concrete")
	_block(g, "ShaftBack", Vector3(2.1, 5.5, 0.4), Vector3(0, 2.75, -61.0), "concrete")
	_block(g, "ShaftPerch", Vector3(2.1, 0.4, 1.4), Vector3(0, 5.4, -60.4), "hull_white")
	_block(g, "ShaftEdgeW", Vector3(0.06, 5.4, 6.0), Vector3(-0.62, 2.7, -58.0), "hazard", false)
	_block(g, "ShaftEdgeE", Vector3(0.06, 5.4, 6.0), Vector3(0.62, 2.7, -58.0), "hazard", false)
	_group_mark(g, "06  SHAFT  //  WALL SLIDE + JUMP", Vector3(0, 0.03, -54.9), 0.0)


## 07: a ladder onto a catwalk.
func _station_ladder() -> void:
	var g := _group("07_Ladder", geo)
	_block(g, "LadderWall", Vector3(6.0, 4.4, 0.4), Vector3(0, 2.2, -63.4), "hull_white")
	_block(g, "LadderCatwalk", Vector3(6.0, 0.4, 2.2), Vector3(0, 4.2, -64.6), "concrete")
	_block(g, "LadderRail", Vector3(6.0, 1.1, 0.08), Vector3(0, 4.95, -63.5), "safety_orange", false)
	for i in 12:
		_block(g, "Rung_%02d" % i, Vector3(0.9, 0.07, 0.07), Vector3(0, 0.35 + i * 0.32, -63.12),
				"graphite", false)
	_block(g, "LadderStileL", Vector3(0.09, 4.2, 0.09), Vector3(-0.42, 2.1, -63.12), "graphite", false)
	_block(g, "LadderStileR", Vector3(0.09, 4.2, 0.09), Vector3(0.42, 2.1, -63.12), "graphite", false)
	var area := ClimbSurface.new()
	area.name = "LadderSurface"
	area.kind = ClimbSurface.Kind.LADDER
	area.stand_off = 0.3
	area.climb_height = 4.4
	_add(g, area)
	area.position = Vector3(0, 0.1, -63.1)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 4.6, 1.2)
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	_add(area, col)
	_marker(g, "Approach_Ladder", Vector3(0, 0.05, -62.2))
	_group_mark(g, "07  LADDER", Vector3(0, 0.03, -61.9), 0.0)


## 08: a pipe run up to a low roof, climbed free then pulled onto.
func _station_pipe() -> void:
	var g := _group("08_Pipe", geo)
	_block(g, "PipeRoof", Vector3(6.0, 0.4, 4.0), Vector3(0, 3.0, -69.6), "concrete")
	_block(g, "PipeRoofBand", Vector3(6.02, 0.16, 0.12), Vector3(0, 2.9, -67.6), "signal_cyan", false)
	var pipe := StaticBody3D.new()
	pipe.name = "Pipe"
	_add(g, pipe)
	pipe.position = Vector3(0, 1.55, -68.0)
	_mesh(pipe, "Mesh", _cylinder(0.18, 3.1, 10), mats["graphite"], Vector3.ZERO)
	var pipe_col := CollisionShape3D.new()
	pipe_col.name = "Collision"
	var pipe_shape := CylinderShape3D.new()
	pipe_shape.radius = 0.2
	pipe_shape.height = 3.1
	pipe_col.shape = pipe_shape
	_add(pipe, pipe_col)
	_block(g, "PipeBracket", Vector3(0.7, 0.12, 0.12), Vector3(0, 0.9, -68.0), "safety_orange", false)
	_block(g, "PipeBracket2", Vector3(0.7, 0.12, 0.12), Vector3(0, 2.2, -68.0), "safety_orange", false)
	var area := ClimbSurface.new()
	area.name = "PipeSurface"
	area.kind = ClimbSurface.Kind.PIPE
	area.stand_off = 0.36
	area.climb_height = 3.0
	_add(g, area)
	area.position = Vector3(0, 0.05, -67.55)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.0, 3.4, 0.9)
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	_add(area, col)
	_marker(g, "Approach_Pipe", Vector3(0, 0.05, -66.9))
	_group_mark(g, "08  PIPE RUN  //  FREE CLIMB", Vector3(0, 0.03, -66.5), 0.0)


## 09: gaps sized to the jump and to the burst: 3.0 m (run jump), 4.4 m (sprint), 6.2 m (burst).
## The lane is elevated 2.5 m so a missed gap drops you to the deck instead of being walked over.
func _station_gaps() -> void:
	var g := _group("09_Gaps", geo)
	var tops := 2.5
	var platforms := [
		[-79.6, -76.0],    # take-off platform, edge at -79.6
		[-85.6, -82.6],    # 3.0 m gap
		[-93.4, -90.0],    # 4.4 m gap
		[-104.0, -99.6],   # 6.2 m gap
	]
	for i in platforms.size():
		var far: float = platforms[i][0]
		var near: float = platforms[i][1]
		var length := absf(far - near)
		var centre := (far + near) * 0.5
		_block(g, "GapPlatform_%02d" % i, Vector3(5.0, tops, length),
				Vector3(0, tops * 0.5, centre), "hull_white")
		_block(g, "GapBand_%02d" % i, Vector3(5.02, 0.14, 0.16),
				Vector3(0, tops - 0.05, far + 0.08), "hazard", false)
		_block(g, "GapBandIn_%02d" % i, Vector3(5.02, 0.14, 0.16),
				Vector3(0, tops - 0.05, near - 0.08), "hazard", false)
	_block(g, "GapStairA", Vector3(2.4, 1.2, 1.2), Vector3(0, 0.6, -74.8), "hull_white")
	_block(g, "GapStairB", Vector3(2.4, 1.8, 1.2), Vector3(0, 0.9, -73.6), "hull_white")
	_marker(g, "Approach_GapRun", Vector3(0, tops + 0.05, -77.6))
	_marker(g, "Approach_GapBurst", Vector3(0, tops + 0.05, -91.2))
	_marker(g, "GapLanding", Vector3(0, tops + 0.05, -101.0))
	_group_mark(g, "09  GAPS  //  3.0  4.4  6.2 M", Vector3(0, 0.03, -75.2), 0.0)


## 10: a downhill slide into a low tunnel, so momentum must survive the crouch.
func _station_slide() -> void:
	var g := _group("10_Slide", geo)
	_block(g, "SlideTop", Vector3(6.0, 2.2, 3.0), Vector3(0, 1.1, -117.4), "concrete")
	_block(g, "SlideTopRamp", Vector3(6.0, 0.2, 1.4), Vector3(0, 1.85, -116.4), "hull_white", false)
	var ramp := _block(g, "SlideRamp", Vector3(6.0, 0.3, 5.2), Vector3(0, 1.02, -114.8), "hazard")
	ramp.rotation.x = deg_to_rad(17.0)
	_block(g, "SlideLanding", Vector3(6.0, 0.3, 4.0), Vector3(0, 0.05, -111.0), "concrete")
	_block(g, "TunnelRoof", Vector3(6.0, 0.5, 4.0), Vector3(0, 1.55, -111.0), "graphite")
	_block(g, "TunnelWallL", Vector3(0.3, 1.6, 4.0), Vector3(-2.9, 0.8, -111.0), "graphite")
	_block(g, "TunnelWallR", Vector3(0.3, 1.6, 4.0), Vector3(2.9, 0.8, -111.0), "graphite")
	_block(g, "SlideStairA", Vector3(6.0, 0.1, 0.4), Vector3(0, 0.15, -119.1), "hazard", false)
	_marker(g, "Approach_Slide", Vector3(0, 2.25, -115.8))
	_group_mark(g, "10  SLIDE  //  KEEP MOMENTUM", Vector3(0, 0.03, -116.3), 0.0)


## 11: a 4 m drop for the landing impact and the burst's safe fall.
func _station_drop() -> void:
	var g := _group("11_Drop", geo)
	_block(g, "DropTower", Vector3(5.0, 4.2, 3.0), Vector3(0, 2.1, -125.4), "concrete")
	_block(g, "DropTowerBand", Vector3(5.02, 0.3, 3.02), Vector3(0, 4.0, -125.4), "safety_orange",
			false)
	_block(g, "DropRamp", Vector3(1.6, 0.2, 4.0), Vector3(-3.0, 2.1, -122.0), "hull_white")
	_marker(g, "Approach_Drop", Vector3(0, 4.25, -123.4))
	_group_mark(g, "11  DROP  //  SAFE FALL AFTER BURST", Vector3(0, 0.03, -5.6), 0.0)


## A clear 45 m lane beside the stations: the stamina and slide checks need room to run out.
func _sprint_lane() -> void:
	var g := _group("99_SprintLane", geo)
	_block(g, "SprintLaneBand", Vector3(0.14, 0.02, 45.0), Vector3(4.6, 0.02, -16.0), "signal_acid",
			false)
	_block(g, "SprintLaneBandE", Vector3(0.14, 0.02, 45.0), Vector3(11.4, 0.02, -16.0),
			"signal_acid", false)
	_marker(g, "Approach_SprintLane", Vector3(8.0, 0.05, 5.0))
	_group_mark(g, "12  SPRINT LANE  //  45 M", Vector3(8.0, 0.03, 4.4), 0.0)


## A few white monoliths at the far end so the lane reads through the haze (style guide §8.3).
func _skyline() -> void:
	var g := _group("Skyline", geo)
	var spots := [Vector3(-18, 0, -138), Vector3(16, 0, -146), Vector3(30, 0, -116),
			Vector3(-32, 0, -110)]
	for i in spots.size():
		var h := 14.0 + i * 4.0
		_block(g, "Monolith_%d" % i, Vector3(6, h, 6), spots[i] + Vector3(0, h * 0.5, 0),
				"hull_white" if i % 2 == 0 else "graphite")
		_block(g, "MonolithBand_%d" % i, Vector3(6.1, 1.4, 6.1), spots[i] + Vector3(0, h * 0.72, 0),
				"cobalt" if i % 2 == 0 else "safety_orange", false)


# --- Helpers -----------------------------------------------------------------

func _add(parent: Node, node: Node) -> void:
	parent.add_child(node)
	node.owner = level


func _group(group_name: String, parent: Node = null) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	_add(parent if parent else level, n)
	return n


func _marker(parent: Node, node_name: String, at: Vector3) -> void:
	var m := Marker3D.new()
	m.name = node_name
	_add(parent, m)
	m.position = at


func _instance(parent: Node, path: String, node_name: String) -> void:
	var node := (load(path) as PackedScene).instantiate()
	node.name = node_name
	_add(parent, node)


func _cylinder(radius: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	return mesh


func _mesh(parent: Node, node_name: String, mesh: Mesh, material: Material,
		at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	_add(parent, mi)
	mi.position = at
	return mi


func _block(parent: Node, node_name: String, size: Vector3, at: Vector3, mat_key: String,
		solid := true) -> Node3D:
	var box := BoxMesh.new()
	box.size = size
	if not solid:
		return _mesh(parent, node_name, box, mats[mat_key], at)
	var body := StaticBody3D.new()
	body.name = node_name
	_add(parent, body)
	body.position = at
	_mesh(body, "Mesh", box, mats[mat_key], Vector3.ZERO)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	_add(body, col)
	return body


## A station title painted on the deck at the approach, so it reads on the run rather than
## standing in the way of the camera.
func _group_mark(parent: Node, text: String, at: Vector3, _yaw: float) -> void:
	var l := Label3D.new()
	l.name = "Mark_" + text.validate_node_name()
	l.text = text
	l.font = MONO
	l.font_size = 96
	l.pixel_size = 0.006
	l.modulate = Color("#c8ff1e")
	l.shaded = false
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_add(parent, l)
	l.position = Vector3(0.0, 0.03, at.z)
