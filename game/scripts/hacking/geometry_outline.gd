## A wireframe cage built from an object's real geometry: every mesh instance under a target
## contributes its bounds, plus braces, into one additive ImmediateMesh in the target's local
## space. The cyber sight hangs these on enemies and hackables, and the lock-on puts a denser,
## scanning version on the target it has resolved.
class_name GeometryOutline
extends MeshInstance3D

const SHADER := "res://resources/hacking/hack_wireframe.gdshader"

var material: ShaderMaterial


## Build a cage for `root` and attach it as a child. `dense` adds braces and mid edges for the
## lock-on; the loose version is a plain cage for peripheral targets.
static func build(root: Node3D, colour: Color, dense := false, energy := 2.6) -> GeometryOutline:
	var outline := GeometryOutline.new()
	outline.name = "HackOutline"
	outline.mesh = build_mesh(root, dense)
	outline.material = ShaderMaterial.new()
	outline.material.shader = load(SHADER)
	outline.material.set_shader_parameter("colour", colour)
	outline.material.set_shader_parameter("energy", energy)
	outline.material_override = outline.material
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	outline.extra_cull_margin = 2.0
	root.add_child(outline)
	return outline


## The cage geometry alone, in `root`'s local space. Points come from the real mesh bounds, so a
## tall WARDEN and a flat wall panel get different cages.
static func build_mesh(root: Node3D, dense := false) -> ImmediateMesh:
	var boxes: Array[AABB] = []
	_collect(root, root, boxes)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var total := AABB()
	var first := true
	for box in boxes:
		if box.size.x + box.size.y + box.size.z < 0.02:
			continue
		_corners(box, mesh)
		if dense:
			_diagonals(box, mesh)
		total = box if first else total.merge(box)
		first = false
	if dense and not first:
		# Outer frame of the whole target, in its own colour: the silhouette the player reads.
		_corners(total.grow(0.05), mesh)
	mesh.surface_end()
	return mesh


static func _collect(node: Node3D, root: Node3D, out: Array[AABB]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var instance := child as MeshInstance3D
			if instance.mesh == null or instance.name == "HackOutline":
				continue
			var local: AABB = instance.mesh.get_aabb()
			var relative := Transform3D.IDENTITY
			var walk: Node = instance
			while walk != null and walk != root:
				if walk is Node3D:
					relative = (walk as Node3D).transform * relative
				walk = walk.get_parent()
			out.append(relative * local)
		if child is Node3D:
			_collect(child as Node3D, root, out)


static func _corners(box: AABB, mesh: ImmediateMesh) -> void:
	var p := [
		box.position,
		box.position + Vector3(box.size.x, 0, 0),
		box.position + Vector3(box.size.x, 0, box.size.z),
		box.position + Vector3(0, 0, box.size.z),
		box.position + Vector3(0, box.size.y, 0),
		box.position + Vector3(box.size.x, box.size.y, 0),
		box.end,
		box.position + Vector3(0, box.size.y, box.size.z),
	]
	for edge in [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]]:
		mesh.surface_add_vertex(p[edge[0]])
		mesh.surface_add_vertex(p[edge[1]])


static func _diagonals(box: AABB, mesh: ImmediateMesh) -> void:
	var centre := box.get_center()
	mesh.surface_add_vertex(box.position)
	mesh.surface_add_vertex(box.end)
	mesh.surface_add_vertex(Vector3(box.end.x, box.position.y, box.position.z))
	mesh.surface_add_vertex(Vector3(box.position.x, box.end.y, box.end.z))
	# A cross through the body of the cage.
	var half := box.size * 0.5
	for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		mesh.surface_add_vertex(centre - axis * half)
		mesh.surface_add_vertex(centre + axis * half)


## Scan band position, in the outline's local space. The sight sweeps it while resolving.
func set_scan(height: float) -> void:
	if material:
		material.set_shader_parameter("scan_y", height)


func set_alpha(value: float) -> void:
	if material:
		material.set_shader_parameter("alpha", value)


func set_colour(colour: Color) -> void:
	if material:
		material.set_shader_parameter("colour", colour)


## Local height of the cage, for sweeping the scan band from bottom to top.
func height() -> float:
	var box := mesh.get_aabb() if mesh else AABB()
	return maxf(box.size.y, 0.2)
