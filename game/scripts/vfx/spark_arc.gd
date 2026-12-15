## Draws one electric arc as crisp jagged geometry.
##
## The style guide says particles are geometric, never organic: an arc here is a two-triangle cross
## section swept along a jittered polyline, drawn unshaded and additively with an HDR core, so glow
## softens it and it reads through volumetric fog at gameplay distance. The mesh is rebuilt per
## strike (a few hundred triangles), which is cheaper than simulating arcs continuously.
class_name SparkArc
extends MeshInstance3D

var arc_material: StandardMaterial3D
var core_material: StandardMaterial3D
var width := 0.03
var segments := 7
var jitter := 0.28
var _rng := RandomNumberGenerator.new()
var _mesh := ArrayMesh.new()


func _ready() -> void:
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rng.randomize()


func configure(tint: Color, arc_width: float, intensity: float) -> void:
	width = arc_width
	arc_material = _material(tint, intensity, 0.55)
	core_material = _material(Color(1.0, 0.97, 0.92, 1.0), intensity * 1.9, 0.30)


func _material(tint: Color, intensity: float, thickness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(tint.r * intensity, tint.g * intensity, tint.b * intensity, 1.0)
	m.disable_receive_shadows = true
	m.set_meta("thickness", thickness)
	return m


## Rebuilds the arc between two local points and makes it visible.
func strike(from: Vector3, to: Vector3) -> void:
	if arc_material == null:
		return
	var bolt := PackedVector3Array()
	var dir := (to - from).normalized()
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := dir.cross(side).normalized()
	for i in segments + 1:
		var t := float(i) / segments
		var point := from.lerp(to, t)
		var envelope := sin(PI * t)
		var wobble := _rng.randf_range(-1.0, 1.0) * jitter * envelope
		var wobble2 := _rng.randf_range(-1.0, 1.0) * jitter * envelope
		bolt.append(point + side * wobble + up * wobble2)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(arc_material)
	var core := SurfaceTool.new()
	core.begin(Mesh.PRIMITIVE_TRIANGLES)
	core.set_material(core_material)
	_sweep(st, bolt, width)
	_sweep(core, bolt, width * 0.45)
	_mesh.clear_surfaces()
	_mesh = st.commit()
	core.commit(_mesh)
	mesh = _mesh
	visible = true


## Sweeps a two-triangle cross section along the polyline. Ends fade to nothing via vertex colour.
func _sweep(st: SurfaceTool, points: PackedVector3Array, thickness: float) -> void:
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var dir := (b - a).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		var up := dir.cross(side).normalized()
		var fade_a := 1.0 - absf(float(i) / (points.size() - 1) - 0.5) * 1.2
		var fade_b := 1.0 - absf(float(i + 1) / (points.size() - 1) - 0.5) * 1.2
		for axis: Vector3 in [side, up]:
			var w: Vector3 = axis * thickness * 0.5
			var quad: Array[Vector3] = [a - w, a + w, b + w, b - w]
			var cols: Array[float] = [fade_a, fade_a, fade_b, fade_b]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(1, 1, 1, clampf(cols[k], 0.05, 1.0)))
				st.add_vertex(quad[k])


func clear() -> void:
	_mesh.clear_surfaces()
	mesh = _mesh
	visible = false
