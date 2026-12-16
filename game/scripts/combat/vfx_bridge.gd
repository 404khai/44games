## The one seam between combat code and the VFX library.
##
## Weapons, impacts and deaths call this. When a VFXSpawner is in the tree (or can be built), the
## calls go to the real library — pooled GPU particles, frame-counted flashes, real light pulses —
## and the level gets the effects described in docs/style-guide.md §7. The spawner is created on
## first use if the level has none, so every mission gets the library whether or not the level
## author remembered to add it.
##
## Surfaces: a hit asks the collider what it is (`surface_for`), reading a `vfx_surface` meta or a
## metal/glass/concrete/foliage/dirt/water name or group, and falls back to concrete. Level builders
## that want a specific material set `node.set_meta(&"vfx_surface", VFX.Surface.GLASS)`.
##
## The tiny graphic fallback below only runs when there is no scene tree at all (tools, unit tests).
class_name VfxBridge
extends RefCounted

const MUZZLE_COLOR := Color("#ff6a1a")
const TRACER_COLOR := Color("#ffd21f")
const BLADE_COLOR := Color("#e6e8e3")
## How long a fallback flash takes to fade out. It is a transient, and naming the time lets
## `tools/audit_lighting.gd` class its emission as one instead of as a glowing surface.
const GLOW_DURATION := 0.06

static var _spawner: Node
static var _fallback_enabled := true
## Set by a level that wants a specific weapon identity for the flash (defaults to the rifle).
static var weapon_kind: VFX.Weapon = VFX.Weapon.RIFLE

const SURFACE_NAMES := {
	&"metal": VFX.Surface.METAL,
	&"steel": VFX.Surface.METAL,
	&"concrete": VFX.Surface.CONCRETE,
	&"wall": VFX.Surface.CONCRETE,
	&"glass": VFX.Surface.GLASS,
	&"window": VFX.Surface.GLASS,
	&"flesh": VFX.Surface.FLESH,
	&"body": VFX.Surface.FLESH,
	&"foliage": VFX.Surface.FOLIAGE,
	&"plant": VFX.Surface.FOLIAGE,
	&"dirt": VFX.Surface.DIRT,
	&"ground": VFX.Surface.DIRT,
	&"water": VFX.Surface.PUDDLE,
	&"puddle": VFX.Surface.PUDDLE,
	&"armor": VFX.Surface.ARMOR,
	&"armour": VFX.Surface.ARMOR,
}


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
	var found := tree.get_first_node_in_group(&"vfx_spawner")
	if found == null:
		found = _create_spawner(tree)
	_spawner = found
	return found


## Builds the library's spawner into the running level the first time an effect is asked for.
static func _create_spawner(tree: SceneTree) -> VFXSpawner:
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	if host == null:
		return null
	var spawner := VFXSpawner.new()
	spawner.name = "VFXSpawner"
	spawner.prewarm = true
	host.add_child(spawner)
	spawner.add_to_group(&"vfx_spawner")
	return spawner


## What the surface a round or blade struck is made of. Colliders can carry
## `vfx_surface` meta; otherwise the name and groups are read, then concrete is assumed.
static func surface_for(collider: Object) -> VFX.Surface:
	if collider == null:
		return VFX.Surface.CONCRETE
	var node := collider as Node
	if node != null:
		if node.has_meta(&"vfx_surface"):
			return int(node.get_meta(&"vfx_surface")) as VFX.Surface
		var owner_node := node.owner if node.owner else node
		if owner_node.has_meta(&"vfx_surface"):
			return int(owner_node.get_meta(&"vfx_surface")) as VFX.Surface
		for probe: Node in [node, owner_node]:
			for group in probe.get_groups():
				var key := StringName(String(group).to_lower())
				if SURFACE_NAMES.has(key):
					return SURFACE_NAMES[key]
			var lowered := probe.name.to_lower()
			for key in SURFACE_NAMES:
				if lowered.contains(String(key)):
					return SURFACE_NAMES[key]
	return VFX.Surface.CONCRETE


static func muzzle_flash(at: Transform3D, color := MUZZLE_COLOR,
		kind := VFX.Weapon.RIFLE) -> void:
	var spawner := _resolve()
	if spawner is VFXSpawner:
		# The barrel points along the muzzle's -Z in this project's weapon rigs.
		(spawner as VFXSpawner).spawn_muzzle_flash(kind, at.origin, -at.basis.z)
		return
	if not _fallback_enabled:
		return
	_flash(at.origin, at.basis.z * -1.0, color)


static func tracer(from: Vector3, to: Vector3, color := TRACER_COLOR,
		kind := VFX.Weapon.RIFLE) -> void:
	var spawner := _resolve()
	if spawner is VFXSpawner:
		(spawner as VFXSpawner).spawn_tracer(from, to, kind)
		return
	if not _fallback_enabled:
		return
	_tracer(from, to, color)


static func impact(at: Vector3, normal: Vector3, color := TRACER_COLOR,
		collider: Object = null, incoming := Vector3.DOWN) -> void:
	var spawner := _resolve()
	if spawner is VFXSpawner:
		(spawner as VFXSpawner).spawn_impact(surface_for(collider), at, normal, incoming)
		return
	if not _fallback_enabled:
		return
	_sparks(at, normal, color, 5)


static func blade_arc(at: Transform3D, color := BLADE_COLOR) -> void:
	var spawner := _resolve()
	if spawner is VFXSpawner:
		# A swing that hit nothing still moves air; the arc itself is the blade trail.
		(spawner as VFXSpawner).spawn_swing_whiff(at.origin, -at.basis.z)
		return
	if not _fallback_enabled:
		return
	_flash(at.origin, at.basis.z * -1.0, color)


static func death_burst(at: Vector3, color: Color) -> void:
	var spawner := _resolve()
	if spawner is VFXSpawner:
		(spawner as VFXSpawner).spawn_heavy_hit(at, Vector3.UP)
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
	tween.tween_property(material, "emission_energy_multiplier", 0.0, GLOW_DURATION)
	tween.parallel().tween_property(light, "light_energy", 0.0, GLOW_DURATION)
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
