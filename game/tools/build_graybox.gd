## Bootstraps scenes/levels/graybox.tscn (test range for the controller and lighting presets)
## and the graybox materials in materials/. Re-running overwrites both.
## Run: tools/run_tool.sh build_graybox
extends RefCounted

const GRID := preload("res://materials/graybox_grid.gdshader")
const STRIPES := preload("res://materials/hazard_stripes_3d.gdshader")
const MONO := preload("res://assets/ui/fonts/SpaceMono-Bold.ttf")
const DISPLAY := preload("res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf")

var level: Node3D
var mats: Dictionary = {}


func run() -> int:
	_build_materials()
	level = Node3D.new()
	level.name = "Graybox"
	level.set_script(load("res://scripts/levels/graybox_level.gd"))

	var spawn := Marker3D.new()
	spawn.name = "SpawnPoint"
	_add(level, spawn)
	spawn.position = Vector3(0, 0.05, 4)

	var geo := _group("Geometry")
	_block(geo, "Ground", Vector3(200, 1, 200), Vector3(0, -0.5, 0), "concrete")
	_vault_lane(geo)
	_stairs_lane(geo)
	_facility(geo)
	_crates(geo)
	_landmarks(geo)
	_vegetation()
	_signage()

	var ui := CanvasLayer.new()
	ui.name = "UI"
	_add(level, ui)
	_instance(ui, "res://scenes/ui/hud.tscn", "HUD")
	_instance(level, "res://scenes/ui/pause_menu.tscn", "PauseMenu")

	var packed := PackedScene.new()
	var err := packed.pack(level)
	if err == OK:
		err = ResourceSaver.save(packed, "res://scenes/levels/graybox.tscn")
	level.free()
	print("graybox written (err %d)" % err)
	return err


# --- Materials ---------------------------------------------------------------

func _build_materials() -> void:
	_grid_mat("concrete", "#6b7177", "#53585e", "#34383c")
	_grid_mat("hull_white", "#d9dcd6", "#b9bcb6", "#8e9192", 0.55)
	_grid_mat("graphite", "#2a2d31", "#3a3e43", "#4a4f55", 0.5)
	_grid_mat("cobalt", "#1e35c8", "#2a44e0", "#14249a", 0.45)
	_grid_mat("safety_orange", "#ff6a1a", "#e0560e", "#b8440a", 0.5)
	_grid_mat("crimson", "#b3121f", "#c42230", "#7e0c16", 0.45)
	_grid_mat("foliage", "#2f4a3f", "#2f4a3f", "#2f4a3f", 0.8)
	_grid_mat("trunk", "#3b3f37", "#3b3f37", "#3b3f37", 0.85)
	_emissive("acid", "#c8ff1e", 4.0)
	_emissive("magenta", "#ff1e9e", 4.0)
	_emissive("cyan", "#22e0d6", 3.0)
	_emissive("alarm_red", "#ff2a3d", 4.0)
	var stripes := ShaderMaterial.new()
	stripes.shader = STRIPES
	_save_mat("hazard", stripes)


func _grid_mat(key: String, base: String, line: String, major: String, roughness := 0.72) -> void:
	var m := ShaderMaterial.new()
	m.shader = GRID
	m.set_shader_parameter(&"base_color", Color(base))
	m.set_shader_parameter(&"line_color", Color(line))
	m.set_shader_parameter(&"major_color", Color(major))
	m.set_shader_parameter(&"roughness_value", roughness)
	_save_mat(key, m)


func _emissive(key: String, color: String, energy: float) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color)
	m.emission_enabled = true
	m.emission = Color(color)
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	_save_mat("signal_" + key, m)
	mats[key] = mats["signal_" + key]


func _save_mat(key: String, m: Material) -> void:
	var path := "res://materials/gb_%s.tres" % key
	ResourceSaver.save(m, path)
	mats[key] = load(path)


# --- Layout ------------------------------------------------------------------

## Lane A: vault/mantle heights 0.5 / 0.9 / 1.3 / 1.6, then a 3 m wall that must refuse.
func _vault_lane(geo: Node3D) -> void:
	var lane := _group("VaultLane", geo)
	var heights := [0.5, 0.9, 1.3, 1.6, 3.0]
	for i in heights.size():
		var h: float = heights[i]
		var z := -6.0 - i * 6.0
		var depth := 0.8 if h < 1.5 else 2.0
		_block(lane, "Vault_%dcm" % int(h * 100), Vector3(3.0, h, depth), Vector3(0, h * 0.5, z), "hull_white" if h < 3.0 else "graphite")
		_block(lane, "Trim_%d" % i, Vector3(3.02, 0.08, depth + 0.02), Vector3(0, h - 0.04, z), "hazard", false)
		var tag := "VAULT %.1f M" % h if h <= 1.0 else ("MANTLE %.1f M" % h if h < 2.0 else "NO CLIMB %.1f M" % h)
		_label(lane, tag, Vector3(-1.7, h + 0.35, z + depth * 0.5 + 0.01), 0.0, 56, Color("#e6e8e3"))


## Lane B: stairs (ramp collision), 3 m deck, gap jump, ramp down.
func _stairs_lane(geo: Node3D) -> void:
	var lane := _group("StairsLane", geo)
	var steps := 12
	var rise := 0.25
	var run := 0.4
	for i in steps:
		_block(lane, "Step_%02d" % i, Vector3(3.0, rise * (i + 1), run), Vector3(10, rise * (i + 1) * 0.5, -6.0 - i * run), "concrete", false)
	var stair_len := steps * run
	var ramp_angle := atan2(steps * rise, stair_len)
	var ramp_len := sqrt(pow(steps * rise, 2) + stair_len * stair_len)
	var ramp := _collider(lane, "StairCollision", Vector3(3.0, 0.1, ramp_len))
	ramp.position = Vector3(10, steps * rise * 0.5 - 0.02, -6.0 - stair_len * 0.5 + run * 0.5)
	ramp.rotation = Vector3(ramp_angle, 0, 0)
	_block(lane, "DeckA", Vector3(8, 3, 8), Vector3(10, 1.5, -15.0), "graphite")
	_block(lane, "DeckA_Edge", Vector3(8.02, 0.1, 0.3), Vector3(10, 2.95, -19.0 + 0.15), "hazard", false)
	_block(lane, "DeckB", Vector3(8, 3, 8), Vector3(10, 1.5, -25.5), "graphite")
	_label(lane, "GAP 2.5 M", Vector3(10, 3.6, -20.2), 0.0, 56, Color("#c8ff1e"))
	var down := _block(lane, "RampDown", Vector3(3, 0.3, 9), Vector3(10, 1.4, -33.2), "concrete")
	down.rotation = Vector3(deg_to_rad(-20), 0, 0)
	_label(lane, "STAIRS 25 CM", Vector3(11.6, 1.2, -5.6), -PI * 0.5, 48, Color("#e6e8e3"))


## Facility block: hollow room with a door, a roof slit for light shafts and practical lights.
func _facility(geo: Node3D) -> void:
	var f := _group("Facility", geo)
	var c := Vector3(-16, 0, -16)
	var w := 14.0
	var d := 12.0
	var h := 5.0
	var t := 0.4
	_block(f, "WallNorth", Vector3(w, h, t), c + Vector3(0, h * 0.5, -d * 0.5), "hull_white")
	_block(f, "WallSouth", Vector3(w, h, t), c + Vector3(0, h * 0.5, d * 0.5), "hull_white")
	_block(f, "WallWest", Vector3(t, h, d), c + Vector3(-w * 0.5, h * 0.5, 0), "hull_white")
	var door := 2.6
	var side := (d - door) * 0.5
	_block(f, "WallEastA", Vector3(t, h, side), c + Vector3(w * 0.5, h * 0.5, -d * 0.5 + side * 0.5), "hull_white")
	_block(f, "WallEastB", Vector3(t, h, side), c + Vector3(w * 0.5, h * 0.5, d * 0.5 - side * 0.5), "hull_white")
	_block(f, "Lintel", Vector3(t, h - 3.0, door), c + Vector3(w * 0.5, 3.0 + (h - 3.0) * 0.5, 0), "hull_white")
	_block(f, "DoorFrame", Vector3(t + 0.04, 0.12, door), c + Vector3(w * 0.5, 3.0, 0), "signal_acid", false)
	var slit := 1.2
	_block(f, "RoofA", Vector3(w + 0.4, t, (d - slit) * 0.5), c + Vector3(0, h + t * 0.5, -d * 0.25 - slit * 0.25), "graphite")
	_block(f, "RoofB", Vector3(w + 0.4, t, (d - slit) * 0.5), c + Vector3(0, h + t * 0.5, d * 0.25 + slit * 0.25), "graphite")
	_block(f, "Floor", Vector3(w, 0.1, d), c + Vector3(0, 0.05, 0), "graphite")
	_block(f, "ColorWall", Vector3(0.1, h - 0.6, d - 2.0), c + Vector3(-w * 0.5 + 0.25, h * 0.5 - 0.1, 0), "cobalt", false)
	_block(f, "NeonStrip", Vector3(0.06, 0.12, d - 2.4), c + Vector3(-w * 0.5 + 0.33, 3.6, 0), "signal_acid", false)
	_block(f, "AlarmPanel", Vector3(1.2, 0.5, 0.06), c + Vector3(-3.5, 2.6, -d * 0.5 + 0.24), "signal_alarm_red", false)
	_block(f, "TerminalPanel", Vector3(1.6, 0.9, 0.06), c + Vector3(2.5, 1.8, -d * 0.5 + 0.24), "signal_cyan", false)
	_block(f, "Plinth", Vector3(2.0, 1.0, 1.2), c + Vector3(-2.0, 0.6, 1.5), "safety_orange")
	_block(f, "Stack", Vector3(1.2, 1.2, 1.2), c + Vector3(3.5, 0.7, 3.5), "crimson")
	_label(f, "SEAL", c + Vector3(-w * 0.5 + 0.32, 4.2, 0), PI * 0.5, 160, Color(2.2, 2.2, 2.2))
	var key := SpotLight3D.new()
	key.name = "ShaftSpot"
	_add(f, key)
	key.position = c + Vector3(0, h - 0.3, 2.5)
	key.rotation = Vector3(-PI * 0.5, 0, 0)
	key.light_color = Color("#e8f0f4")
	key.light_energy = 6.0
	key.light_volumetric_fog_energy = 3.0
	key.spot_range = 8.0
	key.spot_angle = 32.0
	key.shadow_enabled = true
	var neon := OmniLight3D.new()
	neon.name = "NeonFill"
	_add(f, neon)
	neon.position = c + Vector3(-w * 0.5 + 1.2, 3.4, 0)
	neon.light_color = Color("#c8ff1e")
	neon.light_energy = 1.5
	neon.omni_range = 6.0
	var alarm := OmniLight3D.new()
	alarm.name = "AlarmGlow"
	_add(f, alarm)
	alarm.position = c + Vector3(-3.5, 2.6, -d * 0.5 + 1.0)
	alarm.light_color = Color("#ff2a3d")
	alarm.light_energy = 1.2
	alarm.omni_range = 4.0
	var wall_face := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))
	var colour_wall_x := -w * 0.5 + 0.34
	_decal(f, "SectorMark", "res://materials/textures/decal_sector.png", c + Vector3(colour_wall_x, 1.9, -3.3), Vector3(2.0, 0.6, 2.0), wall_face)
	_decal(f, "SealBand", "res://materials/textures/decal_seal_band.png", c + Vector3(colour_wall_x, 4.2, 3.3), Vector3(4.6, 0.6, 0.29), wall_face)
	_decal(f, "FloorHazard", "res://materials/textures/decal_hazard.png", c + Vector3(w * 0.5 + 1.2, 0.0, 0), Vector3(1.4, 0.4, door + 0.4), Basis())


func _crates(geo: Node3D) -> void:
	var g := _group("Crates", geo)
	var spots := [
		[Vector3(5.0, 0.6, -2.0), "safety_orange", 0.0],
		[Vector3(6.3, 0.6, -2.2), "hull_white", 0.2],
		[Vector3(5.6, 1.8, -2.1), "cobalt", -0.15],
		[Vector3(-4.5, 0.6, -3.5), "hull_white", 0.4],
		[Vector3(-5.2, 0.6, -5.0), "safety_orange", -0.3],
	]
	for i in spots.size():
		var s: Array = spots[i]
		var crate := _block(g, "Crate_%d" % i, Vector3(1.2, 1.2, 1.2), s[0], s[1])
		crate.rotation.y = s[2]


## Far monoliths and a beacon: read fog depth and glow from the spawn point.
func _landmarks(geo: Node3D) -> void:
	var g := _group("Landmarks", geo)
	var towers := [Vector3(-40, 0, -70), Vector3(-8, 0, -90), Vector3(30, 0, -80), Vector3(60, 0, -45), Vector3(-70, 0, -30)]
	for i in towers.size():
		var p: Vector3 = towers[i]
		var height := 24.0 + i * 5.0
		_block(g, "Tower_%d" % i, Vector3(5, height, 5), p + Vector3(0, height * 0.5, 0), "hull_white" if i % 2 == 0 else "graphite")
		_block(g, "TowerBand_%d" % i, Vector3(5.1, 1.2, 5.1), p + Vector3(0, height * 0.7, 0), "safety_orange" if i % 2 == 0 else "cobalt", false)
	_block(g, "BeaconBase", Vector3(2, 0.6, 2), Vector3(0, 0.3, -42), "graphite")
	_block(g, "Beacon", Vector3(0.25, 18, 0.25), Vector3(0, 9.6, -42), "signal_acid", false)
	var light := OmniLight3D.new()
	light.name = "BeaconLight"
	_add(g, light)
	light.position = Vector3(0, 2.0, -42)
	light.light_color = Color("#c8ff1e")
	light.light_energy = 2.0
	light.light_volumetric_fog_energy = 4.0
	light.omni_range = 9.0
	_label(g, "EXTRACTION", Vector3(0, 3.2, -40.9), 0.0, 120, Color(1.6, 2.0, 0.4))


## Umbrella-canopy marsh trees (Dire Marsh silhouette) as placeholders.
func _vegetation() -> void:
	var g := _group("Vegetation")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4407
	for i in 18:
		var p := Vector3(rng.randf_range(22, 55), 0, rng.randf_range(-50, 5))
		var tall := rng.randf_range(7.0, 12.0)
		var tree := StaticBody3D.new()
		tree.name = "Tree_%02d" % i
		_add(g, tree)
		tree.position = p
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.12
		trunk.bottom_radius = 0.22
		trunk.height = tall
		trunk.radial_segments = 8
		_mesh(tree, "Trunk", trunk, mats["trunk"], Vector3(0, tall * 0.5, 0))
		var canopy := CylinderMesh.new()
		canopy.top_radius = rng.randf_range(1.8, 3.2)
		canopy.bottom_radius = canopy.top_radius * 0.7
		canopy.height = 0.7
		canopy.radial_segments = 10
		var cm := _mesh(tree, "Canopy", canopy, mats["foliage"], Vector3(rng.randf_range(-0.4, 0.4), tall, rng.randf_range(-0.4, 0.4)))
		cm.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf(), rng.randf_range(-0.12, 0.12))
		var shape := CylinderShape3D.new()
		shape.radius = 0.22
		shape.height = tall
		var col := CollisionShape3D.new()
		col.name = "Collision"
		col.shape = shape
		_add(tree, col)
		col.position = Vector3(0, tall * 0.5, 0)


func _signage() -> void:
	var g := _group("Signage")
	_label(g, "DROP // TEST RANGE", Vector3(-8.78, 3.7, -16.0), PI * 0.5, 120, Color("#0a0b0d"), false, true)
	_label(g, "A  VAULT LANE", Vector3(0, 0.02, -2.5), 0.0, 96, Color("#e6e8e3"), true)
	_label(g, "B  STAIRS / GAP", Vector3(10, 0.02, -3.0), 0.0, 96, Color("#e6e8e3"), true)
	_label(g, "C  FACILITY", Vector3(-7.0, 0.02, -12.0), PI * 0.5, 96, Color("#e6e8e3"), true)


# --- Helpers -----------------------------------------------------------------

func _add(parent: Node, node: Node) -> void:
	parent.add_child(node)
	node.owner = level


func _group(group_name: String, parent: Node = null) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	_add(parent if parent else level, n)
	return n


func _instance(parent: Node, path: String, node_name: String) -> void:
	var node := (load(path) as PackedScene).instantiate()
	node.name = node_name
	_add(parent, node)


func _mesh(parent: Node, node_name: String, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	_add(parent, mi)
	mi.position = at
	return mi


func _block(parent: Node, node_name: String, size: Vector3, at: Vector3, mat_key: String, solid := true) -> Node3D:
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


func _collider(parent: Node, node_name: String, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	_add(parent, body)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	_add(body, col)
	return body


func _label(parent: Node, text: String, at: Vector3, yaw: float, size: int, color: Color, on_floor := false, centered := false) -> void:
	var l := Label3D.new()
	l.name = "Label_" + text.validate_node_name().replace(" ", "_").replace("/", "_")
	l.text = text
	l.font = DISPLAY if size >= 90 else MONO
	l.font_size = size
	l.pixel_size = 0.005
	l.modulate = color
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if on_floor or centered else HORIZONTAL_ALIGNMENT_LEFT
	_add(parent, l)
	l.position = at
	l.rotation = Vector3(-PI * 0.5 if on_floor else 0.0, yaw, 0.0)


## A Decal projects along its local -Y and its texture +X runs along its local +X, so the basis
## names the wall's facing: local -Y must point into the surface the mark sits on.
func _decal(parent: Node, node_name: String, texture: String, at: Vector3, size: Vector3, basis: Basis) -> void:
	var decal := Decal.new()
	decal.name = node_name
	decal.texture_albedo = load(texture)
	decal.size = size
	decal.upper_fade = 0.05
	decal.lower_fade = 0.05
	_add(parent, decal)
	decal.transform = Transform3D(basis, at)
