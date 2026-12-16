## The landing zone, marked the way the drop team would mark one: a painted hazard ring on the
## ground, four bracket arms pointing at the centre, and a light column tall enough to be read from
## four hundred metres up. It is the only acid object in the fall, so it does the same job for the
## player as the beacon masts do for the level: one bright thing to steer at through the haze.
class_name LandingZone
extends Node3D

const ACID := Color("#C8FF1E")
const HAZARD := Color("#FFD21F")
const ORANGE := Color("#E5541C")

var radius := 2.4
## What the marker calls itself on the HUD chevron and in the landing probe.
var caption := "LZ 07"
var _ring: MeshInstance3D
var _halo: MeshInstance3D
var _beam: MeshInstance3D
var _head: MeshInstance3D
var _ring_material: StandardMaterial3D
var _beam_material: StandardMaterial3D
var _label: Label3D
var _clock := 0.0


func _ready() -> void:
	_build()


## Places the marker on the terrain at `at`, standing on its surface.
func place(at: Vector3, ground_y: float) -> void:
	global_position = Vector3(at.x, ground_y + 0.05, at.z)


func tick(delta: float, intensity := 1.0) -> void:
	_clock += delta
	var pulse := 0.65 + 0.35 * sin(_clock * 3.1)
	if _ring_material:
		_ring_material.emission_energy_multiplier = (1.3 + 1.8 * pulse) * intensity
	if _beam_material:
		_beam_material.albedo_color.a = (0.05 + 0.05 * pulse) * intensity
	if _head:
		_head.rotation.y += delta * 0.6
	if _label:
		_label.modulate.a = 0.55 + 0.45 * pulse


## The marker sheds its altitude aids the moment the boots are down: the 19 m halo and the 260 m
## light column exist to be read from four hundred metres up, and from two metres away they are the
## whole frame. What stays is the ring on the plate, the pip and the label — the part that says
## "you are standing on LZ 07".
func settle() -> void:
	if _halo:
		_halo.visible = false
	if _beam:
		_beam.visible = false
	if _ring_material:
		_ring_material.emission_energy_multiplier = 1.6


func _build() -> void:
	# Acid at 2.4: bright enough to be the one marker in the haze, low enough that AgX keeps its
	# colour instead of clipping it to white (the level threads' lesson on emissive values).
	_ring_material = _glow(ACID, 2.4)
	_ring = MeshInstance3D.new()
	_ring.name = "Ring"
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.16
	torus.outer_radius = radius
	torus.rings = 48
	torus.ring_segments = 8
	_ring.mesh = torus
	_ring.material_override = _ring_material
	_ring.rotation.x = deg_to_rad(90.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

	# A wide, faint halo a few metres out: from altitude the small ring is a pixel or two, and this
	# is what actually reads as a marked square of ground.
	_halo = MeshInstance3D.new()
	_halo.name = "Halo"
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 9.2
	halo_mesh.outer_radius = 9.6
	halo_mesh.rings = 64
	halo_mesh.ring_segments = 6
	_halo.mesh = halo_mesh
	var halo_material := _glow(HAZARD, 0.9)
	halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_material.albedo_color = Color(HAZARD, 0.34)
	_halo.material_override = halo_material
	_halo.rotation.x = deg_to_rad(90.0)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	# Four bracket arms, each two strokes, pointing inward.
	for i in 4:
		var angle := TAU * float(i) / 4.0
		var arm := Node3D.new()
		arm.rotation.y = angle
		add_child(arm)
		for stroke in 2:
			var piece := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(1.5, 0.05, 0.14)
			piece.mesh = box
			piece.material_override = _ring_material
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			piece.position = Vector3(radius + 0.85, 0.02, 0.0)
			piece.rotation.y = 0.0 if stroke == 0 else deg_to_rad(90.0)
			arm.add_child(piece)

	# Ground cross and centre pip.
	for i in 2:
		var tick := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(radius * 1.45, 0.03, 0.16)
		tick.mesh = box
		tick.material_override = _glow(HAZARD, 1.2)
		tick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tick.rotation.y = 0.0 if i == 0 else deg_to_rad(90.0)
		tick.position.y = 0.02
		add_child(tick)

	# The light column: what the player steers at while the ground is still a texture.
	_beam = MeshInstance3D.new()
	_beam.name = "Beam"
	var column := CylinderMesh.new()
	column.top_radius = 0.22
	column.bottom_radius = 0.32
	column.height = 260.0
	column.radial_segments = 12
	column.cap_top = false
	column.cap_bottom = false
	_beam.mesh = column
	_beam_material = StandardMaterial3D.new()
	_beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_material.albedo_color = Color(ACID, 0.05)
	_beam_material.disable_receive_shadows = true
	_beam.material_override = _beam_material
	_beam.position.y = 130.0
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)

	_head = MeshInstance3D.new()
	var pip := SphereMesh.new()
	pip.radius = 0.26
	pip.height = 0.52
	_head.mesh = pip
	_head.material_override = _glow(ORANGE, 2.0)
	_head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_head.position.y = 2.4
	add_child(_head)

	_label = Label3D.new()
	_label.text = "LZ  07"
	_label.font = preload("res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf")
	_label.font_size = 220
	_label.pixel_size = 0.95 / 220.0
	_label.modulate = ACID
	_label.outline_size = 0
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 3.2
	_label.shaded = false
	add_child(_label)


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
