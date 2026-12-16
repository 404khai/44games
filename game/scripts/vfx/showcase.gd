## The VFX showcase: every effect in the game, on demand, in three lighting rigs.
##
## The point is proof. Each effect can be fired from a key or from the command line with the camera
## already framed for it, in a rig chosen to answer a specific question:
##
##   rig=dark   a black room. Does the flash have a hot core? Does its light actually reach the wall,
##              the character and the weapon? Does the smoke read against nothing?
##   rig=fog    the drop-storm preset (density 1.0, wetness 1.0). Does a tracer bloom? Do the sparks
##              die faster? Does smoke sit inside the haze instead of on top of it?
##   rig=far    the same room from 14 m. Does the effect still read at gameplay range, where the
##              player actually is?
##
## Keys: 1 pistol flash · 2 rifle burst · 3 tracer · 4 impact sweep (every surface) · 5 blade clash
##       6 sword swing · 7 blast · 8 world contact (dust, slam, splash) · 9 whiff · 0 cycle rig
##
## Command line (after `--`):
##   shot=<id>      muzzle_pistol, muzzle_rifle, tracer, clash, sword, blast, dust, slam, splash,
##                  whiff, impact_metal, impact_concrete, impact_glass, impact_flesh,
##                  impact_dirt, impact_foliage, impact_puddle, impact_armor
##   rig=<id>       dark | fog | far
##   loop=<secs>    repeat the shot every N seconds so a recording catches it (default 1.6)
##   demo           walk every shot in order, one per beat, forever
extends Node3D

const PISTOL := preload("res://assets/weapons/pistol/pistol.glb")
const RIFLE := preload("res://assets/weapons/rifle/rifle.glb")
const SWORD := preload("res://assets/weapons/sword/sword.glb")
const BOMB := preload("res://assets/props/bomb/bomb.glb")
const FONT := preload("res://assets/ui/fonts/SpaceMono-Bold.ttf")
const INTERIOR := preload("res://environments/preset_interior_facility.tscn")
const STORM := preload("res://environments/preset_drop_storm.tscn")

const ACID := Color("#C8FF1E")
const HULL := Color("#D9DCD6")
const GRAPHITE := Color("#1C1E21")
const STEEL := Color("#8E9499")
const CONCRETE := Color("#6B7177")
const CRIMSON := Color("#B3121F")
const FOLIAGE := Color("#2F4A3F")
const DIRT := Color("#5B5245")

## Targets sit in a row on the back wall, one per surface, so the impact sweep is a visual comparison.
const TARGET_X := {
	VFX.Surface.METAL: -3.5,
	VFX.Surface.CONCRETE: -2.5,
	VFX.Surface.GLASS: -1.5,
	VFX.Surface.FLESH: -0.5,
	VFX.Surface.ARMOR: 0.5,
	VFX.Surface.FOLIAGE: 1.5,
	VFX.Surface.DIRT: 2.5,
	VFX.Surface.PUDDLE: 3.5,
}
const TARGET_Y := 1.35
const WALL_Z := -5.8
const MUZZLE_AT := Vector3(0.0, 1.4, -0.6)
const BLAST_AT := Vector3(0.0, 0.85, -3.2)
const CLASH_AT := Vector3(0.0, 1.5, -1.8)

const SHOTS := [
	"muzzle_pistol", "muzzle_rifle", "tracer", "impact_metal", "impact_concrete", "impact_glass",
	"impact_flesh", "impact_dirt", "impact_foliage", "impact_puddle", "impact_armor", "clash",
	"sword", "whiff", "blast", "dust", "slam", "splash",
]

var spawner: VFXSpawner
var camera: Camera3D
var env_root: Node
var rig := "dark"
var _timer := 0.0
var _loop := 1.6
var _shot := ""
var _demo := false
var _demo_index := 0
var _demo_clock := 0.0
var _pistol_fx: VFXWeapon
var _rifle_fx: VFXWeapon
var _sword_trail: VFXSwordTrail
var _sword_pivot: Node3D
var _bomb: Node3D
var _status: Label
var _lights: Array[Light3D] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		var key := kv[0]
		var value := kv[1] if kv.size() > 1 else "1"
		match key:
			"shot":
				_shot = value
			"rig":
				rig = value
			"loop":
				_loop = value.to_float()
			"demo":
				_demo = true
	_build_stage()
	spawner = VFXSpawner.new()
	spawner.name = "VFXSpawner"
	add_child(spawner)
	spawner.set_camera(camera)
	_attach_weapons()
	_attach_sword()
	spawner.attach_bomb_glow(_bomb)
	if _demo:
		_shot = SHOTS[0]
	_frame_camera(_shot if not _shot.is_empty() else "muzzle_rifle")
	_fire(_shot if not _shot.is_empty() else "muzzle_rifle")
	_build_ui()


func _process(delta: float) -> void:
	_process_swing(delta)
	if _demo:
		_demo_clock += delta
		if _demo_clock >= _loop:
			_demo_clock = 0.0
			_demo_index = (_demo_index + 1) % SHOTS.size()
			_shot = SHOTS[_demo_index]
			_frame_camera(_shot)
			_fire(_shot)
	elif not _shot.is_empty():
		_timer += delta
		if _timer >= _loop:
			_timer = 0.0
			_fire(_shot)
	_update_status()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).keycode:
		KEY_1: _set_shot("muzzle_pistol")
		KEY_2: _set_shot("muzzle_rifle")
		KEY_3: _set_shot("tracer")
		KEY_4: _sweep_impacts()
		KEY_5: _set_shot("clash")
		KEY_6: _set_shot("sword")
		KEY_7: _set_shot("blast")
		KEY_8: _set_shot("slam")
		KEY_9: _set_shot("whiff")
		KEY_0: _cycle_rig()


## Fires one shot in one rig, for a capture tool that walks the whole set inside a single process
## (each launch costs more than every frame in it on a software renderer over a FUSE-mounted tree).
func apply_shot(id: String, rig_name: String) -> void:
	rig = rig_name
	_apply_rig()
	# Clear the pool between shots: smoke from the previous effect drifting through the next one's
	# frame made the capture set lie about what each effect looks like on its own.
	if spawner:
		spawner.clear()
	_set_shot(id)


func _set_shot(id: String) -> void:
	_shot = id
	_demo = false
	_timer = 0.0
	_frame_camera(id)
	_fire(id)


func _sweep_impacts() -> void:
	for surface in TARGET_X:
		var at := Vector3(TARGET_X[surface], TARGET_Y, WALL_Z + 0.12)
		spawner.spawn_impact(surface, at, Vector3.BACK, Vector3.FORWARD)


func _cycle_rig() -> void:
	rig = "fog" if rig == "dark" else ("far" if rig == "fog" else "dark")
	_apply_rig()
	_frame_camera(_shot)


# --- Stage ------------------------------------------------------------------------------------

func _build_stage() -> void:
	camera = Camera3D.new()
	camera.name = "ShowcaseCamera"
	camera.fov = 55.0
	add_child(camera)
	camera.make_current()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(26, 20)
	_add(floor_mesh, _mat(CONCRETE, 0.0, 0.78), Vector3(0, 0, -1))
	var wall := BoxMesh.new()
	wall.size = Vector3(13, 4.6, 0.3)
	_add(wall, _mat(HULL, 0.0, 0.62), Vector3(0, 2.3, WALL_Z - 0.12))
	# Dark lower band so the wall has a horizon line the effects can cross.
	var band := BoxMesh.new()
	band.size = Vector3(13, 1.1, 0.06)
	_add(band, _mat(GRAPHITE, 0.2, 0.5), Vector3(0, 0.55, WALL_Z + 0.06))
	for surface in TARGET_X:
		_build_target(surface, Vector3(TARGET_X[surface], TARGET_Y, WALL_Z + 0.1))
	# Water pool, for the splash and puddle hits that land on the floor.
	var pool := CylinderMesh.new()
	pool.top_radius = 1.1
	pool.bottom_radius = 1.1
	pool.height = 0.03
	pool.radial_segments = 36
	_add(pool, _mat(Color("#123A3A"), 0.0, 0.06, 0.9), Vector3(2.6, 0.015, 0.9))
	# A graphite block beside the muzzle so a flash has something to paint at close range.
	var block := BoxMesh.new()
	block.size = Vector3(1.0, 2.0, 0.5)
	_add(block, _mat(GRAPHITE, 0.1, 0.55), Vector3(1.5, 1.0, -1.9))
	# Bomb prop for the blast.
	_bomb = BOMB.instantiate()
	_bomb.name = "Bomb"
	_bomb.position = BLAST_AT
	_bomb.rotation = Vector3(-PI * 0.45, 0.4, 0)
	_bomb.scale = Vector3.ONE * 0.9
	add_child(_bomb)
	_apply_rig()


func _build_target(surface: VFX.Surface, at: Vector3) -> void:
	var mesh: Mesh
	var mat: Material
	var size := Vector3(1.0, 1.0, 0.12)
	match surface:
		VFX.Surface.METAL:
			var plate := BoxMesh.new()
			plate.size = size
			mesh = plate
			# Painted steel: a fully metallic plate has nothing to reflect in a dark room and reads
			# as a black hole in the frame.
			mat = _mat(Color("#A8AEB3"), 0.35, 0.42)
		VFX.Surface.CONCRETE:
			var block := BoxMesh.new()
			block.size = size
			mesh = block
			mat = _mat(CONCRETE, 0.0, 0.9)
		VFX.Surface.GLASS:
			var pane := BoxMesh.new()
			pane.size = size
			mesh = pane
			var glass := _mat(Color("#9ED3D8"), 0.4, 0.06)
			(glass as StandardMaterial3D).albedo_color.a = 0.35
			(glass as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat = glass
		VFX.Surface.FLESH:
			var carcass := BoxMesh.new()
			carcass.size = size
			mesh = carcass
			mat = _mat(Color("#5E2026"), 0.0, 0.4)
		VFX.Surface.ARMOR:
			var armour := BoxMesh.new()
			armour.size = size
			mesh = armour
			mat = _mat(CRIMSON, 0.2, 0.38)
		VFX.Surface.FOLIAGE:
			var bush := BoxMesh.new()
			bush.size = size * 0.9
			mesh = bush
			mat = _mat(FOLIAGE, 0.0, 0.86)
		VFX.Surface.DIRT:
			var mound := BoxMesh.new()
			mound.size = size
			mesh = mound
			mat = _mat(DIRT, 0.0, 0.96)
		_:
			var water := BoxMesh.new()
			water.size = size
			mesh = water
			mat = _mat(Color("#123A3A"), 0.0, 0.05, 0.95)
	_add(mesh, mat, at)


func _add(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	add_child(mi)
	return mi


func _mat(colour: Color, metallic := 0.0, roughness := 0.6, emission_energy := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = colour
		mat.emission_energy_multiplier = emission_energy
	return mat


func _attach_weapons() -> void:
	var pistol := PISTOL.instantiate()
	pistol.name = "Pistol"
	pistol.position = MUZZLE_AT
	add_child(pistol)
	pistol.look_at(Vector3(0.0, 1.4, WALL_Z), Vector3.UP)
	pistol.rotate_y(PI)
	_pistol_fx = spawner.attach_weapon(VFX.Weapon.PISTOL, pistol)
	var rifle := RIFLE.instantiate()
	rifle.name = "Rifle"
	rifle.position = MUZZLE_AT + Vector3(0.55, 0.0, 0.0)
	add_child(rifle)
	rifle.look_at(Vector3(0.5, 1.4, WALL_Z), Vector3.UP)
	rifle.rotate_y(PI)
	_rifle_fx = spawner.attach_weapon(VFX.Weapon.RIFLE, rifle)


func _attach_sword() -> void:
	_sword_pivot = Node3D.new()
	_sword_pivot.name = "SwordPivot"
	_sword_pivot.position = Vector3(0.0, 1.25, -1.8)
	_sword_pivot.rotation = Vector3(0, 0, -2.2)
	add_child(_sword_pivot)
	var sword := SWORD.instantiate()
	sword.name = "Sword"
	add_child(sword)
	sword.reparent(_sword_pivot, false)
	sword.position = Vector3.ZERO
	var blade := Node3D.new()
	blade.name = "Blade"
	sword.add_child(blade)
	_sword_trail = spawner.spawn_sword_trail(blade, 0.2, 0.92)


# --- Rigs -------------------------------------------------------------------------------------

## Rebuilds lighting and air for the requested rig. Every rig is built here rather than in a preset so
## the three captures differ only in what we are asking about.
func _apply_rig() -> void:
	for light in _lights:
		light.queue_free()
	_lights.clear()
	if env_root:
		env_root.queue_free()
		env_root = null
	env_root = (STORM if rig == "fog" else INTERIOR).instantiate()
	env_root.name = "Env"
	add_child(env_root)
	for light in env_root.find_children("*", "Light3D", true, false):
		(light as Light3D).visible = false
	VFXAtmosphere.set_wetness(1.0 if rig == "fog" else -1.0)
	match rig:
		"dark":
			# A dark room, not a black one: the surfaces have to be legible so you can see what the
			# effect did to them, and everything else is switched off so the effect's own light shows.
			_key(Color("#CBD8DE"), 0.9, Vector3(-1.2, 3.4, 1.2), Vector3(64.0, 14.0, 0.0), 60.0)
			_add_fill(Color("#26383F"), 0.55, Vector3(0.4, 1.2, 1.6), 9.0)
			_wall_wash(Color("#728793"), 1.1)
		"fog":
			_key(Color("#D6E6EC"), 2.8, Vector3(-2.4, 4.2, 2.4), Vector3(52.0, 26.0, 0.0), 70.0)
			_add_fill(Color("#22333B"), 0.55, Vector3(1.2, 1.4, 2.0), 9.0)
			_rim(Color("#7FA9B8"), 1.8, Vector3(3.4, 2.6, -1.4), 3.0)
			_wall_wash(Color("#66808C"), 1.4)
		_:
			_key(Color("#E4EEF2"), 2.6, Vector3(-1.4, 4.0, 2.0), Vector3(58.0, 16.0, 0.0), 80.0)
			_add_fill(Color("#2C4049"), 0.5, Vector3(0.0, 2.0, 3.0), 12.0)
			_rim(Color("#4C6BFF"), 1.8, Vector3(-3.6, 2.2, -2.0), 2.0)


func _key(colour: Color, energy: float, at: Vector3, rot_deg: Vector3, spread: float) -> void:
	var spot := SpotLight3D.new()
	spot.position = at
	spot.rotation = Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))
	spot.light_color = colour
	spot.light_energy = energy
	spot.spot_range = 26.0
	spot.spot_angle = spread
	spot.shadow_enabled = true
	spot.light_volumetric_fog_energy = 0.35 if rig != "fog" else 1.1
	add_child(spot)
	_lights.append(spot)


func _add_fill(colour: Color, energy: float, at: Vector3, range_m: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = colour
	light.light_energy = energy
	light.omni_range = range_m
	light.light_volumetric_fog_energy = 0.0
	add_child(light)
	_lights.append(light)


## A low practical that grazes the target row, so a hit has a surface to read against.
func _wall_wash(colour: Color, energy: float) -> void:
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 2.6, WALL_Z + 2.6)
	light.light_color = colour
	light.light_energy = energy
	light.omni_range = 12.0
	light.light_volumetric_fog_energy = 0.15
	add_child(light)
	_lights.append(light)


func _rim(colour: Color, energy: float, at: Vector3, range_m: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = colour
	light.light_energy = energy
	light.omni_range = range_m
	light.light_volumetric_fog_energy = 0.4
	add_child(light)
	_lights.append(light)


# --- Framing and firing -----------------------------------------------------------------------

## Camera and subject for each shot. `far` multiplies the distance so the same framing is seen from
## gameplay range.
func _frame_camera(shot: String) -> void:
	var eye := Vector3(0.0, 1.7, 3.6)
	var look := Vector3(0.0, 1.4, -2.0)
	var fov := 55.0
	if shot.begins_with("impact_"):
		var surface := _surface_for(shot)
		var x: float = TARGET_X[surface]
		eye = Vector3(x + 0.15, 1.62, WALL_Z + 3.4)
		look = Vector3(x, TARGET_Y, WALL_Z)
		fov = 46.0
	elif shot == "muzzle_pistol" or shot == "muzzle_rifle":
		eye = Vector3(0.85, 1.62, 1.35)
		look = MUZZLE_AT + Vector3(0.0, 0.05, -0.4)
		fov = 48.0
	elif shot == "tracer":
		eye = Vector3(-0.9, 1.75, 2.9)
		look = Vector3(0.2, 1.45, -3.0)
		fov = 52.0
	elif shot == "clash":
		eye = Vector3(0.5, 1.62, 1.5)
		look = CLASH_AT
		fov = 44.0
	elif shot == "sword" or shot == "whiff":
		eye = Vector3(0.7, 1.6, 1.9)
		look = Vector3(0.0, 1.35, -1.8)
		fov = 50.0
	elif shot == "blast":
		eye = Vector3(0.4, 1.9, 4.4)
		look = BLAST_AT + Vector3(0.0, 0.6, 0.0)
		fov = 58.0
	elif shot == "dust" or shot == "slam" or shot == "splash":
		eye = Vector3(0.3, 1.55, 3.2)
		look = Vector3(0.3, 0.25, -1.2)
		fov = 50.0
	if rig == "far":
		var offset := eye - look
		eye = look + offset * 3.6
		fov = 24.0
	camera.position = eye
	camera.fov = fov
	camera.look_at(look)
	spawner.set_camera(camera)


func _surface_for(shot: String) -> VFX.Surface:
	match shot:
		"impact_metal": return VFX.Surface.METAL
		"impact_concrete": return VFX.Surface.CONCRETE
		"impact_glass": return VFX.Surface.GLASS
		"impact_flesh": return VFX.Surface.FLESH
		"impact_armor": return VFX.Surface.ARMOR
		"impact_foliage": return VFX.Surface.FOLIAGE
		"impact_puddle": return VFX.Surface.PUDDLE
		_: return VFX.Surface.DIRT


func _fire(shot: String) -> void:
	match shot:
		"muzzle_pistol":
			_fire_weapon(_pistol_fx)
		"muzzle_rifle":
			_fire_weapon(_rifle_fx)
		"tracer":
			var from := Vector3(-1.4, 1.5, 0.6)
			var to := Vector3(1.6, 1.35, WALL_Z + 0.1)
			spawner.spawn_tracer(from, to, VFX.Weapon.RIFLE)
			spawner.spawn_impact(VFX.Surface.CONCRETE, to, Vector3.BACK, (to - from).normalized())
		"clash":
			spawner.spawn_parry(CLASH_AT, Vector3(0, 0.3, 1).normalized(), Vector3.BACK)
		"sword":
			_swing()
		"whiff":
			spawner.spawn_swing_whiff(Vector3(0.0, 1.35, -1.9), Vector3(1, 0, 0.2))
			_swing()
		"blast":
			spawner.spawn_explosion(BLAST_AT)
		"dust":
			spawner.spawn_dust(Vector3(0.3, 0.02, -1.2), Vector3.UP, 1.0)
		"slam":
			spawner.spawn_ground_slam(Vector3(0.3, 0.02, -1.2))
		"splash":
			spawner.spawn_water_splash(Vector3(2.6, 0.04, 0.9), Vector3.UP)
		_:
			if shot.begins_with("impact_"):
				var surface := _surface_for(shot)
				var at := Vector3(TARGET_X[surface], TARGET_Y, WALL_Z + 0.12)
				spawner.spawn_impact(surface, at, Vector3.BACK, Vector3.FORWARD)


## One shot from a real weapon, with the tracer and the hit it lands.
func _fire_weapon(weapon: VFXWeapon) -> void:
	if weapon == null:
		return
	weapon.fire()
	var muzzle := weapon.muzzle_position()
	var target := Vector3(muzzle.x * 0.4, 1.4, WALL_Z)
	var dir := (target - muzzle).normalized()
	spawner.spawn_tracer(muzzle, muzzle + dir * (muzzle.distance_to(target) + 0.4), weapon.kind)
	spawner.spawn_impact(VFX.Surface.CONCRETE, target, Vector3.BACK, dir)


var _swing_t := -1.0


## A single slash: the pivot sweeps and the trail follows the blade.
func _swing() -> void:
	_swing_t = 0.0


func _process_swing(delta: float) -> void:
	if _swing_t < 0.0:
		return
	_swing_t += delta
	var span := 0.26
	var t := clampf(_swing_t / span, 0.0, 1.0)
	# Ease out: fast through the middle of the arc, where the trail is longest.
	var eased := 1.0 - pow(1.0 - t, 2.2)
	_sword_pivot.rotation.z = lerpf(-2.2, 1.1, eased)
	if t >= 1.0:
		_swing_t = -1.0


# --- HUD --------------------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(28, 28)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	panel.add_child(box)
	var title := Label.new()
	title.text = "VFX SHOWCASE  ·  CAPY-56"
	title.add_theme_color_override("font_color", ACID)
	title.add_theme_font_override("font", FONT)
	box.add_child(title)
	for line in [
		"1 pistol     2 rifle     3 tracer     4 impact sweep",
		"5 clash      6 sword     7 blast      8 world contact",
		"9 whiff      0 rig: dark / fog / far",
	]:
		var label := Label.new()
		label.text = line
		label.add_theme_font_override("font", FONT)
		label.add_theme_font_size_override("font_size", 12)
		box.add_child(label)
	_status = Label.new()
	_status.add_theme_color_override("font_color", HULL)
	_status.add_theme_font_override("font", FONT)
	_status.add_theme_font_size_override("font_size", 12)
	layer.add_child(_status)
	_status.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_status.position = Vector2(28, 640)
	_status.text = ""


func _update_status() -> void:
	if _status == null:
		return
	var live := 0
	for value in spawner.live_counts().values():
		live += int(value)
	_status.text = "%s   rig %s   effects %d   particles %d" % [
		_shot, rig, live, spawner.active_particle_count()]
