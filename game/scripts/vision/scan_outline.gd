## A resolved contact's cage: the same geometry-derived wireframe the cyber sight uses, drawn with the
## depth test off so a WARDEN behind a wall still reads.
##
## `GeometryOutline.build_mesh()` does the geometry (real mesh bounds, braces, mid edges) and
## `height()` gives the sweep, so this is a material decision plus a lifetime, not a second
## implementation.
class_name ScanOutline
extends GeometryOutline

const SCAN_SHADER := preload("res://resources/vision/vision_scan_outline.gdshader")

var lifetime := 3.0
var age := 0.0


static func attach(root: Node3D, colour: Color, seconds: float, energy := 2.0) -> ScanOutline:
	var outline := ScanOutline.new()
	outline.name = "ScanOutline"
	outline.mesh = GeometryOutline.build_mesh(root, false)
	outline.material = ShaderMaterial.new()
	outline.material.shader = SCAN_SHADER
	outline.material.set_shader_parameter("colour", colour)
	outline.material.set_shader_parameter("energy", energy)
	outline.material_override = outline.material
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	outline.extra_cull_margin = 2.0
	outline.lifetime = seconds
	root.add_child(outline)
	return outline


func _process(delta: float) -> void:
	age += delta
	var left := lifetime - age
	# Fade over the last second and sweep the lock band up the cage once, then park it at the top.
	set_alpha(clampf(left, 0.0, 1.0))
	if material:
		material.set_shader_parameter("scan_y", minf(1.0, age * 1.6) * height())
	if left <= 0.0:
		queue_free()
