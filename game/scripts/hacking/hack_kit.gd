## Small construction helpers for the hacking props: flat signal materials in the style guide's
## palette, primitive meshes, and stereographic world labels. Keeps the device and target scripts
## to their behaviour instead of forty lines of mesh setup each.
class_name HackKit
extends RefCounted

const FONT_MONO := "res://assets/ui/fonts/SpaceMono-Bold.ttf"
const FONT_DISPLAY := "res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf"

## Style guide palette tokens (docs/style-guide.md §2).
const VOID := Color("#0A0B0D")
const GRAPHITE := Color("#1C1E21")
const GUNMETAL := Color("#34383D")
const CONCRETE := Color("#6B7177")
const STEEL := Color("#8E9499")
const HULL_WHITE := Color("#D9DCD6")
const BONE := Color("#E6E8E3")
const ACID := Color("#C8FF1E")
const SIGNAL_RED := Color("#FF2A3D")
const SAFETY_ORANGE := Color("#FF6A1A")
const HAZARD_YELLOW := Color("#FFD21F")
const MAGENTA := Color("#FF1E9E")
const CYAN := Color("#22E0D6")
const VIOLET := Color("#7A2CFF")
const COBALT := Color("#1E35C8")


## Painted hard-shell: flat colour, satin.
static func paint(colour: Color, roughness := 0.45) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = roughness
	mat.metallic = 0.0
	return mat


## Bare or anodised metal.
static func metal(colour := STEEL, roughness := 0.34) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = roughness
	mat.metallic = 1.0
	return mat


## Unshaded HDR emissive: signal lamps, screens, light strips. Energy above 1 blooms.
static func glow(colour: Color, energy := 3.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = colour
	mat.emission_enabled = true
	mat.emission = colour
	mat.emission_energy_multiplier = energy
	return mat


## A dark glass screen with a faint emissive face, for the deck and the tablet.
static func screen(colour := CYAN, energy := 0.6) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = VOID
	mat.roughness = 0.12
	mat.metallic = 0.2
	mat.emission_enabled = true
	mat.emission = colour
	mat.emission_energy_multiplier = energy
	return mat


## Box mesh child. Returns it so the caller can keep a reference.
static func box(parent: Node, size: Vector3, at: Vector3, material: Material, box_name := "Box") -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = box_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(instance)
	return instance


static func cylinder(parent: Node, radius: float, height: float, at: Vector3, material: Material,
		cylinder_name := "Cyl", axis := Vector3.UP) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	var instance := MeshInstance3D.new()
	instance.name = cylinder_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if not axis.is_equal_approx(Vector3.UP):
		instance.basis = Basis(Quaternion(Vector3.UP, axis.normalized()))
	parent.add_child(instance)
	return instance


## Unshaded world text, following the style guide's decal lettering rules.
static func label(parent: Node, text: String, at: Vector3, yaw := 0.0, size := 64,
		colour := BONE, mono := true, billboard := false) -> Label3D:
	var node := Label3D.new()
	node.text = text
	node.font = load(FONT_MONO if mono else FONT_DISPLAY)
	node.font_size = size
	node.modulate = colour
	node.outline_size = size / 12
	node.outline_modulate = Color(VOID, 0.85)
	node.pixel_size = 0.0035
	node.shaded = false
	node.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	node.no_depth_test = false
	node.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	parent.add_child(node)
	return node


## Unshaded line strip as a thin box: the world-space beam the deck draws to its target.
static func beam(parent: Node, length: float, thickness: float, material: Material,
		beam_name := "Beam") -> MeshInstance3D:
	return box(parent, Vector3(thickness, thickness, length), Vector3(0, 0, -length * 0.5),
			material, beam_name)


## Bright point light used for arcs, hack pulses and screen spill.
static func flash(parent: Node, at: Vector3, colour: Color, energy := 4.0, light_range := 6.0,
		flash_name := "Flash") -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.name = flash_name
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.omni_range = light_range
	lamp.omni_attenuation = 1.4
	lamp.shadow_enabled = false
	lamp.light_volumetric_fog_energy = 2.0
	lamp.position = at
	parent.add_child(lamp)
	return lamp


## Deterministic-ish jitter for glitch and electrical placement.
static func jitter(amount: float) -> Vector3:
	return Vector3(randf_range(-amount, amount), randf_range(-amount, amount), randf_range(-amount, amount))
