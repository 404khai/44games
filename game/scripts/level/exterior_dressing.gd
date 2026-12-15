## Dresses the island traverse: the drop landing zone on the plateau, wayfinding landmarks on the
## ridges, the marsh crossing, the brutalist gun emplacements that flank the facility approach, the
## apron in front of the blast door, and the extraction beacon on the shore.
class_name ExteriorDressing
extends Node3D

const SIGN_FONT := "res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf"
const MONO_FONT := "res://assets/ui/fonts/SpaceMono-Bold.ttf"

var terrain: IslandTerrain
var asm: RoomBuilder
var hooks: Dictionary = {}
var _glow_materials: Dictionary = {}


func build(with_terrain: IslandTerrain, builder: RoomBuilder) -> Dictionary:
	terrain = with_terrain
	asm = builder
	asm.grid_origin = Vector3.ZERO
	_drop_zone()
	_landmarks()
	_wayfinding()
	_sightline_landmarks()
	_marsh_crossing()
	_facility_approach()
	_extraction()
	_facility_growth()
	asm.commit()
	return hooks


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, terrain.height_at(x, z), z)


# --- drop landing zone ---------------------------------------------------------------------------

## Tall silhouette landmarks: basalt spires that bracket the route so the traverse reads from any
## viewpoint, plus the warm sodium wash on the facility facade that marks the goal. The spires are
## near-black basalt against the pale haze: the style guide's rule that distant landmarks carry the
## silhouette, not the mid greys the terrain bands already use.
func _landmarks() -> void:
	var spires := [
		[Vector2(-104.0, -150.0), 5.2, 0.5], [Vector2(-88.0, -128.0), 3.4, 2.1],
		[Vector2(-124.0, -196.0), 4.2, 1.7],
		[Vector2(-59.0, -54.0), 4.6, 1.2], [Vector2(-40.0, -30.0), 2.9, 3.7],
		[Vector2(-96.0, -60.0), 3.6, 0.3],
		[Vector2(96.0, 96.0), 5.8, 0.9], [Vector2(112.0, 84.0), 3.8, 2.6],
		[Vector2(146.0, 96.0), 4.4, 2.2],
	]
	var rock := _load_mesh("res://assets/environment/vegetation/rock_a.glb", "rock_a")
	var rock2 := _load_mesh("res://assets/environment/vegetation/rock_b.glb", "rock_b")
	var i := 0
	for s in spires:
		var p: Vector3 = _ground(s[0].x, s[0].y)
		var mesh := rock if i % 2 == 0 else rock2
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = p + Vector3(0, -0.6, 0)
		mi.rotation.y = s[2]
		mi.scale = Vector3(s[1] * 0.7, s[1], s[1] * 0.7)
		mi.material_override = _basalt(0.9 + 0.06 * float(i % 3))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		i += 1


## Wet basalt: the darkest value in the exterior palette, so a spire holds its shape at 90 m while
## the terrain bands stay mid-key. Per-spire value variation keeps the group from reading as clones.
func _basalt(value: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.030, 0.036, 0.046) * value
	mat.roughness = 0.68
	mat.metallic = 0.0
	mat.specular = 0.5
	return mat


## Emissive pylons on the drop sightline: from the landing pad the player has to read the route
## through the haze before anything else is in view, so the ridge crest carries a lit mast and the
## second ridge answers it. Style guide §8.3: every vista needs one landmark in signal colour.
func _sightline_landmarks() -> void:
	# Heights are chosen against the drop viewpoint: the ground falls away from the pad, so a mast
	# only breaks the skyline from 130 m out at 26 m tall. The near mast is the exception: it stands
	# on the plateau edge and reads against the ridge instead.
	var pylons := [
		[Vector2(-86.0, -150.0), 10.0, Color("C8FF1E")],
		[Vector2(-88.0, -64.0), 24.0, Color("C8FF1E")],
		[Vector2(-46.0, -28.0), 30.0, Color("22E0D6")],
		[Vector2(24.0, 8.0), 26.0, Color("C8FF1E")],
	]
	for p in pylons:
		var base: Vector3 = _ground(p[0].x, p[0].y)
		# The head is oversized on purpose: a 0.9 m lamp at 100 m through this haze is a couple of
		# pixels, so the sightline markers carry a 3 m emissive plate instead.
		_beacon(base, float(p[1]), p[2], 3.0)


func _drop_zone() -> void:
	var c := Vector2(-96.0, -208.0)
	var y := terrain.height_at(c.x, c.y)
	hooks["drop"] = Vector3(c.x, y + 0.2, c.y)
	# A poured concrete pad, hazard-edged, with the drop markings painted on it.
	for i in 3:
		for j in 3:
			var pos := Vector3(c.x + (i - 1) * 4.0, y + 0.04, c.y + (j - 1) * 4.0)
			asm.prop("floor_4x4_hazard" if (i == 1 and j == 1) else "floor_4x4", pos, 0.0)
	asm.sign("00 // DROP", Vector3(c.x, y + 2.6, c.y - 6.2), 0.0, 150, Color("D9DCD6"))
	asm.sign("manta // 22", Vector3(c.x, y + 1.2, c.y - 5.9), 0.0, 96, Color("FF6A1A"), true)
	# Supply crates and a beacon mast: the one bright thing on the plateau, visible from the air.
	asm.prop("crate_1_2", Vector3(c.x + 5.4, y, c.y + 4.2), 0.2)
	asm.prop("crate_1_2", Vector3(c.x + 5.4, y + 1.2, c.y + 4.2), 0.5)
	asm.prop("crate_1_2", Vector3(c.x - 5.6, y, c.y + 5.0), 0.9)
	asm.prop("barrel", Vector3(c.x + 4.2, y, c.y - 3.4), 0.0)
	asm.prop("barrel", Vector3(c.x + 5.0, y, c.y - 2.8), 0.0)
	_beacon(Vector3(c.x - 6.0, y, c.y - 6.0), 9.0, Color("C8FF1E"))
	# A broken perimeter spur on the plateau edge: industrial debris for cover on the way out.
	asm.prop("spur_rusted", Vector3(c.x + 10.0, y, c.y + 9.0), 0.6)
	asm.prop("spur_rusted", Vector3(c.x - 11.0, y, c.y + 2.0), -0.9)


func _wayfinding() -> void:
	# Rusted industrial spurs and hazard posts marching along the route keep the player oriented
	# through the fog without a minimap.
	var marks := [
		Vector3(-78.0, 0, -142.0), Vector3(-56.0, 0, -92.0), Vector3(-66.0, 0, -40.0),
		Vector3(-30.0, 0, 16.0), Vector3(30.0, 0, 50.0), Vector3(86.0, 0, 56.0),
	]
	var i := 0
	for m in marks:
		var p := _ground(m.x, m.z)
		var yaw := float(i) * 0.37
		var piece := "spur_rusted" if i % 2 == 0 else "crate_1_2"
		if piece == "spur_rusted":
			asm.prop("spur_rusted", p, yaw)
		else:
			asm.prop("crate_1_2", p, yaw)
			asm.prop("crate_1_2", p + Vector3(1.3, 1.2, 0.2), yaw + 0.2)
		asm.sign("%02d" % (i + 1), p + Vector3(0, 2.4, 0), yaw, 130, Color("C8FF1E"), true)
		i += 1
	# Cover clusters beside the ridge pass: the yard where the first contact happens.
	for k in 5:
		var angle := float(k) * 1.31
		var p := _ground(-70.0 + cos(angle) * 9.0, -46.0 + sin(angle) * 10.0)
		if k % 2 == 0:
			asm.prop("crate_1_2", p, angle)
		else:
			asm.prop("barrel", p, angle)
			asm.prop("barrel", p + Vector3(0.8, 0, 0.6), angle)


func _marsh_crossing() -> void:
	# A storm-damaged catwalk run over the algae channel, with two gaps to jump and a vault crate
	# at each end. The channel is the one place the player cannot simply walk around.
	var from := Vector2(-2.0, 26.0)
	var to := Vector2(30.0, 40.0)
	var dir := (to - from).normalized()
	var yaw := atan2(dir.x, dir.y)
	var length := from.distance_to(to)
	var water_y := IslandTerrain.SEA_LEVEL + 1.4
	var spans := 5
	var span_len := length / spans
	for i in spans:
		var t := (i + 0.5) / spans
		var p := from.lerp(to, t)
		# Leave the third span out: that is the jump.
		if i == 2:
			continue
		var deck_y := maxf(terrain.height_at(p.x, p.y) + 0.9, water_y + 0.9)
		var centre := Vector3(p.x, deck_y, p.y)
		for s in 2:
			var off := dir * ((s - 0.5) * 2.0)
			asm.prop("catwalk_4m", centre + Vector3(off.x, 0.0, off.y), yaw)
		asm.prop("rail_4m", centre + Vector3(dir.x * 0.0, 0.0, dir.y * 0.0) + Vector3(-dir.y, 0, dir.x) * 0.6,
				yaw)
		if i % 2 == 0:
			asm.prop("pipe_bundle_4m", centre + Vector3(0, 0.5, 0) + Vector3(-dir.y, 0, dir.x) * 1.2, yaw)
	asm.prop("crate_1_2", _ground(from.x - 1.6, from.y - 1.0), yaw)
	asm.prop("crate_1_2", _ground(to.x + 1.8, to.y + 1.2), yaw)
	hooks["marsh"] = _ground(14.0, 33.0)


func _facility_approach() -> void:
	var pad: Dictionary = terrain.layout.get("facility_pad", {})
	if pad.is_empty():
		return
	var centre: Array = pad["center"]
	var cx := float(centre[0])
	var cz := float(centre[1])
	var y := float(pad["height"])
	# Two emplacements covering the ramp, angled at the approach. Both sit on the terrain they stand
	# on rather than at pad height, so they never float over the slope.
	for spot in [Vector2(cx - 30.0, cz - 12.0), Vector2(cx - 26.0, cz - 30.0)]:
		var g := _ground(spot.x, spot.y)
		asm.prop("emplacement", g + Vector3(0, -0.35, 0), 0.35 if spot.x > cx - 28.0 else -0.2)
	# Perimeter posts marching along the apron, each sunk to its own ground height.
	for i in 8:
		var p := _ground(cx - 40.0 + i * 4.5, cz - 40.0)
		asm.prop("column_4m", p + Vector3(0, -0.4, 0), 0.0)
	# Apron dressing: crates, barrels, pipes and a rusted spur by the door.
	asm.prop("crate_1_2", Vector3(cx - 12.0, y, cz - 20.0), 0.3)
	asm.prop("crate_1_2", Vector3(cx - 10.7, y, cz - 19.8), 0.1)
	asm.prop("barrel", Vector3(cx - 4.0, y, cz - 18.0), 0.0)
	asm.prop("barrel", Vector3(cx - 3.2, y, cz - 17.4), 0.0)
	asm.prop("spur_rusted", Vector3(cx - 18.0, y, cz - 34.0), 0.2)
	asm.prop("terminal_console", Vector3(cx + 0.0, y, cz - 22.0), PI)
	asm.sign("L96 // GATE 02", Vector3(cx - 22.0, y + 3.4, cz - 26.0), PI, 96, Color("FF6A1A"))
	_facade_wash(Vector3(cx, y, cz), Vector3(cx - 22.0, y + 0.2, cz - 26.0))
	hooks["approach"] = Vector3(cx - 22.0, y + 0.2, cz - 26.0)


## Two warm sodium uplights on the blast-door face: the only warm light in a cold, fog-lit
## exterior, so the goal reads as a lit object down the last stretch of the approach.
func _facade_wash(wall: Vector3, player_side: Vector3) -> void:
	for side in [-1.0, 1.0]:
		var lamp := SpotLight3D.new()
		lamp.position = wall + Vector3(side * 9.0, 1.2, 0.0)
		lamp.rotation = Vector3(deg_to_rad(-32.0), 0.0, 0.0)
		lamp.light_color = Color("FFA45C")
		lamp.light_energy = 4.5
		lamp.spot_range = 30.0
		lamp.spot_angle = 46.0
		lamp.spot_angle_attenuation = 0.9
		lamp.shadow_enabled = false
		add_child(lamp)
	var glow := _glow(Color("FFA45C"), 2.4)
	var strip := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.12, 12.0)
	strip.mesh = box
	strip.position = wall + Vector3(0.0, 3.6, 0.0)
	strip.material_override = glow
	add_child(strip)


func _extraction() -> void:
	var point := Vector2(168.0, 40.0)
	var p := _ground(point.x, point.y)
	hooks["extraction"] = p + Vector3(0, 0.2, 0)
	_beacon(p + Vector3(4.0, 0, 4.0), 12.0, Color("C8FF1E"))
	for k in 4:
		var a := float(k) * 1.57
		asm.prop("floor_4x4_hazard", p + Vector3(cos(a) * 4.0, 0.04, sin(a) * 4.0), a)
	asm.prop("crate_1_2", p + Vector3(-6.0, 0.0, 2.0), 0.0)
	asm.prop("crate_1_2", p + Vector3(-6.0, 1.2, 2.0), 0.4)
	asm.prop("crate_1_2", p + Vector3(-7.2, 0.0, 3.0), 0.2)
	asm.sign("EXT // LZ", p + Vector3(0, 3.2, 0), 0.0, 160, Color("C8FF1E"))
	asm.sign("return on board", p + Vector3(0, 2.4, 0), 0.0, 80, Color("8E9499"), true)


## Vines climbing the facility's outer walls and shrubs at their base: the brief asks for the
## vegetation to grow onto the building, not just to stand around it.
func _facility_growth() -> void:
	var vine := _load_mesh("res://assets/environment/vegetation/vine_a.glb", "vine_a_lod0")
	var shrub := _load_mesh("res://assets/environment/vegetation/shrub_a.glb", "shrub_a_lod0")
	if vine == null:
		return
	var origin: Vector3 = LevelParts.FACILITY_ORIGIN
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123
	# North face (the approach) and west face get the climbing growth; the east face is sheer.
	for i in 14:
		var x := origin.x + 2.0 + i * 2.5
		if x > origin.x + 34.0:
			break
		var m := MeshInstance3D.new()
		m.mesh = vine
		m.position = Vector3(x, origin.y + 0.4 + rng.randf_range(0.0, 0.8), origin.z - 0.16)
		m.rotation.y = PI * 0.5
		m.scale = Vector3.ONE * rng.randf_range(0.8, 1.35)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	for i in 8:
		var z := origin.z + 3.0 + i * 3.6
		var m := MeshInstance3D.new()
		m.mesh = vine
		m.position = Vector3(origin.x - 0.16, origin.y + 0.5 + rng.randf_range(0.0, 1.0), z)
		m.scale = Vector3.ONE * rng.randf_range(0.8, 1.3)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	if shrub:
		for i in 10:
			var along := float(i) / 9.0
			var p := Vector3(origin.x + along * 36.0, origin.y - 0.3, origin.z - 1.6)
			var m := MeshInstance3D.new()
			m.mesh = shrub
			m.position = p
			m.rotation.y = rng.randf() * TAU
			m.scale = Vector3.ONE * rng.randf_range(0.9, 1.6)
			add_child(m)


func _load_mesh(path: String, node_name: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var root := packed.instantiate()
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.name == node_name and mi.mesh:
			var mesh := mi.mesh
			root.free()
			return mesh
	root.free()
	return null


# --- emissive helpers ----------------------------------------------------------------------------

## A beacon mast: stacked slabs with a glowing core, readable through fog from a long way out.
func _beacon(base: Vector3, height: float, colour: Color, head_scale := 1.0) -> void:
	var mast := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.34, height, 0.34)
	mast.mesh = mesh
	mast.position = base + Vector3(0, height * 0.5, 0)
	var mast_mat := StandardMaterial3D.new()
	mast_mat.albedo_color = Color("34383D")
	mast_mat.roughness = 0.4
	mast_mat.metallic = 0.6
	mast.material_override = mast_mat
	add_child(mast)

	var core := MeshInstance3D.new()
	var core_mesh := BoxMesh.new()
	core_mesh.size = Vector3(0.16, height * 0.78, 0.16)
	core.mesh = core_mesh
	core.position = base + Vector3(0, height * 0.55, 0)
	core.material_override = _glow(colour, 3.2)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)

	var head := MeshInstance3D.new()
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.9, 0.22, 0.9) * head_scale
	head.mesh = head_mesh
	head.position = base + Vector3(0, height, 0)
	head.material_override = _glow(colour, 4.0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(head)

	var light := OmniLight3D.new()
	light.position = base + Vector3(0, height, 0)
	light.light_color = colour
	# A beacon marks the route with its plate and its bloom, not with a ball of lit fog: the omni is
	# a soft floor bounce and is told not to light the volumetric pass at all.
	light.light_energy = 0.6
	light.omni_range = 7.0
	light.light_volumetric_fog_energy = 0.0
	add_child(light)


func _glow(colour: Color, energy: float) -> StandardMaterial3D:
	var key := "%s_%.1f" % [colour.to_html(), energy]
	var mat: StandardMaterial3D = _glow_materials.get(key)
	if mat:
		return mat
	mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = colour
	mat.emission_enabled = true
	mat.emission = colour
	mat.emission_energy_multiplier = energy
	_glow_materials[key] = mat
	return mat
