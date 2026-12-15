## Electrical VFX for the hacking layer: arc bursts, node pulses and jam rings, in the style guide's
## geometric, additive, short-lived idiom (docs/style-guide.md §7). The VFX library on main has no
## electrical effect yet, so these live here until it grows one; every call is still cheap and
## pooled by the caller's lifetime (each burst frees itself).
class_name HackVFX
extends RefCounted


## A short circuit: jagged arcs, square sparks and one hard flash. Heavy enough to read as an
## overload from 20 m, short enough not to hide the stagger.
static func arc_burst(parent: Node, at: Vector3, colour := Color("#FF1E9E"), power := 1.0) -> Node3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var host := Node3D.new()
	host.name = "ArcBurst"
	parent.add_child(host)
	host.global_position = at

	var material := HackKit.glow(colour, 7.0)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for i in 9:
		var from := HackKit.jitter(0.5 * power)
		var to := HackKit.jitter(0.9 * power)
		var steps := 5
		var previous := from
		for s in range(1, steps + 1):
			var point := from.lerp(to, float(s) / steps) + HackKit.jitter(0.12 * power)
			lines.surface_add_vertex(previous)
			lines.surface_add_vertex(point)
			previous = point
	lines.surface_end()
	var arcs := MeshInstance3D.new()
	arcs.name = "Arcs"
	arcs.mesh = lines
	arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(arcs)

	var sparks := GPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.amount = int(30 * power)
	sparks.lifetime = 0.45
	sparks.one_shot = true
	sparks.explosiveness = 0.92
	sparks.emitting = true
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0, 1, 0)
	process.spread = 110.0
	process.initial_velocity_min = 1.4
	process.initial_velocity_max = 5.0 * power
	process.gravity = Vector3(0, -9.8, 0)
	process.scale_min = 0.025
	process.scale_max = 0.07
	process.color = colour
	sparks.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	var spark_mat := HackKit.glow(colour.lerp(Color.WHITE, 0.6), 8.0)
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = spark_mat
	sparks.draw_pass_1 = quad
	host.add_child(sparks)

	var flash := HackKit.flash(host, Vector3.ZERO, colour, 6.0 * power, 7.0 * power)
	var tween := host.create_tween().set_parallel(true)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.22)
	tween.tween_property(flash, "light_energy", 0.0, 0.24)
	tween.chain().tween_callback(host.queue_free)
	return host


## The ring a node throws when it falls to the deck: one flat expanding square outline.
static func node_pulse(parent: Node, at: Vector3, colour := Color("#C8FF1E"), radius := 1.2) -> Node3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var host := Node3D.new()
	host.name = "HackPulse"
	parent.add_child(host)
	host.global_position = at
	var material := HackKit.glow(colour, 4.0)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh := ImmediateMesh.new()
	var half := 0.2
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	var corners: Array[Vector3] = [Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(half, 0, half),
			Vector3(-half, 0, half)]
	for corner in corners:
		var next: Vector3 = corner + Vector3(0.4, 0, 0) if corner.x < 0.0 else corner + Vector3(0, 0, -0.4)
		mesh.surface_add_vertex(corner)
		mesh.surface_add_vertex(next)
	mesh.surface_end()
	var square := MeshInstance3D.new()
	square.mesh = mesh
	host.add_child(square)
	var tween := host.create_tween().set_parallel(true)
	tween.tween_property(host, "scale", Vector3.ONE * radius * 5.0, 0.5).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.5)
	tween.chain().tween_callback(host.queue_free)
	return host


## A violet ring for the satellite jam window opening: the one effect the player must notice.
static func jam_ring(parent: Node, at: Vector3, colour := Color("#7A2CFF")) -> Node3D:
	return node_pulse(parent, at, colour, 3.0)
