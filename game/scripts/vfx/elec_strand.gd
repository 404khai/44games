## Electricity along an arbitrary path: the strand effect the tendril bundle draws on every wire.
##
## `SparkArc` draws one straight jittered bolt between two points, which is what a discharge across a
## gap needs. A cable is the other case: the current has to crawl *along a curve that is already
## there*, so this class takes a polyline, fattens it with kinks, adds short forks that leave the
## wire and die, and can re-roll the whole thing on a timer to read as a live arc rather than a
## painted line.
##
##	var strand := ElecStrand.new()
##	add_child(strand)
##	strand.configure(VFX.ACID, 0.012, 5.0)
##	strand.set_path(points)          # local space; the node is expected to sit at the path's root
##
## Geometry is swept exactly like `SparkArc` (two crossed quads, unshaded, additive, vertex-colour
## fades), so the visual language matches the rest of the library and glow does the softening.
class_name ElecStrand
extends MeshInstance3D

## Tint of the outer glow; the core is always near-white.
var tint := Color("#C8FF1E")
## Half-width of the glow ribbon, metres.
var width := 0.012
## HDR multiplier on the tint; the core is drawn at 1.8x this.
var intensity := 5.0
## Lateral wobble of the kinks, metres.
var jitter := 0.035
## Kinks per path segment.
var kinks := 4
## Short arcs that leave the wire and fade out.
var forks := 1
## Re-roll the kinks this many times a second (0 = rebuild the moment the path changes).
var crackle_hz := 18.0
## How often the ribbon is reswept at most, whatever the path is doing. The slower of this and
## `crackle_hz` wins, so a lazy arc stays lazy.
var mesh_hz := 30.0
## Fade of the whole strand (alpha on both materials), for retracts and afterimages.
var fade := 1.0

var _glow := StandardMaterial3D.new()
var _core := StandardMaterial3D.new()
var _mesh := ArrayMesh.new()
var _points := PackedVector3Array()
var _rng := RandomNumberGenerator.new()
var _mesh_wait := 0.0
var _dirty := false


func _ready() -> void:
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rng.randomize()
	_rebuild_materials()


func configure(colour: Color, strand_width: float, energy: float, fork_count := 1) -> void:
	tint = colour
	width = strand_width
	intensity = energy
	forks = fork_count
	_rebuild_materials()
	if not _points.is_empty():
		rebuild()


func _rebuild_materials() -> void:
	_glow = _material(tint, intensity, 1.0)
	_core = _material(Color(1.0, 0.98, 0.94, 1.0), intensity * 1.8, 1.0)


func _material(colour: Color, energy: float, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(colour.r * energy, colour.g * energy, colour.b * energy, alpha)
	m.disable_receive_shadows = true
	return m


## The wire the current runs along, in this node's local space. The path is stored every call but
## only rebuilt when the clock allows it, so a wire that is held on a body costs `mesh_hz` meshes a
## second rather than one a frame: the kinks need re-rolling, not sixty ribbon sweeps.
func set_path(points: PackedVector3Array) -> void:
	_points = points
	_dirty = true
	if crackle_hz <= 0.0 or _mesh_wait <= 0.0:
		_mesh_wait = _interval()
		rebuild()


func set_fade(value: float) -> void:
	fade = clampf(value, 0.0, 1.0)
	_glow.albedo_color.a = fade
	_core.albedo_color.a = fade * 0.85
	visible = fade > 0.01


func _process(delta: float) -> void:
	if _points.size() < 2:
		return
	_mesh_wait = maxf(_mesh_wait - delta, 0.0)
	if not _dirty or _mesh_wait > 0.0:
		return
	_mesh_wait = _interval()
	_dirty = false
	rebuild()


## Seconds between resweeps: the slower of the two clocks.
func _interval() -> float:
	var rate := mesh_hz if crackle_hz <= 0.0 else minf(crackle_hz, mesh_hz)
	return 1.0 / maxf(rate, 1.0)


## Re-rolls the kinks along the current path. Cheap enough to run a few times a frame's worth of
## wires at `mesh_hz`, which is what `set_path` throttles it to.
func rebuild() -> void:
	_dirty = false
	if _points.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var core := SurfaceTool.new()
	core.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _points.size() - 1:
		var a := _points[i]
		var b := _points[i + 1]
		var line := _kinked(a, b, i)
		_sweep(st, line, width, 0.35)
		_sweep(core, line, width * 0.42, 0.30)
		for f in forks:
			_fork(st, core, a.lerp(b, _rng.randf_range(0.15, 0.85)), (b - a).normalized())
	_mesh.clear_surfaces()
	st.set_material(_glow)
	st.commit(_mesh)
	core.set_material(_core)
	core.commit(_mesh)
	mesh = _mesh
	visible = fade > 0.01


## One segment of wire, fattened into a jagged line with a tapered envelope at its ends.
func _kinked(a: Vector3, b: Vector3, index: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := dir.cross(side).normalized()
	var steps := maxi(kinks, 1)
	for k in steps + 1:
		var t := float(k) / steps
		var env := sin(PI * t) if steps > 1 else 0.0
		var wobble := _rng.randf_range(-1.0, 1.0) * jitter * env
		var wobble2 := _rng.randf_range(-1.0, 1.0) * jitter * env
		out.append(a.lerp(b, t) + side * wobble + up * wobble2)
	return out


## A short arc that leaves the wire and dies in the air, so the strand reads as electric, not drawn.
func _fork(glow: SurfaceTool, core: SurfaceTool, from: Vector3, dir: Vector3) -> void:
	var to := from + dir * _rng.randf_range(0.02, 0.06) \
			+ Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) \
			* _rng.randf_range(0.04, 0.16)
	_sweep(glow, _kinked(from, to, 0), width * 0.55, 0.2)
	_sweep(core, _kinked(from, to, 1), width * 0.22, 0.2)


## Sweeps two crossed quads along a polyline; `fade_edge` is how fast the ends dim.
func _sweep(st: SurfaceTool, points: PackedVector3Array, thickness: float, fade_edge: float) -> void:
	if points.size() < 2:
		return
	var count := points.size()
	for i in count - 1:
		var a := points[i]
		var b := points[i + 1]
		var dir := (b - a).normalized()
		var side := dir.cross(Vector3.UP)
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		side = side.normalized()
		var up := dir.cross(side).normalized()
		var f0 := clampf(1.0 - absf(float(i) / maxf(count - 1, 1) - 0.5) * (2.0 - fade_edge), 0.08, 1.0)
		var f1 := clampf(1.0 - absf(float(i + 1) / maxf(count - 1, 1) - 0.5) * (2.0 - fade_edge),
				0.08, 1.0)
		for axis: Vector3 in [side, up]:
			var w: Vector3 = axis * thickness * 0.5
			var quad: Array[Vector3] = [a - w, a + w, b + w, b - w]
			var cols: Array[float] = [f0, f0, f1, f1]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(1, 1, 1, clampf(cols[k], 0.05, 1.0)))
				st.add_vertex(quad[k])


## Points along a sagging line from `from` to `to`, which is what a hanging wire looks like.
static func sag_path(from: Vector3, to: Vector3, steps := 8, sag := 0.12,
		side_swing := Vector3.ZERO) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in steps + 1:
		var t := float(i) / steps
		var p := from.lerp(to, t)
		p.y -= sag * sin(PI * t) * 0.5 + sag * t * t
		p += side_swing * sin(PI * t)
		out.append(p)
	return out
