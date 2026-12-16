## The VFX facade. Drop one VFXSpawner node in a level, call VFXSpawner.instance (or wire it
## explicitly), then play effects by surface and direction:
##
##	var vfx := VFXSpawner.instance
##	var hit := camera_rig.get_aim_point()
##	vfx.spawn_impact(VFX.Surface.METAL, hit, normal, shot_dir)
##	vfx.spawn_tracer(muzzle.global_position, hit, VFX.Weapon.RIFLE)
##	var gun := vfx.attach_weapon(VFX.Weapon.RIFLE, rifle_root)   # once, on equip
##	gun.fire()
##	var blade := vfx.spawn_sword_trail(sword/marker "Blade")
##	vfx.get_screen().damage(0.4, vfx.get_screen().dir_from_world(hit, camera))
##	vfx.spawn_explosion(bomb.global_position)
##
## Every one-shot effect is a scene under scenes/vfx/ recycled through a small pool, so shooting
## does not allocate. Counts and the measured budget are in reports/CAPY-56.md.
##
## The spawner also owns the weather bridge: it samples the level's WorldEnvironment into
## VFXAtmosphere, which publishes the fog and wetness every effect shader reads, and which shortens
## a spark's life when the world is wet.
class_name VFXSpawner
extends Node3D

static var instance: VFXSpawner

const SCENES := {
	&"muzzle_pistol": preload("res://scenes/vfx/muzzle_flash_pistol.tscn"),
	&"muzzle_rifle": preload("res://scenes/vfx/muzzle_flash_rifle.tscn"),
	&"shell": preload("res://scenes/vfx/shell.tscn"),
	&"tracer_rifle": preload("res://scenes/vfx/tracer_rifle.tscn"),
	&"tracer_pistol": preload("res://scenes/vfx/tracer_pistol.tscn"),
	&"impact_metal": preload("res://scenes/vfx/impact_metal.tscn"),
	&"impact_concrete": preload("res://scenes/vfx/impact_concrete.tscn"),
	&"impact_puddle": preload("res://scenes/vfx/impact_puddle.tscn"),
	&"impact_foliage": preload("res://scenes/vfx/impact_foliage.tscn"),
	&"impact_armor": preload("res://scenes/vfx/impact_armor.tscn"),
	&"impact_dirt": preload("res://scenes/vfx/impact_dirt.tscn"),
	&"impact_glass": preload("res://scenes/vfx/impact_glass.tscn"),
	&"impact_flesh": preload("res://scenes/vfx/impact_flesh.tscn"),
	&"decal": preload("res://scenes/vfx/impact_decal.tscn"),
	&"decal_glass": preload("res://scenes/vfx/impact_decal_glass.tscn"),
	&"whiff": preload("res://scenes/vfx/sword_whiff.tscn"),
	&"parry": preload("res://scenes/vfx/parry_sparks.tscn"),
	&"heavy_hit": preload("res://scenes/vfx/heavy_hit.tscn"),
	&"ground_slam": preload("res://scenes/vfx/ground_slam.tscn"),
	&"dust": preload("res://scenes/vfx/dust_puff.tscn"),
	&"splash": preload("res://scenes/vfx/water_splash.tscn"),
	&"explosion": preload("res://scenes/vfx/explosion.tscn"),
	&"weapon": preload("res://scenes/vfx/weapon_fx.tscn"),
	&"sword_trail": preload("res://scenes/vfx/sword_trail.tscn"),
	&"tendril_discharge": preload("res://scenes/vfx/tendril_discharge.tscn"),
	&"screen": preload("res://scenes/vfx/screen_fx.tscn"),
}

const AMBIENT_SCENES := {
	VFX.Ambient.FOG_MOTES: preload("res://scenes/vfx/ambient_motes.tscn"),
	VFX.Ambient.ASH: preload("res://scenes/vfx/ambient_ash.tscn"),
	VFX.Ambient.EMBERS: preload("res://scenes/vfx/ambient_embers.tscn"),
	VFX.Ambient.CEILING_DUST: preload("res://scenes/vfx/ambient_ceiling_dust.tscn"),
	VFX.Ambient.RAIN: preload("res://scenes/vfx/ambient_rain.tscn"),
	VFX.Ambient.SPRAY: preload("res://scenes/vfx/ambient_spray.tscn"),
}

## Concurrent instances per effect. Anything beyond the cap recycles the oldest, which is how the
## particle budget is held under sustained fire (see reports/CAPY-56.md for the measured ceiling).
const POOL_LIMIT := {
	&"muzzle_pistol": 8,
	&"muzzle_rifle": 8,
	&"shell": 20,
	&"tracer_rifle": 12,
	&"tracer_pistol": 10,
	&"impact_metal": 13,
	&"impact_concrete": 12,
	&"impact_puddle": 10,
	&"impact_foliage": 10,
	&"impact_armor": 12,
	&"impact_dirt": 10,
	&"impact_glass": 10,
	&"impact_flesh": 10,
	&"decal": 48,
	&"decal_glass": 24,
	&"whiff": 2,
	&"parry": 5,
	&"heavy_hit": 3,
	&"ground_slam": 3,
	&"dust": 10,
	&"splash": 6,
	&"explosion": 3,
	&"tendril_discharge": 4,
}

const IMPACT_SCENES := {
	VFX.Surface.METAL: &"impact_metal",
	VFX.Surface.CONCRETE: &"impact_concrete",
	VFX.Surface.PUDDLE: &"impact_puddle",
	VFX.Surface.FOLIAGE: &"impact_foliage",
	VFX.Surface.ARMOR: &"impact_armor",
	VFX.Surface.DIRT: &"impact_dirt",
	VFX.Surface.GLASS: &"impact_glass",
	VFX.Surface.FLESH: &"impact_flesh",
}

var _pools := {}   # name -> Array[Node] free instances
var _live := {}    # name -> Array[Node] instances in play
var _camera: Camera3D
var _screen: VFXScreen
var _weapon_fx := {}   # weapon root -> VFXWeapon
## Instantiate a few of every pooled scene at start-up so the first shot of a firefight does not
## pay for scene loading (the bench shows the difference as a p95 hitch).
@export var prewarm := true


func _ready() -> void:
	instance = self
	_screen = SCENES[&"screen"].instantiate() as VFXScreen
	add_child(_screen)
	_sample_atmosphere()
	set_process(true)
	if prewarm:
		prewarm_pools()


## Re-reads the level's fog twice a second: cheap (one Environment read) and it catches a level
## swapping preset mid-mission, which the intro and the facility entrance both do.
func _process(delta: float) -> void:
	_atmo_timer -= delta
	if _atmo_timer <= 0.0:
		_atmo_timer = 0.5
		_sample_atmosphere()


var _atmo_timer := 0.5


## Pushes an Environment's weather into VFXAtmosphere. Levels that build their air in code call
## this directly; otherwise the spawner finds the WorldEnvironment above it.
func set_atmosphere(environment: Environment) -> void:
	VFXAtmosphere.sample(environment)


func _sample_atmosphere() -> void:
	var world := _find_world_environment()
	VFXAtmosphere.sample(world.environment if world else null)


func _find_world_environment() -> WorldEnvironment:
	# The spawner is normally a child of the level root, with the preset's WorldEnvironment beside
	# or above it, so search upwards first and then the whole viewport tree.
	var node: Node = self
	while node:
		for child in node.get_children():
			if child is WorldEnvironment:
				return child
		node = node.get_parent()
	var tree_root := get_tree().current_scene
	if tree_root:
		for found in tree_root.find_children("*", "WorldEnvironment", true, false):
			return found as WorldEnvironment
	return null


func _exit_tree() -> void:
	if instance == self:
		instance = null


func set_camera(camera: Camera3D) -> void:
	_camera = camera


func get_camera() -> Camera3D:
	return _camera


func get_screen() -> VFXScreen:
	return _screen


# --- Weapons ----------------------------------------------------------------------------------

## Muzzle flash oriented along the barrel. `axis` is the barrel direction in world space.
func spawn_muzzle_flash(kind: VFX.Weapon, position: Vector3, axis := Vector3.FORWARD) -> VFXEffect:
	var name := &"muzzle_rifle" if kind == VFX.Weapon.RIFLE else &"muzzle_pistol"
	var fx := _take(name) as VFXEffect
	if fx == null:
		return null
	fx.global_transform = Transform3D(_basis_with_y(axis), position)
	fx.play()
	return fx


## Casing out of the ejection port: bounces on world geometry and is recycled after ~6 s.
func spawn_shell(position: Vector3, axis: Vector3, side: Vector3, kind: VFX.Weapon) -> VFXEffect:
	var fx := _take(&"shell") as VFXShell
	if fx == null:
		return null
	fx.global_transform = Transform3D(Basis(), position)
	fx.play_at(Transform3D(Basis(), position), axis, side)
	if kind == VFX.Weapon.PISTOL:
		fx.scale = Vector3.ONE * 0.85
	return fx


## Tracer from muzzle to impact. The rifle gets the long HDR streak, the pistol a short subtle one.
func spawn_tracer(from: Vector3, to: Vector3, kind: VFX.Weapon) -> VFXEffect:
	var name := &"tracer_rifle" if kind == VFX.Weapon.RIFLE else &"tracer_pistol"
	var fx := _take(name) as VFXTracer
	if fx == null:
		return null
	fx.aim_at(from, to)
	fx.play()
	return fx


## Weapon effects bundle (flash, casing, barrel smoke, rifle heat haze). Attach once per weapon;
## re-attaching to the same root returns the existing bundle.
func attach_weapon(kind: VFX.Weapon, weapon_root: Node3D) -> VFXWeapon:
	if _weapon_fx.has(weapon_root):
		var existing := _weapon_fx[weapon_root] as VFXWeapon
		existing.set_mode(kind)
		return existing
	var fx := SCENES[&"weapon"].instantiate() as VFXWeapon
	var muzzle := weapon_root.find_child("Muzzle", true, false) as Node3D
	if muzzle == null:
		muzzle = weapon_root
	var grip := weapon_root.find_child("Grip", true, false) as Node3D
	fx.setup(self, muzzle, grip)
	weapon_root.add_child(fx)
	fx.set_mode(kind)
	_weapon_fx[weapon_root] = fx
	return fx


# --- Bullet impacts ---------------------------------------------------------------------------

## Surface-correct bullet impact plus (for hard surfaces) a scorch decal.
## `normal` points out of the surface; `incoming` is the round's travel direction.
func spawn_impact(surface: VFX.Surface, position: Vector3, normal: Vector3, incoming := Vector3.DOWN) -> void:
	var fx := _take(IMPACT_SCENES[surface]) as VFXEffect
	if fx:
		fx.global_transform = Transform3D(_impact_basis(normal, incoming), position)
		fx.scale = Vector3.ONE * (0.9 if surface == VFX.Surface.DIRT else 1.0)
		# The impact is rotated so local +Y is the surface normal; gravity has to follow it round.
		fx.apply_world_gravity()
		fx.play()
	if VFX.SURFACE_DECAL[surface]:
		spawn_decal(surface, position, normal)


## Mark the surface is left with: a scorch on metal and concrete, a fracture on glass. Pooled; the
## oldest is recycled past the cap.
func spawn_decal(surface: VFX.Surface, position: Vector3, normal: Vector3) -> void:
	var cracked: bool = VFX.SURFACE_CRACK.get(surface, false)
	var fx := _take(&"decal_glass" if cracked else &"decal") as VFXEffect
	if fx == null:
		return
	var up := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	# Decals project along their local -Y, so -Y points into the surface.
	var y := -normal.normalized()
	var x := y.cross(up).normalized()
	fx.global_transform = Transform3D(Basis(x, y, x.cross(y)), position + normal * 0.02)
	fx.rotate_object_local(Vector3.UP, randf() * TAU)
	fx.play()
	var decal := fx.get_node_or_null(^"Decal") as Decal
	if decal:
		decal.modulate = Color(1, 1, 1, 1) if surface != VFX.Surface.FOLIAGE else VFX.FOLIAGE


## Water or puddle hit: splash column plus mist.
func spawn_water_splash(position: Vector3, normal := Vector3.UP) -> void:
	var fx := _take(&"splash") as VFXEffect
	if fx == null:
		return
	fx.global_transform = Transform3D(_impact_basis(normal, -normal), position)
	fx.play()


# --- Sword ------------------------------------------------------------------------------------

## Trail that follows the blade marker (local +Y from hilt to tip). Free it when the sword is
## unequipped; it holds no pool slot.
func spawn_sword_trail(blade: Node3D, base_offset := 0.18, blade_length := 0.95) -> VFXSwordTrail:
	var fx := SCENES[&"sword_trail"].instantiate() as VFXSwordTrail
	add_child(fx)
	fx.blade = blade
	fx.base_offset = base_offset
	fx.blade_length = blade_length
	return fx


## Blade-on-blade clash: the hardest, shortest spark burst in the game (VFXTiming.CLASH_*).
func spawn_parry(position: Vector3, normal: Vector3, incoming := Vector3.DOWN) -> void:
	var fx := _take(&"parry") as VFXEffect
	if fx == null:
		return
	fx.global_transform = Transform3D(_impact_basis(normal, incoming), position)
	fx.apply_world_gravity()
	fx.play()


## The tendril lash's landing shock: white-hot star, an accent halo, an air ring and a light pulse,
## with ionised sparks falling out of the contact point afterwards. `power` scales the whole beat.
func spawn_tendril_discharge(position: Vector3, colour := VFX.ACID,
		power := 1.0) -> VFXTendrilDischarge:
	var fx := _take(&"tendril_discharge") as VFXTendrilDischarge
	if fx == null:
		return null
	fx.global_transform = Transform3D(Basis(), position)
	fx.configure(colour, power)
	fx.play()
	return fx


## Heavy sword hit on a body: red-white flash, sparks and a brief glow.
func spawn_heavy_hit(position: Vector3, direction: Vector3) -> void:
	var fx := _take(&"heavy_hit") as VFXEffect
	if fx == null:
		return
	fx.global_transform = Transform3D(_basis_with_y(direction.normalized()), position)
	fx.apply_world_gravity()
	fx.play()


## A sword swing that hits nothing: a thin sheet of displaced air, no sparks. Players read a whiff
## from this and from the swing sound, and it costs five particles.
func spawn_swing_whiff(position: Vector3, direction: Vector3) -> void:
	var fx := _take(&"whiff") as VFXEffect
	if fx == null:
		return
	fx.global_transform = Transform3D(_basis_with_y(direction.normalized()), position)
	fx.apply_world_gravity()
	fx.play()


## Ground slam: radial dust and grit out of the floor.
func spawn_ground_slam(position: Vector3) -> void:
	var fx := _take(&"ground_slam") as VFXEffect
	if fx == null:
		return
	fx.global_position = position
	fx.apply_world_gravity()
	fx.play()


# --- World contact ----------------------------------------------------------------------------

## Footstep or landing dust. `strength` 0.2 walk ... 1 sprint/landing.
func spawn_dust(position: Vector3, normal := Vector3.UP, strength := 0.5) -> VFXEffect:
	var fx := _take(&"dust") as VFXDust
	if fx == null:
		return null
	fx.play_at(position, normal)
	fx.scale = Vector3.ONE * clampf(strength, 0.25, 2.0)
	fx.duration = lerpf(0.5, 1.3, clampf(strength, 0.0, 1.0))
	return fx


# --- Big moments ------------------------------------------------------------------------------

func spawn_explosion(position: Vector3) -> VFXEffect:
	var fx := _take(&"explosion") as VFXEffect
	if fx == null:
		return null
	fx.global_position = position
	fx.apply_world_gravity()
	fx.play()
	return fx


## Persistent fog motes / ash / embers / ceiling dust / rain / spray. Parented to the spawner and
## centred on `follow` when given (normally the player camera).
func spawn_ambient(kind: VFX.Ambient, follow: Node3D = null, position := Vector3.ZERO) -> VFXAmbient:
	var fx := AMBIENT_SCENES[kind].instantiate() as VFXAmbient
	add_child(fx)
	if follow:
		fx.follow(follow)
	else:
		fx.global_position = position
	return fx


## Airship thruster wash, parented under the engine node so it rides the hull.
func attach_airship_wash(engine: Node3D, intensity := 1.0) -> VFXAirshipWash:
	var fx := preload("res://scenes/vfx/airship_wash.tscn").instantiate() as VFXAirshipWash
	fx.intensity = intensity
	engine.add_child(fx)
	return fx


## Freefall streaks around the camera during the drop.
func attach_freefall(camera: Node3D) -> VFXFreefall:
	var fx := preload("res://scenes/vfx/freefall.tscn").instantiate() as VFXFreefall
	camera.add_child(fx)
	return fx


## The bomb's breathing glow, parented to the prop.
func attach_bomb_glow(bomb: Node3D) -> VFXBombGlow:
	var fx := preload("res://scenes/vfx/bomb_glow.tscn").instantiate() as VFXBombGlow
	bomb.add_child(fx)
	return fx


## Fills each pool with a few ready instances. Call once, on level load.
func prewarm_pools() -> void:
	for name in POOL_LIMIT:
		var pool: Array = _pools.get_or_add(name, [])
		var want := mini(int(POOL_LIMIT[name]), 4)
		while pool.size() < want:
			var fx: Node = SCENES[name].instantiate()
			add_child(fx)
			(fx as VFXEffect).halt()
			(fx as VFXEffect).finished.connect(_on_finished.bind(name, fx))
			pool.append(fx)


# --- Introspection (bench + smoke tests) ------------------------------------------------------

## Live instance counts per effect name.
func live_counts() -> Dictionary:
	var out := {}
	for key in _live:
		if (_live[key] as Array).size() > 0:
			out[key] = (_live[key] as Array).size()
	return out


## Total particles currently being simulated by pooled one-shot effects.
func active_particle_count() -> int:
	var total := 0
	for node in find_children("*", "GPUParticles3D", true, false):
		var p := node as GPUParticles3D
		if p.emitting:
			total += p.amount
	return total


func clear() -> void:
	for key in _live.keys():
		for fx in (_live[key] as Array).duplicate():
			_recycle(key, fx)


# --- Pool internals ---------------------------------------------------------------------------

func _take(name: StringName) -> Node:
	var live: Array = _live.get_or_add(name, [])
	var pool: Array = _pools.get_or_add(name, [])
	var limit := int(POOL_LIMIT.get(name, 8))
	while live.size() >= limit:
		_recycle(name, live[0])
	var fx: Node
	if pool.is_empty():
		fx = SCENES[name].instantiate()
		add_child(fx)
		(fx as VFXEffect).finished.connect(_on_finished.bind(name, fx))
	else:
		fx = pool.pop_back()
	live.append(fx)
	return fx


func _on_finished(name: StringName, fx: Node) -> void:
	_recycle(name, fx)


func _recycle(name: StringName, fx: Node) -> void:
	var live: Array = _live.get_or_add(name, [])
	live.erase(fx)
	if fx is VFXEffect:
		(fx as VFXEffect).halt()
	var pool: Array = _pools.get_or_add(name, [])
	if pool.size() < int(POOL_LIMIT.get(name, 8)) * 2:
		pool.append(fx)
	else:
		fx.queue_free()


## Basis with +Y along `axis`; the impact and muzzle scenes are built around that convention.
func _basis_with_y(axis: Vector3) -> Basis:
	var y := axis.normalized() if axis.length_squared() > 0.0001 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


## Impact orientation: +Y is the surface normal, -Z faces back along the incoming round so the
## debris cone deflects away from the shooter.
func _impact_basis(normal: Vector3, incoming: Vector3) -> Basis:
	var y := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var back := incoming.normalized()
	# Head-on hits leave `incoming` parallel to the surface normal; a perpendicular reference keeps
	# the basis valid instead of collapsing it to zero (which flattened every burst into one point).
	if back.length_squared() < 0.0001 or absf(back.dot(y)) > 0.98:
		back = y.cross(Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.UP)
	var x := back.cross(y)
	if x.length_squared() < 0.0001:
		x = y.cross(Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.UP)
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)
