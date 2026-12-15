## The one seam between combat code and the VFX thread.
## Weapons, impacts and deaths call this; if a node in group "vfx_spawner" is present its
## spawn_effect(kind, transform, colour) takes over. Until that lands, a deliberately tiny
## graphic fallback (square sparks, one-frame flash, straight tracer) keeps the game readable.
## Palette and recipes: docs/style-guide.md §7.
class_name VfxBridge
extends RefCounted

const MUZZLE_COLOR := Color("#ff6a1a")
const TRACER_COLOR := Color("#ffd21f")
const BLADE_COLOR := Color("#e6e8e3")

static var _spawner: Node
static var _fallback_enabled := true


static func set_spawner(node: Node) -> void:
	_spawner = node


static func set_fallback_enabled(enabled: bool) -> void:
	_fallback_enabled = enabled


static func _resolve() -> Node:
	if _spawner != null and is_instance_valid(_spawner):
		return _spawner
	if Engine.get_main_loop() == null:
		return null
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var found := tree.get_first_node_in_group("vfx_spawner")
	_spawner = found
	return found


static func muzzle_flash(at: Transform3D, color := MUZZLE_COLOR) -> void:
	var spawner := _resolve()
	if spawner and spawner.has_method(&"spawn_effect"):
		spawner.call(&"spawn_effect", &"muzzle", at, color)
		return
	if not _fallback_enabled:
		return
	_flash(at.origin, at.basis.z * -1.0, color)


static func tracer(from: Vector3, to: Vector3, color := TRACER_COLOR) -> void:
	var spawner := _resolve()
	if spawner and spawner.has_method(&"spawn_tracer"):
		spawner.call(&"spawn_tracer", from, to, color)
		return
	if not _fallback_enabled:
		return
	_tracer(from, to, color)


static func impact(at: Vector3, normal: Vector3, color := TRACER_COLOR) -> void:
	var spawner := _resolve()
	if spawner and spawner.has_method(&"spawn_impact"):
		spawner.call(&"spawn_impact", at, normal, color)
		return
	if not _fallback_enabled:
		return
	_sparks(at, normal, color, 5)


static func blade_arc(at: Transform3D, color := BLADE_COLOR) -> void:
	var spawner := _resolve()
	if spawner and spawner.has_method(&"spawn_effect"):
		spawner.call(&"spawn_effect", &"sword_arc", at, color)
		return
	if not _fallback_enabled:
		return
	_flash(at.origin, at.basis.z * -1.0, color)


static func death_burst(at: Vector3, color: Color) -> void:
	var spawner := _resolve()
	if spawner and spawner.has_method(&"spawn_effect"):
		spawner.call(&"spawn_effect", &"death", Transform3D(Basis.IDENTITY, at), color)
		return
	if not _fallback_enabled:
		return
	_sparks(at + Vector3.UP * 1.0, Vector3.UP, color, 14)


# --- Minimal graphic fallback until the VFX thread's spawner is present -----------------------

static func _host() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var root := tree.current_scene
	if root == null:
		return tree.root
	return root


static func _flash(at: Vector3, forward: Vector3, color: Color) -> void:
	var host := _host()
	if host == null:
		return
	var holder := Node3D.new()
	holder.name = "FxMuzzle"
	host.add_child(holder)
	holder.global_position = at
	if forward.length() > 0.01:
		var direction := forward.normalized()
		var up := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		holder.look_at(at + direction, up)
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.22, 0.22)
	quad.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 4.0
	quad.material_override = material
	holder.add_child(quad)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 4.0
	light.omni_range = 4.0
	holder.add_child(light)
	var tween := holder.create_tween()
	tween.tween_property(material, "emission_energy_multiplier", 0.0, 0.06)
	tween.parallel().tween_property(light, "light_energy", 0.0, 0.06)
	tween.tween_callback(holder.queue_free)


static func _tracer(from: Vector3, to: Vector3, color: Color) -> void:
	var host := _host()
	if host == null:
		return
	var length := from.distance_to(to)
	if length < 0.05:
		return
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.012, length)
	quad.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 3.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material_override = material
	host.add_child(quad)
	quad.global_position = (from + to) * 0.5
	quad.look_at(to, Vector3.UP)
	quad.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tween := quad.create_tween()
	tween.tween_property(material, "albedo_color:a", 0.0, 0.06)
	tween.tween_callback(quad.queue_free)


static func _sparks(at: Vector3, normal: Vector3, color: Color, count: int) -> void:
	var host := _host()
	if host == null:
		return
	for i in count:
		var quad := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		var size := randf_range(0.02, 0.045)
		mesh.size = Vector2(size, size)
		quad.mesh = mesh
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.albedo_color = color if i % 3 != 0 else Color("#e6e8e3")
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = 3.0
		quad.material_override = material
		host.add_child(quad)
		var sideways := normal.cross(Vector3.UP)
		if sideways.length() < 0.05:
			sideways = Vector3.RIGHT
		sideways = sideways.normalized()
		var up := sideways.cross(normal).normalized()
		var spread := sideways * randf_range(-1.2, 1.2) + up * randf_range(-0.2, 1.4) + normal * randf_range(0.4, 1.6)
		quad.global_position = at + normal * 0.02
		var tween := quad.create_tween()
		tween.tween_property(quad, "global_position", quad.global_position + spread * 0.25, 0.3)
		tween.parallel().tween_property(material, "albedo_color:a", 0.0, 0.3)
		tween.tween_callback(quad.queue_free)
