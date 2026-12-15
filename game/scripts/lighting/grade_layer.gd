## The post-process grade layer: one full-screen pass under the UI that grades the 3D frame with the
## preset's colour script. Lives in `environments/post/grade_layer.tscn`, instanced by every lighting
## preset and by the character stage (inside its SubViewport), so there is exactly one grade in the
## project and it is the same chain everywhere.
##
## The values come from `ColourScript`, which is the single source of truth; nothing here is a look
## decision.
class_name GradeLayer
extends CanvasLayer

const SHADER := preload("res://environments/post/grade.gdshader")

@export var preset := "exterior_haze"
## Time-based grain and the still-frame comparison are both fine with a moving hash; captures that need
## identical frames can pin the clock.
@export var animate_grain := true

var material: ShaderMaterial


func _ready() -> void:
	layer = -1
	material = ShaderMaterial.new()
	material.shader = SHADER
	apply()
	var rect := get_node_or_null(^"Grade") as ColorRect
	if rect:
		rect.material = material
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE


func apply() -> void:
	if material == null:
		return
	var values := ColourScript.uniforms(preset)
	for key in values:
		material.set_shader_parameter(key, values[key])
	material.set_shader_parameter("grain_time_scale", 1.0 if animate_grain else 0.0)


func set_preset(name: String) -> void:
	preset = name
	apply()
