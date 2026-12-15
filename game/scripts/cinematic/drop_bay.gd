## The drop bay the intro opens in: a real-scale aft troop bay with an open ramp, built to the
## style guide (hull white, orange livery, hazard banding, amber practicals, an acid jumpmaster
## strip) and docked to the airship asset, which supplies the hull, booms and engine glow around
## it. Sizes are metres and the floor top sits at y = 0.
class_name DropBay
extends Node3D

const SHIP_SCENE := "res://assets/props/airship/airship.glb"
const SHIP_SCALE := 1.72

const HALF_WIDTH := 2.3
const HALF_LENGTH := 2.6
const HEIGHT := 2.9
const DOOR_HALF_WIDTH := 2.05
const DOOR_HEIGHT := 2.45

const HULL_WHITE := Color("#D9DCD6")
## The bay's inside paint: hull white taken down a step, the way the facility kit is darkened at
## assembly. The compartment is lit by its own practicals, so its paint is what makes the walls read
## as walls instead of as the same value as the light on them.
const PANEL := Color("#A8ADA6")
const ORANGE := Color("#E5541C")
const GRAPHITE := Color("#1C1E21")
const GUNMETAL := Color("#34383D")
const STEEL := Color("#8E9499")
const HAZARD := Color("#FFD21F")
const ACID := Color("#C8FF1E")
const AMBER := Color("#EDDD5C")
const AMBER_LAMP := Color("#FFB066")

var jumpmaster_light: MeshInstance3D
var jumpmaster_clear := false
var flag: BayFlag
var _amber: Array[OmniLight3D] = []
## Authored energy per amber practical, in the order they are built: the two aft wall lamps carry the
## bench the squad stands on, the two forward lamps carry the ramp threshold.
var _amber_energy: Array[float] = []
var _band_lights: Array[MeshInstance3D] = []
var _ship: Node3D
var _deck_body: StaticBody3D
var _fonts := {
	"display": preload("res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf"),
	"mono": preload("res://assets/ui/fonts/SpaceMono-Regular.ttf"),
}


func _ready() -> void:
	_build_interior()
	_build_exterior()
	_build_lights()
	_build_collision()
	_build_ship()
	flag = BayFlag.new()
	flag.name = "SlipstreamFlag"
	flag.position = Vector3(-(HALF_WIDTH - 0.55), 0.0, HALF_LENGTH - 0.45)
	add_child(flag)


## Eye position of a runner standing on the stand mark, facing out of the door (+Z).
func eye_point() -> Vector3:
	return to_global(Vector3(0.0, 1.6, -0.5))


func stand_mark() -> Vector3:
	return to_global(Vector3(0.0, 0.0, -0.6))


## Where the intro hands control over: one stride short of the lip, still on the deck.
func edge_mark() -> Vector3:
	return to_global(Vector3(0.0, 0.02, HALF_LENGTH - 1.15))


## Where the runner leaves the ship: just past the ramp lip.
func door_mouth() -> Vector3:
	return to_global(Vector3(0.0, 0.0, HALF_LENGTH + 0.35))


## Horizontal distance from a point to the ramp lip's midpoint.
func lip_distance(from: Vector3) -> float:
	var lip := to_global(Vector3(0.0, 0.0, HALF_LENGTH))
	return Vector2(from.x - lip.x, from.z - lip.z).length()


## True once the runner is in the last stride before the open air.
func is_at_edge(from: Vector3, tolerance := 1.7) -> bool:
	return to_local(from).z >= HALF_LENGTH - tolerance


## True once the runner has stepped off the deck into the open air.
func is_past_lip(from: Vector3) -> bool:
	var local := to_local(from)
	return local.z > HALF_LENGTH + 0.12 or local.y < -0.6


## Where a squad mate stands in the bay: -1 and +1 pick the side benches.
func squad_mark(side: float) -> Vector3:
	# Forward of the shoulder rig's boom, flanking the ramp, so the squad frames the runner instead
	# of standing between the camera and them.
	return to_global(Vector3(side * (HALF_WIDTH - 0.62), 0.02, 0.95))


func set_wind(speed: float) -> void:
	if flag:
		flag.set_wind(speed)


func update_lights(t: float, power: float) -> void:
	for i in _amber.size():
		var flicker := 0.92 + 0.08 * sin(t * (7.0 + float(i) * 1.7) + float(i))
		_amber[i].light_energy = _amber_energy[i] * power * flicker
	if jumpmaster_light:
		var pulse := 0.65 + 0.35 * sin(t * 5.4)
		var mat := jumpmaster_light.material_override as StandardMaterial3D
		if mat:
			# A jump light, not a hole in the frame: 1.6 still blooms the acid through AgX with its
			# colour intact (style guide §3.5) without washing the threshold green.
			mat.emission_energy_multiplier = (1.6 if jumpmaster_clear else 0.6) * (0.75 + 0.25 * pulse)
			mat.emission = ACID if jumpmaster_clear else Color("#4A5023")


# --- Interior ---------------------------------------------------------------

func _build_interior() -> void:
	var hull := _material(PANEL, 0.62)
	var deck := _material(Color("#26292D"), 0.45)
	var dark := _material(GUNMETAL, 0.35, 0.4)
	var orange := _material(ORANGE, 0.45)

	# Deck plate and the raised walkway down the middle.
	_box(Vector3(HALF_WIDTH * 2.0, 0.16, HALF_LENGTH * 2.0), Vector3(0, -0.08, 0), deck)
	# Graphite skirt up to hip height, the way the style guide's interiors break at a seam.
	for side in [-1.0, 1.0]:
		_box(Vector3(0.05, 0.5, HALF_LENGTH * 2.0 - 0.2), Vector3(side * (HALF_WIDTH - 0.04), 0.25, 0),
				_material(Color("#2E3237"), 0.45))
	for z in [-1.9, -0.6, 0.7, 2.0]:
		_box(Vector3(HALF_WIDTH * 2.0 - 0.5, 0.012, 0.06), Vector3(0, 0.006, z), dark)

	# Ceiling: a graphite lid with a recessed bone spine. A hull-white ceiling over a hull-white room
	# is the same value everywhere the camera looks; the dark lid is what gives the compartment a top
	# and lets the amber strips read as sources against it.
	_box(Vector3(HALF_WIDTH * 2.0, 0.12, HALF_LENGTH * 2.0), Vector3(0, HEIGHT + 0.06, 0),
			_material(Color("#2A2D31"), 0.45))
	_box(Vector3(0.9, 0.14, HALF_LENGTH * 2.0 - 0.6), Vector3(0, HEIGHT - 0.02, 0), hull)
	_wall(Vector3(-HALF_WIDTH, 0, 0), Vector3(0.12, HEIGHT, HALF_LENGTH * 2.0), hull, 0.45)
	_wall(Vector3(HALF_WIDTH, 0, 0), Vector3(0.12, HEIGHT, HALF_LENGTH * 2.0), hull, 0.45)
	_wall(Vector3(0, 0, -HALF_LENGTH), Vector3(HALF_WIDTH * 2.0, HEIGHT, 0.12), hull, 0.0)

	# Orange livery band and a hazard band at hip height, following the seams.
	for side in [-1.0, 1.0]:
		_box(Vector3(0.02, 0.42, HALF_LENGTH * 2.0 - 0.3), Vector3(side * (HALF_WIDTH - 0.07), 1.15, 0), orange)
		_hazard_band(side * (HALF_WIDTH - 0.08), 0.62, 1.6)

	# Structural frames: chamfered C-channels wrapping floor, wall and ceiling.
	for z in [-2.3, -1.1, 0.1, 1.3, 2.5]:
		for side in [-1.0, 1.0]:
			_box(Vector3(0.16, HEIGHT, 0.2), Vector3(side * (HALF_WIDTH - 0.09), HEIGHT * 0.5, z), dark)
		_box(Vector3(HALF_WIDTH * 2.0, 0.2, 0.2), Vector3(0, HEIGHT - 0.1, z), dark)

	# Aft aperture frame: header, jambs and the door furniture it carries.
	_box(Vector3(DOOR_HALF_WIDTH * 2.0 + 0.7, HEIGHT - DOOR_HEIGHT, 0.34),
			Vector3(0, DOOR_HEIGHT + (HEIGHT - DOOR_HEIGHT) * 0.5, HALF_LENGTH - 0.02), dark)
	for side in [-1.0, 1.0]:
		_box(Vector3(HALF_WIDTH - DOOR_HALF_WIDTH, HEIGHT, 0.34),
				Vector3(side * (HALF_WIDTH + DOOR_HALF_WIDTH) * 0.5, HEIGHT * 0.5, HALF_LENGTH - 0.02), dark)

	# Ramp lip and threshold: steel plate, hazard chevrons, acid jump chevrons.
	_box(Vector3(DOOR_HALF_WIDTH * 2.0, 0.06, 0.6), Vector3(0, 0.02, HALF_LENGTH - 0.32), _material(STEEL, 0.32, 0.9))
	_hazard_chevrons(HALF_LENGTH - 0.06)
	_box(Vector3(DOOR_HALF_WIDTH * 2.0 - 0.4, 0.02, 0.05), Vector3(0, 0.055, HALF_LENGTH - 0.62), _glow(ACID, 1.2))
	# Acid jump marks on the deck: three short bars pointing out of the ramp.
	for i in 3:
		_box(Vector3(1.5 - float(i) * 0.3, 0.01, 0.09),
				Vector3(0, 0.062, HALF_LENGTH - 0.75 - float(i) * 0.34), _glow(ACID, 1.1), true)

	# Benches, lockers and the aft bulkhead furniture that says "troop bay, not corridor".
	for side in [-1.0, 1.0]:
		_box(Vector3(0.5, 0.1, 2.4), Vector3(side * (HALF_WIDTH - 0.36), 0.52, -0.5), dark)
		_box(Vector3(0.14, 0.62, 2.4), Vector3(side * (HALF_WIDTH - 0.16), 0.9, -0.5), hull)
		for z in [-1.4, 0.4]:
			_box(Vector3(0.42, 0.5, 0.12), Vector3(side * (HALF_WIDTH - 0.4), 0.26, z), dark)
	_box(Vector3(0.7, 1.5, 1.6), Vector3(-HALF_WIDTH + 0.5, 0.75, -1.95), _material(PANEL, 0.55))
	_box(Vector3(0.06, 0.28, 1.6), Vector3(-HALF_WIDTH + 0.16, 1.18, -1.95), _material(ORANGE, 0.45))

	# The runner's drop crate rack, under the back wall.
	_box(Vector3(2.2, 0.9, 0.6), Vector3(0.9, 0.45, -2.1), _material(GUNMETAL, 0.5))

	# Graphics: bay number, function labels, a seal band and the jump instruction.
	_label("02", Vector3(0, 1.95, -HALF_LENGTH + 0.08), 1.15, ORANGE, "display")
	_label("SEAL  -  SEAL  -  SEAL", Vector3(0.0, 2.62, -HALF_LENGTH + 0.08), 0.3, STEEL, "mono")
	_label("DROP BAY  //  02", Vector3(-HALF_WIDTH + 0.07, 2.05, 1.1), 0.34, HULL_WHITE, "mono", -90.0)
	_label("JUMP", Vector3(0, DOOR_HEIGHT + 0.22, HALF_LENGTH - 0.16), 0.42, ACID, "display")
	_label("C-1", Vector3(-HALF_WIDTH + 0.07, 1.35, -1.95), 0.34, HULL_WHITE, "mono", -90.0)
	_label("manta", Vector3(HALF_WIDTH - 0.07, 1.62, 1.4), 0.3, GRAPHITE, "display", 90.0)


func _build_exterior() -> void:
	# The bay's own hull skin, so the ship reads as though the camera is inside a real fuselage.
	var hull := _material(HULL_WHITE, 0.62)
	var orange := _material(ORANGE, 0.45)
	var dark := _material(GUNMETAL, 0.35, 0.4)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.12, HEIGHT + 0.7, HALF_LENGTH * 2.0 + 0.6),
				Vector3(side * (HALF_WIDTH + 0.42), (HEIGHT + 0.7) * 0.5 - 0.1, -0.15), hull)
		_box(Vector3(0.07, 0.34, HALF_LENGTH * 2.0 + 0.4), Vector3(side * (HALF_WIDTH + 0.5), 2.55, -0.15), orange)
		_box(Vector3(0.07, 0.08, HALF_LENGTH * 2.0 + 0.4), Vector3(side * (HALF_WIDTH + 0.5), 2.31, -0.15), dark)
		# Mounting struts down to the thruster pods.
		for z in [-1.2, 0.4]:
			_box(Vector3(0.7, 0.12, 0.16), Vector3(side * (HALF_WIDTH + 0.75), 0.72, z), dark)
	# Roof: a chamfered cap with two spar beams, so the silhouette is a ship section, not a crate.
	_box(Vector3(HALF_WIDTH * 2.0 + 1.1, 0.14, HALF_LENGTH * 2.0 + 0.6), Vector3(0, HEIGHT + 0.14, -0.15), hull)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.22, 0.2, HALF_LENGTH * 2.0 + 0.6), Vector3(side * (HALF_WIDTH * 0.55), HEIGHT + 0.3, -0.15), dark)
	# Outer ramp surround: a header over the opening and a jamb either side, never a full wall.
	var surround := HEIGHT + 0.9
	_box(Vector3(HALF_WIDTH * 2.0 + 0.9, surround - DOOR_HEIGHT, 0.18),
			Vector3(0, DOOR_HEIGHT + (surround - DOOR_HEIGHT) * 0.5 - 0.1, HALF_LENGTH + 0.22), hull)
	for side in [-1.0, 1.0]:
		_box(Vector3(HALF_WIDTH + 0.45 - DOOR_HALF_WIDTH, surround, 0.18),
				Vector3(side * (DOOR_HALF_WIDTH + (HALF_WIDTH + 0.45 - DOOR_HALF_WIDTH) * 0.5),
						surround * 0.5 - 0.1, HALF_LENGTH + 0.22), hull)
	for side in [-1.0, 1.0]:
		var pod := Node3D.new()
		pod.position = Vector3(side * (HALF_WIDTH + 1.05), 0.42, HALF_LENGTH - 1.0)
		add_child(pod)
		_pod(pod, hull, dark, orange)
	_label("22", Vector3(HALF_WIDTH + 0.46, 1.9, 0.6), 1.5, ORANGE, "display", 90.0)
	_label("22", Vector3(-HALF_WIDTH - 0.46, 1.9, 0.6), 1.5, ORANGE, "display", -90.0)
	_label("manta", Vector3(HALF_WIDTH + 0.46, 1.05, -1.6), 0.5, GRAPHITE, "display", 90.0)


## Thruster pod on the ramp side: a nacelle stub with a glowing nozzle the camera can see past.
func _pod(parent: Node3D, hull: Material, dark: Material, orange: Material) -> void:
	var body := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.42
	cylinder.bottom_radius = 0.36
	cylinder.height = 1.9
	cylinder.radial_segments = 16
	body.mesh = cylinder
	body.material_override = hull
	body.rotation.x = deg_to_rad(90.0)
	body.position = Vector3(0, 0, 0.35)
	parent.add_child(body)
	var band := MeshInstance3D.new()
	var ring := CylinderMesh.new()
	ring.top_radius = 0.44
	ring.bottom_radius = 0.44
	ring.height = 0.26
	ring.radial_segments = 16
	band.mesh = ring
	band.material_override = orange
	band.rotation.x = deg_to_rad(90.0)
	band.position = Vector3(0, 0, -0.2)
	parent.add_child(band)
	var nozzle := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.42
	cone.bottom_radius = 0.28
	cone.height = 0.5
	cone.radial_segments = 16
	nozzle.mesh = cone
	nozzle.material_override = dark
	nozzle.rotation.x = deg_to_rad(90.0)
	nozzle.position = Vector3(0, 0, 1.45)
	parent.add_child(nozzle)
	var core := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.26
	disc.bottom_radius = 0.26
	disc.height = 0.06
	disc.radial_segments = 16
	core.mesh = disc
	core.material_override = _glow(Color("#FFB066"), 2.6)
	core.rotation.x = deg_to_rad(90.0)
	core.position = Vector3(0, 0, 1.68)
	parent.add_child(core)
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, 0, 2.2)
	glow.light_color = Color("#FF9A4D")
	glow.light_energy = 1.6
	glow.omni_range = 5.0
	parent.add_child(glow)


func _build_collision() -> void:
	# The bay is walkable now: the deck, the two side walls and the aft bulkhead are real bodies on
	# the standard world layer, so the runner can stand at the ramp, be nudged toward it, and can
	# only leave the ship through the open door.
	_deck_body = StaticBody3D.new()
	_deck_body.name = "DeckBody"
	_deck_body.collision_layer = 1
	_deck_body.collision_mask = 0
	add_child(_deck_body)
	_solid(Vector3(HALF_WIDTH * 2.0, 0.16, HALF_LENGTH * 2.0), Vector3(0.0, -0.08, 0.0))
	for side in [-1.0, 1.0]:
		_solid(Vector3(0.12, HEIGHT, HALF_LENGTH * 2.0), Vector3(side * (HALF_WIDTH + 0.06), HEIGHT * 0.5, 0.0))
	# The aft bulkhead, and the two jambs either side of the open ramp.
	_solid(Vector3(HALF_WIDTH * 2.0, HEIGHT, 0.12), Vector3(0.0, HEIGHT * 0.5, -HALF_LENGTH - 0.06))
	for side in [-1.0, 1.0]:
		var width := HALF_WIDTH - DOOR_HALF_WIDTH
		_solid(Vector3(width + 0.12, HEIGHT, 0.3),
				Vector3(side * (DOOR_HALF_WIDTH + width * 0.5), HEIGHT * 0.5, HALF_LENGTH - 0.14))


func _solid(size: Vector3, at: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	_deck_body.add_child(shape)


func tick(delta: float) -> void:
	if flag:
		flag.tick(delta)


func _build_lights() -> void:
	# The bay is a lit compartment, not a softbox: four amber practicals down the walls are the
	# dominant source, one narrow warm work spot puts a pool on the deck, and the acid jump strip is
	# an accent on the threshold. Every white surface here used to sit at the same value as the light
	# on it (three unshaded ceiling slabs at 2.4, a white key omni and a 5.5 rim), which is what made
	# the walls disappear and the squad read as flat cutouts.
	for side in [-1.0, 1.0]:
		for z in [-1.5, 0.6]:
			var strip := _box(Vector3(0.09, 0.05, 0.8),
					Vector3(side * (HALF_WIDTH - 0.2), 2.62, z), _glow(AMBER, 1.9), true)
			_band_lights.append(strip)
			var light := OmniLight3D.new()
			light.position = Vector3(side * (HALF_WIDTH - 0.5), 2.35, z)
			light.light_color = AMBER_LAMP
			light.light_energy = 3.2 if z < 0.0 else 2.6
			_amber_energy.append(light.light_energy)
			light.omni_range = 4.2
			light.omni_attenuation = 1.8
			# All four cast: the frames, the benches and the squad break the walls into pools, which
			# is what makes the bay read as an enclosed compartment rather than a lit box.
			light.shadow_enabled = true
			add_child(light)
			_amber.append(light)
	for z in [-1.5, 0.0, 1.5]:
		_box(Vector3(1.1, 0.05, 0.1), Vector3(0, HEIGHT - 0.06, z), _glow(Color("#F2E4CE"), 1.5), true)
	var key := OmniLight3D.new()
	key.position = Vector3(0.0, HEIGHT - 0.45, 0.4)
	key.light_color = Color("#E8D6BE")
	key.light_energy = 0.35
	key.omni_range = 5.0
	add_child(key)

	var work := SpotLight3D.new()
	work.position = Vector3(0, HEIGHT - 0.1, -1.2)
	work.rotation.x = deg_to_rad(-90)
	work.light_color = Color("#F1E3CC")
	work.light_energy = 1.3
	work.spot_range = 7.0
	work.spot_angle = 34.0
	work.light_volumetric_fog_energy = 0.55
	work.shadow_enabled = true
	add_child(work)

	var rim := SpotLight3D.new()
	rim.position = Vector3(1.6, HEIGHT + 1.2, HALF_LENGTH + 2.4)
	rim.light_color = Color("#CFE4F2")
	rim.light_energy = 3.2
	rim.spot_range = 12.0
	rim.spot_angle = 34.0
	rim.light_volumetric_fog_energy = 0.7
	add_child(rim)
	rim.look_at(to_global(Vector3(0.0, 1.1, HALF_LENGTH - 0.4)))

	jumpmaster_light = _box(Vector3(DOOR_HALF_WIDTH * 1.4, 0.08, 0.1),
			Vector3(0, DOOR_HEIGHT - 0.04, HALF_LENGTH - 0.2), _glow(Color("#4A5023"), 1.0), true)
	var jump := OmniLight3D.new()
	jump.position = Vector3(0, DOOR_HEIGHT - 0.25, HALF_LENGTH - 0.4)
	jump.light_color = ACID
	jump.light_energy = 0.35
	jump.omni_range = 2.4
	add_child(jump)
	_amber.append(jump)
	_amber_energy.append(jump.light_energy)


func _build_ship() -> void:
	var packed := load(SHIP_SCENE) as PackedScene
	if packed == null:
		return
	_ship = packed.instantiate() as Node3D
	_ship.name = "Airship"
	# The asset's aft hatch sits at the bay's back wall: the bay is the ship's rear ramp module.
	_ship.scale = Vector3.ONE * SHIP_SCALE
	_ship.position = Vector3(0.0, 0.15, -HALF_LENGTH - 5.6)
	add_child(_ship)
	for part in ["Air_AftRamp", "Air_AftHatch"]:
		var node := _ship.find_child(part, true, false)
		if node:
			(node as Node3D).visible = false


# --- Primitives -------------------------------------------------------------

func _box(size: Vector3, at: Vector3, material: Material, no_cast := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if no_cast else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(instance)
	return instance


func _wall(at: Vector3, size: Vector3, material: Material, _inset := 0.0) -> void:
	# Walls are always centred on the compartment height: an uncentred bulkhead leaves the top
	# half of the compartment open to the sky.
	_box(size, Vector3(at.x, HEIGHT * 0.5, at.z), material)


func _chevron(material: Material) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.6, 0.012, 0.09)
	var arm_a := MeshInstance3D.new()
	arm_a.mesh = mesh
	arm_a.material_override = material
	var arm_b := MeshInstance3D.new()
	arm_b.mesh = mesh
	arm_b.material_override = material
	var holder := Node3D.new()
	arm_a.rotation.y = deg_to_rad(32.0)
	arm_b.rotation.y = deg_to_rad(-32.0)
	arm_a.position.x = -0.33
	arm_b.position.x = 0.33
	holder.add_child(arm_a)
	holder.add_child(arm_b)
	add_child(holder)
	return holder


func _hazard_band(x: float, y: float, length: float) -> void:
	var step := 0.34
	var count := int(length / step)
	for i in count:
		var material := _material(HAZARD if i % 2 == 0 else GRAPHITE, 0.5)
		var strip := _box(Vector3(0.02, 0.1, step * 0.72),
				Vector3(x, y, -length * 0.5 + float(i) * step + step * 0.5), material)
		# Stripes run across the wall plane, so they read as 45 degree hazard banding.
		strip.rotation.x = deg_to_rad(38.0)


func _hazard_chevrons(z: float) -> void:
	# One band of 45-degree hazard stripes along the ramp lip, the way a real edge is marked.
	var step := 0.3
	var count := int(DOOR_HALF_WIDTH * 2.1 / step)
	for i in count:
		var strip := _box(Vector3(0.1, 0.008, 0.44), Vector3.ZERO, _material(HAZARD, 0.45))
		strip.rotation.y = deg_to_rad(45.0)
		strip.position = Vector3(-DOOR_HALF_WIDTH * 1.05 + float(i) * step + step * 0.5, 0.061, z - 0.18)


func _label(text: String, at: Vector3, size: float, color: Color, font_key: String, yaw := 0.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = _fonts[font_key]
	label.font_size = 220
	label.pixel_size = size / 220.0
	label.modulate = color
	label.outline_size = 0
	label.position = at
	label.rotation.y = deg_to_rad(yaw)
	label.shaded = true
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(label)
	return label


func _material(color: Color, roughness := 0.5, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
