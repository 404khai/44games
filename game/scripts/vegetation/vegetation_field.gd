## Autoload "Vegetation": the one place that knows where the plants are and who is walking through
## them.
##
## Two jobs, both shared by every stand in a level rather than owned by any of them:
##
##   1. A displacement buffer. Up to MAX_MOVERS movers in range of the player push a small array of
##      samples (world position, radius, strength) plus a wake sample (direction, age) into every
##      foliage `ShaderMaterial` registered by `VegetationScatter`. The shader bends blades from that
##      buffer, so cost is one uniform upload per frame and one loop of MAX_SAMPLES per vertex, not a
##      per-blade collision script.
##   2. A coverage map. Each scattered plant writes a coarse cell mask (grass, reeds, shrub, leaf
##      litter, thin grass) while the stand is built. Gameplay asks `surface_hint()` what it is
##      standing in (footsteps), `concealment_at()` how hidden a body is (stealth), and `noise_at()`
##      how loud it is being (AI hearing).
##
## Nothing here is a physics body: a mover is any node in the `player`, `enemies` or
## `vegetation_wash` group, so a runner, a WARDEN and the dropship's wash all work without touching
## their scenes.
extends Node

enum Cover { GRASS = 1, REED = 2, SHRUB = 4, LEAF = 8, THIN = 16 }

## Budget: 6 movers (head sample each) + 6 wake samples = 12 shader samples, uploaded once per frame.
const MAX_MOVERS := 6
const MAX_SAMPLES := 12
const CELL := 2.0
const MOVER_RANGE := 48.0
const SCAN_INTERVAL := 0.25
const WAKE_STRENGTH := 0.55
const WAKE_LIFETIME := 0.9
const WAKE_SPACING := 0.1
const ENEMY_STRIDE := 1.1
const ENEMY_SURFACES: Array[StringName] = [&"grass", &"leaf", &"mud"]

## World-space samples handed to the shaders. `positions` is (x, z, radius_m, strength_m), `wakes` is
## (dir_x, dir_z, age_s, reach) — reach falls off for a wash that is high above the canopy.
var mover_positions := PackedVector4Array()
var mover_wakes := PackedVector4Array()
var mover_count := 0
var focus_position := Vector3.ZERO
## Diagnostics for the test suite and the frame budget report.
var last_upload_msec := 0
var registered_materials := 0
var covered_cells := 0

var _cover: Dictionary = {}
## Height the stand stands on, per cell: a patch of grass hides a body beside it, not a body on the
## roof above it. Without this, a graybox arena built at the origin in the same process as the island
## would inherit the island's cover (they share world coordinates).
var _cover_base: Dictionary = {}
var _terrain: IslandTerrain
var _materials: Array[ShaderMaterial] = []
var _movers: Array[Node3D] = []
var _states: Dictionary = {}
var _next_scan := 0.0
var _wash_ground: Dictionary = {}
var _world_owner: WeakRef = null


func _ready() -> void:
	process_priority = 40          # after the player has moved, before audio reads the surfaces


## Called by a level builder before it plants a new world: forgets the previous one's plants,
## materials and mover state so a test that builds three levels in a row cannot accumulate them.
##
## `anchor` is the node the world belongs to. Queries stop answering the moment it leaves the tree,
## which is what keeps a graybox arena at the origin from inheriting the island's grass two scenes
## later in the same process.
func begin_world(terrain: IslandTerrain = null, anchor: Node = null) -> void:
	_cover.clear()
	_cover_base.clear()
	_materials.clear()
	_states.clear()
	_movers.clear()
	_terrain = terrain
	_world_owner = weakref(anchor) if anchor != null else null
	mover_count = 0
	mover_positions = PackedVector4Array()
	mover_wakes = PackedVector4Array()
	_push_buffers()


func register_material(material: ShaderMaterial) -> void:
	if material == null or _materials.has(material):
		return
	_materials.append(material)
	registered_materials = _materials.size()
	_push_buffers()


## Mark a disc of ground cover. `radius` is the half-width of the patch the plant itself reads as,
## so a player standing beside a clump still counts as being in grass.
func register_cover(position: Vector3, mask: int, radius := 0.0) -> void:
	var min_cell := _cell(Vector2(position.x - radius, position.z - radius))
	var max_cell := _cell(Vector2(position.x + radius, position.z + radius))
	for cx in range(min_cell.x, max_cell.x + 1):
		for cz in range(min_cell.y, max_cell.y + 1):
			if radius > 0.0:
				var centre := Vector2((cx + 0.5) * CELL, (cz + 0.5) * CELL)
				if centre.distance_to(Vector2(position.x, position.z)) > radius + CELL * 0.5:
					continue
			var key := Vector2i(cx, cz)
			_cover[key] = int(_cover.get(key, 0)) | mask
			if not _cover_base.has(key):
				_cover_base[key] = position.y
	covered_cells = _cover.size()


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


## Vertical reach of a stand: a body is in it when its feet are within this of the ground the stand
## grows from.
const COVER_REACH := 1.6


func cover_mask(position: Vector3) -> int:
	if not world_alive():
		return 0
	var key := _cell(Vector2(position.x, position.z))
	if not _cover.has(key):
		return 0
	if absf(position.y - float(_cover_base.get(key, position.y))) > COVER_REACH:
		return 0
	return int(_cover[key])


## False once the level that planted this world has left the tree: every query then answers "nothing
## here", so a scene that never planted anything cannot inherit the last one's stand.
func world_alive() -> bool:
	if _world_owner == null:
		return true
	var owner: Variant = _world_owner.get_ref()
	return owner != null and is_instance_valid(owner) and (owner as Node).is_inside_tree()


# --- what the player is standing in ------------------------------------------------------------

## Tall cover the body walks *through*: grass (swish), leaf litter (crunch), shrubs. Empty means
## "nothing here", which lets the caller fall back to its own ground resolver.
func surface_at(position: Vector3) -> StringName:
	var mask := cover_mask(position)
	if mask & (Cover.GRASS | Cover.REED | Cover.THIN):
		return &"grass"
	if mask & (Cover.LEAF | Cover.SHRUB):
		return &"leaf"
	return &""


## Wet and loose ground the island paints but the old resolver called "soil".
func ground_at(position: Vector3) -> StringName:
	if _terrain == null or not world_alive() or not _terrain.is_inside(position.x, position.z):
		return &""
	var height := _terrain.height_at(position.x, position.z)
	# Only a body standing on the terrain is in the terrain's surface: a facility floor three metres
	# above the pad is the facility's business, and the raycast that found it keeps it.
	if absf(position.y - height) > COVER_REACH:
		return &""
	var pad: Dictionary = _terrain.layout.get("facility_pad", {})
	if not pad.is_empty():
		var centre: Array = pad["center"]
		var half: Array = pad["half"]
		if absf(position.x - float(centre[0])) < float(half[0]) + 3.0 \
				and absf(position.z - float(centre[1])) < float(half[1]) + 3.0:
			return &"gravel" if height > IslandTerrain.SEA_LEVEL + 0.4 else &"mud"
	if height < IslandTerrain.SEA_LEVEL - 0.02:
		return &"water"
	if height < IslandTerrain.SEA_LEVEL + 0.6:
		return &"mud"
	return &""


## The combined answer for footsteps: vegetation first (it is what the sole actually lands on),
## ground second, empty when the caller should keep its own raycast result.
func surface_hint(position: Vector3) -> StringName:
	var veg := surface_at(position)
	return veg if veg != &"" else ground_at(position)


# --- stealth -----------------------------------------------------------------------------------

## 0..1 how hidden a body is by the plants at `position`. Tall grass is real cover when crouched and
## only partial when upright; moving fast spends it.
func concealment_at(position: Vector3, crouched := false, speed := 0.0) -> float:
	var mask := cover_mask(position)
	var cover := 0.0
	if mask & (Cover.GRASS | Cover.REED):
		cover = 0.6
	elif mask & Cover.SHRUB:
		cover = 0.42
	elif mask & Cover.LEAF:
		cover = 0.3
	elif mask & Cover.THIN:
		cover = 0.32
	if cover <= 0.0:
		return 0.0
	if not crouched:
		cover *= 0.62
	cover *= clampf(1.0 - speed / 7.5, 0.3, 1.0)
	return clampf(cover, 0.0, 1.0)


## 0..1 how loud a body at `position` is right now. Foliage both muffles and masks: the same sprint
## through grass is quieter than the same sprint across concrete.
func noise_at(position: Vector3, crouched := false, speed := 0.0) -> float:
	var base := clampf(speed / 6.5, 0.0, 1.0)
	if crouched:
		base *= 0.45
	var mask := cover_mask(position)
	if mask & (Cover.GRASS | Cover.REED | Cover.THIN | Cover.SHRUB | Cover.LEAF):
		base *= 1.0 - 0.45 * concealment_at(position, crouched, speed)
	return clampf(base, 0.0, 1.0)


# --- the displacement buffer -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not world_alive():
		if mover_count > 0:
			_clear_samples()
		return
	_next_scan -= delta
	if _next_scan <= 0.0:
		_next_scan = SCAN_INTERVAL
		_refresh_sources()
	var started := Time.get_ticks_usec()
	_sample_movers(delta)
	_push_buffers()
	last_upload_msec = (Time.get_ticks_usec() - started) / 1000.0


func _refresh_sources() -> void:
	var found: Array[Node3D] = []
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"player"):
		found.append(node as Node3D)
		if focus_position == Vector3.ZERO:
			focus_position = (node as Node3D).global_position
	for node in tree.get_nodes_in_group(&"enemies"):
		found.append(node as Node3D)
	for node in tree.get_nodes_in_group(&"vegetation_wash"):
		found.append(node as Node3D)
	_movers = found
	var player := _first_player()
	if player != null:
		focus_position = player.global_position
	else:
		var camera := tree.root.get_viewport().get_camera_3d()
		if camera != null:
			focus_position = camera.global_position


func _first_player() -> Node3D:
	var tree := get_tree()
	if tree == null:
		return null
	var nodes := tree.get_nodes_in_group(&"player")
	for node in nodes:
		if node is Node3D and is_instance_valid(node):
			return node as Node3D
	return null


func _sample_movers(delta: float) -> void:
	var positions := PackedVector4Array()
	var wakes := PackedVector4Array()
	var candidates: Array[Dictionary] = []
	for mover in _movers:
		if mover == null or not is_instance_valid(mover) or not mover.is_inside_tree():
			continue
		var sample := _mover_sample(mover, delta)
		if sample.is_empty():
			continue
		if sample["position"].distance_to(focus_position) > MOVER_RANGE:
			continue
		candidates.append(sample)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["priority"]) > float(b["priority"]))
	for sample in candidates:
		if positions.size() >= MAX_SAMPLES:
			break
		positions.append(sample["head"])
		wakes.append(sample["head_wake"])
		if not bool(sample["awake"]) or positions.size() >= MAX_SAMPLES:
			continue
		positions.append(sample["wake"])
		wakes.append(sample["wake_wake"])
	mover_count = positions.size()
	while positions.size() < MAX_SAMPLES:
		positions.append(Vector4.ZERO)
		wakes.append(Vector4.ZERO)
	mover_positions = positions
	mover_wakes = wakes


## One mover's contribution: radius/strength from what it is, direction and age of its wake from
## where it has been. Empty when the mover is not moving and not touching anything.
func _mover_sample(mover: Node3D, delta: float) -> Dictionary:
	var id := mover.get_instance_id()
	var state: Dictionary = _states.get(id, {})
	var position := mover.global_position
	var previous: Vector3 = state.get("pos", position)
	var velocity := (position - previous) / maxf(delta, 0.0001)
	velocity.y = 0.0
	var speed := velocity.length()
	var profile := _profile(mover, speed)
	# Travel is a unit vector, not a velocity: the shader weights it against the outward direction, so
	# packing metres per second here would let a sprint drag the blades along with it instead of parting
	# them.
	var travel := Vector2(velocity.x, velocity.z)
	travel = travel.normalized() if travel.length() > 0.05 else Vector2.ZERO
	var radius: float = profile["radius"]
	var speed_scale := 1.0 if bool(profile.get("static", false)) else clampf(speed / 3.2, 0.0, 1.0)
	var strength: float = float(profile["strength"]) * speed_scale
	strength = maxf(strength, float(profile["resting"]))
	var reach: float = profile["reach"]
	var wake_at: float = state.get("wake_at", -99.0)
	var wake_pos: Vector3 = state.get("wake_pos", position)
	var wake_dir: Vector2 = state.get("wake_dir", Vector2.ZERO)
	var now := float(Time.get_ticks_msec()) / 1000.0
	if speed > 1.2 and now - wake_at >= WAKE_SPACING:
		wake_at = now
		wake_pos = position
		wake_dir = Vector2(velocity.x, velocity.z).normalized()
	state["pos"] = position
	state["wake_at"] = wake_at
	state["wake_pos"] = wake_pos
	state["wake_dir"] = wake_dir
	_states[id] = state
	if strength <= 0.001 or reach <= 0.001:
		return {}
	var age := now - wake_at
	var awake := age < WAKE_LIFETIME
	_enemy_footsteps(mover, position, speed, float(profile.get("stride_gain", 0.0)), delta)
	return {
		"position": position,
		"priority": strength * radius,
		"head": Vector4(position.x, position.z, radius, strength),
		"head_wake": Vector4(travel.x, travel.y, 0.0, reach),
		"wake": Vector4(wake_pos.x, wake_pos.z, radius * 0.9,
			strength * WAKE_STRENGTH * exp(-age * 1.6)),
		"wake_wake": Vector4(wake_dir.x, wake_dir.y, age, reach),
		"awake": awake,
	}


## Radius and strength per mover kind, in metres. A runner at a walk moves grass ~0.2 m at the tip,
## a sprint ~0.5 m; the airship's wash is wide and low so the grass lies down under it.
func _profile(mover: Node3D, speed: float) -> Dictionary:
	if mover is ThirdPersonCharacter:
		var runner := mover as ThirdPersonCharacter
		if runner.is_crouching:
			return {"radius": 0.95, "strength": 0.2, "resting": 0.05, "reach": 1.0}
		if runner.is_sprinting:
			return {"radius": 1.5, "strength": 0.5, "resting": 0.0, "reach": 1.0}
		return {"radius": 1.2, "strength": 0.28, "resting": 0.04, "reach": 1.0}
	if mover.is_in_group(&"vegetation_wash"):
		var wash := _wash_profile(mover)
		wash["static"] = true
		return wash
	if mover.is_in_group(&"enemies"):
		return {"radius": 1.1, "strength": 0.24, "resting": 0.0, "reach": 1.0,
			"stride_gain": 1.0}
	return {"radius": 1.0, "strength": 0.2 * clampf(speed / 3.0, 0.0, 1.0), "resting": 0.0,
		"reach": 1.0}


## A wash (dropship thruster, thruster burst) only reaches the canopy when it is close to it; the
## strength comes from the emitter's own `intensity`, the reach from its height above the ground.
func _wash_profile(mover: Node3D) -> Dictionary:
	var radius := 16.0
	var strength := 0.55
	var intensity := 1.0
	if "wash_radius" in mover:
		radius = float(mover.get("wash_radius"))
	if "wash_strength" in mover:
		strength = float(mover.get("wash_strength"))
	if "intensity" in mover:
		intensity = float(mover.get("intensity"))
	var ground := _ground_below(mover)
	var height := maxf(mover.global_position.y - ground, 0.0)
	var reach := clampf(1.0 - height / 18.0, 0.0, 1.0)
	return {"radius": radius, "strength": strength * intensity, "resting": 0.0, "reach": reach}


func _ground_below(mover: Node3D) -> float:
	var id := mover.get_instance_id()
	var cached: Dictionary = _wash_ground.get(id, {})
	var now := float(Time.get_ticks_msec()) / 1000.0
	if not cached.is_empty() and now - float(cached.get("at", -99.0)) < 0.5:
		return float(cached.get("y", mover.global_position.y))
	var y := mover.global_position.y
	var space := mover.get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(mover.global_position,
			mover.global_position + Vector3.DOWN * 60.0)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			y = (hit["position"] as Vector3).y
	_wash_ground[id] = {"y": y, "at": now}
	return y


func _actor_id(mover: Node3D) -> StringName:
	var archetype: Variant = mover.get("archetype")
	if archetype != null and archetype is EnemyArchetype:
		return (archetype as EnemyArchetype).id
	return &"gunner"


## Enemies and WARDENs get their footfalls from the same field that bends the grass: they are already
## sampled here, and the field is the only thing that knows which stand they are inside.
func _enemy_footsteps(mover: Node3D, position: Vector3, speed: float, gain: float,
		delta: float) -> void:
	if gain <= 0.0 or speed < 0.4:
		return
	var surface := surface_hint(position)
	if not ENEMY_SURFACES.has(surface):
		return
	var id := mover.get_instance_id()
	var state: Dictionary = _states.get(id, {})
	var travelled: float = float(state.get("stride", 0.0)) + speed * delta
	if travelled < ENEMY_STRIDE:
		state["stride"] = travelled
		_states[id] = state
		return
	state["stride"] = 0.0
	_states[id] = state
	var trim := -2.0 if surface == &"grass" else 0.0
	Audio.play_footstep(_actor_id(mover), surface, position + Vector3.DOWN * 0.1,
		{"volume_db": trim, "muffle": 0.6 if surface == &"grass" else 0.0})


func _clear_samples() -> void:
	mover_count = 0
	mover_positions = PackedVector4Array()
	mover_wakes = PackedVector4Array()
	_push_buffers()


func _push_buffers() -> void:
	for material in _materials:
		if material == null:
			continue
		material.set_shader_parameter("mover_count", mover_count)
		material.set_shader_parameter("mover_pos", mover_positions)
		material.set_shader_parameter("mover_wake", mover_wakes)


## Mirrors the shader's world -> instance conversion for a clump with this basis and returns the
## world displacement the shader would actually produce. The suite compares it against the intended
## push for several yaws, because the first version of the shader applied the rotation twice and bent
## every randomly-yawed clump its own way while still reporting the right magnitude.
func displaced_world(world_push: Vector3, basis: Basis) -> Vector3:
	var scale := basis.x.length()
	var local := basis.transposed() * world_push / maxf(scale * scale, 0.0001)
	return basis * local


## Test and debug hook: what the shader would receive for a point, without a renderer.
func sample_push_at(position: Vector3) -> Vector2:
	var push := Vector2.ZERO
	for index in mover_count:
		var head := mover_positions[index]
		var wake := mover_wakes[index]
		var delta := Vector2(position.x - head.x, position.z - head.y)
		var distance := delta.length()
		var fall := 1.0 - smoothstep(head.z * 0.45, head.z, distance)
		if fall <= 0.001:
			continue
		var away := delta / maxf(distance, 0.001)
		var travel := Vector2(wake.x, wake.y)
		var side := (away * 0.85 + travel * 0.55).normalized()
		var age := wake.z
		var settle := exp(-age * 1.7)
		var wobble := sin(age * 13.0 + position.x * 0.9 + position.z * 1.3) * exp(-age * 2.2)
		push += side * head.w * fall * wake.w * (settle + 0.35 * wobble)
	return push
