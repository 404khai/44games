## VFX showcase. One stage, every effect in the game on demand.
##
## Keys: 1 pistol · 2 rifle burst · 3 impacts (all surfaces) · 4 sword swings · 5 melee finishers
##       6 world fields · 7 bomb · 8 airship + freefall · 9 screen effects · 0 cycle lighting
##
## Scripted runs for recordings (user args after `--`):
##   demo                 24.5 s master sequence (every effect in order)
##   shot=<name>          loop one station: muzzle_rifle, muzzle_pistol, impact, sword, melee,
##                        world, explosion, airship, screen
##   start=<seconds>      jump the master sequence to a beat
##
## The stage is built here so the scene file stays small; the point is to exercise VFXSpawner the
## way gameplay will, against the real weapons, the sword and the bomb prop.
extends Node3D

const PISTOL := preload("res://assets/weapons/pistol/pistol.glb")
const RIFLE := preload("res://assets/weapons/rifle/rifle.glb")
const SWORD := preload("res://assets/weapons/sword/sword.glb")
const BOMB := preload("res://assets/props/bomb/bomb.glb")
const FONT := preload("res://assets/ui/fonts/SpaceMono-Bold.ttf")

const CONCRETE := Color("#6B7177")
const HULL := Color("#D9DCD6")
const GRAPHITE := Color("#1C1E21")
const STEEL := Color("#8E9499")
const CRIMSON := Color("#B3121F")
const FOLIAGE := Color("#2F4A3F")
const DIRT := Color("#5B5245")
const ACID := Color("#C8FF1E")

const TIMELINE := [
	[0.0, "intro"],
	[0.4, "pistol"],
	[2.0, "rifle"],
	[4.6, "impacts"],
	[6.6, "sword"],
	[9.2, "melee"],
	[11.0, "world"],
	[13.6, "bomb"],
	[16.0, "airship"],
	[18.6, "screen"],
	[22.6, "end"],
]
const LOOP_LENGTH := 24.5

var spawner: VFXSpawner
var screen: VFXScreen
var camera: Camera3D

var _t := 0.0
var _beat := -1
var _demo := false
var _shot := ""
var _shot_t := 0.0
var _shot_index := 0
var _pistol: Node3D
var _rifle: Node3D
var _pistol_fx: VFXWeapon
var _rifle_fx: VFXWeapon
var _sword_pivot: Node3D
var _sword: Node3D
var _sword_trail: VFXSwordTrail
var _bomb: Node3D
var _bomb_glow: VFXBombGlow
var _engine: Node3D
var _wash: VFXAirshipWash
var _freefall: VFXFreefall
var _embers: VFXAmbient
var _motes: VFXAmbient
var _ash: VFXAmbient
var _ceiling_dust: VFXAmbient
var _rain: VFXAmbient
var _spray: VFXAmbient
var _status: Label
var _swing := {&"active": false, &"t": 0.0, &"duration": 0.28, &"from": -2.1, &"to": 1.4}
var _burst := 0
var _burst_timer := 0.0
var _rng := RandomNumberGenerator.new()
var _preset_index := 0
var _freeze := false


func _ready() -> void:
	_rng.randomize()
	_build_stage()
	spawner = VFXSpawner.new()
	spawner.name = "VFXSpawner"
	add_child(spawner)
	spawner.set_camera(camera)
	screen = spawner.get_screen()
	_attach_weapons()
	_attach_sword()
	_attach_world()
	_motes = spawner.spawn_ambient(VFX.Ambient.FOG_MOTES, camera)
	_ash = spawner.spawn_ambient(VFX.Ambient.ASH, camera)
	_ash.set_active(false)
	_embers = spawner.spawn_ambient(VFX.Ambient.EMBERS, null, Vector3(4.6, 2.1, -5.4))
	_embers.set_active(false)
	_ceiling_dust = spawner.spawn_ambient(VFX.Ambient.CEILING_DUST, null, Vector3(-2.4, 3.9, -2.0))
	_ceiling_dust.set_active(false)
	_rain = spawner.spawn_ambient(VFX.Ambient.RAIN, camera)
	_rain.set_active(false)
	_spray = spawner.spawn_ambient(VFX.Ambient.SPRAY, camera)
	_spray.set_active(false)
	for arg in OS.get_cmdline_user_args():
		if arg == "demo":
			_demo = true
		elif arg.begins_with("start="):
			_t = arg.trim_prefix("start=").to_float()
		elif arg.begins_with("shot="):
			_shot = arg.trim_prefix("shot=")
		elif arg == "freeze":
			_freeze = true
	if _demo:
		_run_to(_t)
	if not _shot.is_empty():
		_apply_shot()


func _process(delta: float) -> void:
	_t += delta
	if _burst > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			_fire(_rifle_fx)
			_burst -= 1
			_burst_timer = 0.085
	_update_swing(delta)
	if not _shot.is_empty():
		_shot_tick(delta)
	if _demo:
		_advance_timeline()
	_update_status()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).keycode:
		KEY_1: _pistol_burst()
		KEY_2: _rifle_burst(18)
		KEY_3: _all_impacts()
		KEY_4: _sword_swing(0.22)
		KEY_5: _melee_finishers()
		KEY_6: _toggle_world()
		KEY_7: _bomb_moment()
		KEY_8: _airship_moment()
		KEY_9: _screen_moment()
		KEY_0: _cycle_lighting()


# --- Stage ------------------------------------------------------------------------------------

func _build_stage() -> void:
	camera = Camera3D.new()
	camera.name = "ShowcaseCamera"
	camera.position = Vector3(0, 1.5, 3.2)
	camera.fov = 55.0
	add_child(camera)
	camera.look_at(Vector3(0, 1.05, -2.0))
	camera.make_current()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(24, 18)
	_add_mesh(floor_mesh, _mat(CONCRETE, 0.0, 0.74), Vector3(0, 0, -2))
	var wall := BoxMesh.new()
	wall.size = Vector3(13, 4.6, 0.3)
	_add_mesh(wall, _mat(HULL, 0.0, 0.55), Vector3(0, 2.3, -6.1))
	var ceiling := BoxMesh.new()
	ceiling.size = Vector3(9, 0.22, 5.4)
	_add_mesh(ceiling, _mat(GRAPHITE, 0.0, 0.6), Vector3(-2.4, 4.1, -2.2))
	# Stations.
	_station("PISTOL", Vector3(-1.6, 1.3, -0.5))
	_station("RIFLE", Vector3(1.6, 1.34, -0.5))
	_station("SWORD", Vector3(-0.35, 1.9, -1.0))
	_station("BOMB", Vector3(0.6, 1.9, -3.4))
	_station("ARMOUR", Vector3(-3.1, 2.1, -5.6))
	var plate := BoxMesh.new()
	plate.size = Vector3(2.2, 1.9, 0.12)
	_add_mesh(plate, _mat(STEEL, 1.0, 0.35), Vector3(3.5, 1.25, -5.86))
	# Graphite target panel: impacts read best against a dark, matte surface.
	var panel := BoxMesh.new()
	panel.size = Vector3(1.9, 1.7, 0.1)
	_add_mesh(panel, _mat(GRAPHITE, 0.2, 0.55), Vector3(3.5, 1.3, -5.82))
	var torso := BoxMesh.new()
	torso.size = Vector3(0.72, 0.9, 0.36)
	_add_mesh(torso, _mat(GRAPHITE, 0.1, 0.3), Vector3(-3.1, 1.15, -5.7))
	var chest := BoxMesh.new()
	chest.size = Vector3(0.62, 0.55, 0.12)
	_add_mesh(chest, _mat(CRIMSON, 0.0, 0.42), Vector3(-3.1, 1.25, -5.49))
	var stand := BoxMesh.new()
	stand.size = Vector3(0.9, 0.7, 0.7)
	_add_mesh(stand, _mat(GRAPHITE, 0.0, 0.7), Vector3(-3.1, 0.35, -5.7))
	var puddle := CylinderMesh.new()
	puddle.top_radius = 1.0
	puddle.bottom_radius = 1.0
	puddle.height = 0.02
	puddle.radial_segments = 40
	_add_mesh(puddle, _mat(Color("#123A3A"), 0.0, 0.05, 0.85), Vector3(2.5, 0.012, 0.5))
	var mound := SphereMesh.new()
	mound.radius = 0.9
	mound.height = 0.34
	_add_mesh(mound, _mat(DIRT, 0.0, 0.9), Vector3(-3.8, 0.02, 0.6))
	for i in 3:
		var leaf := BoxMesh.new()
		leaf.size = Vector3(0.9, 0.5, 0.9)
		var leaf_mesh := _add_mesh(leaf, _mat(FOLIAGE, 0.0, 0.82),
				Vector3(4.2 + float(i) * 0.55, 0.55 + float(i) * 0.22, -2.6 - float(i) * 0.3))
		leaf_mesh.rotation.y = 0.4 * i
	for i in 2:
		var crate := BoxMesh.new()
		crate.size = Vector3(0.8, 0.8, 0.8)
		_add_mesh(crate, _mat(HULL, 0.0, 0.5), Vector3(-4.4 + float(i) * 0.95, 0.4, 1.9))
	# Industrial warning light that the embers rise from.
	_add_mesh(_box(Vector3(0.3, 0.3, 0.14)),
			_mat(Color("#FF6A1A"), 0.0, 0.4, 1.0, Color("#FF6A1A"), 4.0), Vector3(4.6, 2.1, -5.92))
	var lamp_light := OmniLight3D.new()
	lamp_light.position = Vector3(4.6, 2.1, -5.5)
	lamp_light.light_color = Color("#FF6A1A")
	lamp_light.light_energy = 1.4
	lamp_light.omni_range = 4.0
	add_child(lamp_light)
	# Practicals: the effects are meant to read against a dark void, so the stage is lit by hard
	# down-lights and one colour strip rather than the sun.
	var key := SpotLight3D.new()
	key.position = Vector3(-1.2, 4.5, 0.6)
	key.rotation = Vector3(deg_to_rad(-74.0), deg_to_rad(8.0), 0.0)
	key.light_color = Color("#E8F0F4")
	key.light_energy = 2.6
	key.spot_range = 16.0
	key.spot_angle = 58.0
	key.shadow_enabled = true
	# The facility preset carries volumetric fog; a strong spot scatters into a milky band across
	# the shot, so the stage lights keep their fog energy low.
	key.light_volumetric_fog_energy = 0.25
	add_child(key)
	var ceiling_fill := OmniLight3D.new()
	ceiling_fill.position = Vector3(0.0, 3.2, 1.2)
	ceiling_fill.light_color = Color("#AFC4CE")
	ceiling_fill.light_energy = 0.9
	ceiling_fill.omni_range = 12.0
	ceiling_fill.light_volumetric_fog_energy = 0.0
	add_child(ceiling_fill)
	var rim := SpotLight3D.new()
	rim.position = Vector3(-4.6, 2.4, -1.2)
	rim.rotation = Vector3(deg_to_rad(-16.0), deg_to_rad(-62.0), 0.0)
	rim.light_color = Color("#4C6BFF")
	rim.light_energy = 2.4
	rim.spot_range = 10.0
	rim.spot_angle = 40.0
	rim.light_volumetric_fog_energy = 0.3
	add_child(rim)
	var fill := OmniLight3D.new()
	fill.position = Vector3(2.6, 2.2, 0.8)
	fill.light_color = Color("#22E0D6")
	fill.light_energy = 1.4
	fill.omni_range = 7.0
	add_child(fill)
	_add_mesh(_box(Vector3(3.2, 0.05, 0.05)),
			_mat(ACID, 0.0, 0.4, 1.0, ACID, 5.0), Vector3(-2.2, 3.2, -5.95))
	# Airship thruster ring over the stage.
	_engine = Node3D.new()
	_engine.name = "Engine"
	_engine.position = Vector3(4.6, 3.9, 0.4)
	add_child(_engine)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.55
	ring_mesh.outer_radius = 0.8
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 12
	_add_mesh(ring_mesh, _mat(GRAPHITE, 0.9, 0.35), Vector3.ZERO, _engine)
	# Bomb prop, standing nose-up on its tail.
	_bomb = BOMB.instantiate()
	_bomb.name = "Bomb"
	_bomb.position = Vector3(0.6, 0.72, -3.4)
	_bomb.rotation = Vector3(-PI * 0.5, 0, 0)
	_bomb.scale = Vector3.ONE * 1.05
	add_child(_bomb)
	_build_ui()


## A dark pedestal with the station's name over it.
func _station(label: String, at: Vector3) -> void:
	_add_mesh(_box(Vector3(0.5, 0.06, 0.5)), _mat(GRAPHITE, 0.2, 0.4), Vector3(at.x, at.y - 0.42, at.z))
	var tag := Label3D.new()
	tag.text = label
	tag.font = FONT
	tag.font_size = 64
	tag.pixel_size = 0.0014
	tag.modulate = Color(ACID.r, ACID.g, ACID.b, 0.7)
	tag.outline_size = 0
	tag.position = at + Vector3(0, 0.45, 0)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = false
	add_child(tag)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(40, 40)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	panel.add_child(box)
	var title := Label.new()
	title.text = "VFX SHOWCASE"
	title.add_theme_color_override("font_color", ACID)
	box.add_child(title)
	var keys := [
		"1  pistol              6  world fields",
		"2  rifle sustained     7  bomb blast",
		"3  impacts by surface  8  airship + freefall",
		"4  sword swings        9  screen effects",
		"5  melee finishers     0  lighting preset",
	]
	for line in keys:
		var label := Label.new()
		label.text = line
		label.add_theme_font_override("font", FONT)
		label.add_theme_font_size_override("font_size", 13)
		box.add_child(label)
	_status = Label.new()
	_status.add_theme_color_override("font_color", Color("#E6E8E3"))
	_status.add_theme_font_override("font", FONT)
	_status.add_theme_font_size_override("font_size", 12)
	layer.add_child(_status)
	_status.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_status.position = Vector2(40, 1000)


func _update_status() -> void:
	if _status == null:
		return
	var live := 0
	for value in spawner.live_counts().values():
		live += int(value)
	_status.text = "FPS %d   effects %d   particles %d" % [
		Engine.get_frames_per_second(), live, spawner.active_particle_count()]


func _attach_weapons() -> void:
	_pistol = PISTOL.instantiate()
	_pistol.name = "Pistol"
	_pistol.position = Vector3(-1.6, 1.3, -0.5)
	add_child(_pistol)
	_pistol.look_at(Vector3(-1.2, 1.45, -5.9), Vector3.UP)
	_pistol.rotate_y(PI)
	_pistol_fx = spawner.attach_weapon(VFX.Weapon.PISTOL, _pistol)
	_rifle = RIFLE.instantiate()
	_rifle.name = "Rifle"
	_rifle.position = Vector3(1.6, 1.34, -0.5)
	add_child(_rifle)
	_rifle.look_at(Vector3(1.2, 1.5, -5.9), Vector3.UP)
	_rifle.rotate_y(PI)
	_rifle_fx = spawner.attach_weapon(VFX.Weapon.RIFLE, _rifle)


func _attach_sword() -> void:
	_sword_pivot = Node3D.new()
	_sword_pivot.name = "SwordPivot"
	_sword_pivot.position = Vector3(-0.35, 1.3, -1.0)
	_sword_pivot.rotation = Vector3(0, 0, -2.1)
	add_child(_sword_pivot)
	_sword = SWORD.instantiate()
	_sword.name = "Sword"
	add_child(_sword)
	_sword.reparent(_sword_pivot, false)
	_sword.position = Vector3.ZERO
	var blade := Node3D.new()
	blade.name = "Blade"
	_sword.add_child(blade)
	_sword_trail = spawner.spawn_sword_trail(blade, 0.2, 0.92)


func _attach_world() -> void:
	_bomb_glow = spawner.attach_bomb_glow(_bomb)
	_bomb_glow.position = Vector3(0, 0.1, 0.1)
	_wash = spawner.attach_airship_wash(_engine)
	_wash.set_intensity(0.0)
	_wash.visible = false
	_freefall = spawner.attach_freefall(camera)
	_freefall.set_active(false)


# --- Effects ----------------------------------------------------------------------------------

func _fire(weapon: VFXWeapon) -> void:
	if weapon == null:
		return
	weapon.fire()
	var muzzle := weapon.muzzle_position()
	var rifle := weapon == _rifle_fx
	var target := Vector3(1.2, 1.5, -5.9) if rifle else Vector3(-1.2, 1.45, -5.9)
	var dir := (target - muzzle).normalized()
	spawner.spawn_tracer(muzzle, muzzle + dir * 7.0, weapon.kind)
	if rifle:
		target += Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.2, 0.35), 0.0)
		spawner.spawn_impact(VFX.Surface.CONCRETE, target, Vector3(0, 0, 1), dir)
	else:
		target += Vector3(_rng.randf_range(-0.18, 0.18), _rng.randf_range(-0.12, 0.18), 0.0)
		spawner.spawn_impact(VFX.Surface.METAL, target, Vector3(0, 0, 1), dir)


func _pistol_burst() -> void:
	_fire(_pistol_fx)


func _rifle_burst(count: int) -> void:
	_burst = count
	_burst_timer = 0.0


func _all_impacts() -> void:
	spawner.spawn_impact(VFX.Surface.METAL, Vector3(3.2, 1.5, -5.8), Vector3(0, 0, 1), Vector3(0, 0, -1))
	spawner.spawn_impact(VFX.Surface.CONCRETE, Vector3(0.6, 2.1, -5.92), Vector3(0, 0, 1), Vector3(0, 0, -1))
	spawner.spawn_impact(VFX.Surface.PUDDLE, Vector3(2.5, 0.02, 0.5), Vector3.UP, Vector3(0, -1, 0))
	spawner.spawn_impact(VFX.Surface.FOLIAGE, Vector3(4.3, 0.9, -2.7), Vector3(0, 0.4, 1).normalized(), Vector3(0, 0, -1))
	spawner.spawn_impact(VFX.Surface.ARMOR, Vector3(-3.1, 1.3, -5.42), Vector3(0, 0, 1), Vector3(0, 0, -1))
	spawner.spawn_impact(VFX.Surface.DIRT, Vector3(-3.8, 0.18, 0.6), Vector3.UP, Vector3(0, -1, 0))


func _sword_swing(duration := 0.28) -> void:
	_swing[&"active"] = true
	_swing[&"t"] = 0.0
	_swing[&"duration"] = duration
	_swing[&"from"] = -2.1
	_swing[&"to"] = 1.4


func _update_swing(delta: float) -> void:
	if _sword_pivot == null:
		return
	if not bool(_swing[&"active"]):
		_sword_pivot.rotation.z = lerp_angle(_sword_pivot.rotation.z, -2.1, 1.0 - exp(-6.0 * delta))
		return
	_swing[&"t"] = float(_swing[&"t"]) + delta
	var t: float = clampf(float(_swing[&"t"]) / float(_swing[&"duration"]), 0.0, 1.0)
	var eased := t * t * (3.0 - 2.0 * t)
	_sword_pivot.rotation.z = lerpf(float(_swing[&"from"]), float(_swing[&"to"]), eased)
	if t >= 1.0:
		_swing[&"active"] = false


func _melee_finishers() -> void:
	var blade_pos := _sword.global_position + _sword.global_basis.y * 0.8
	spawner.spawn_parry(blade_pos, Vector3(0.2, 0.4, 1).normalized(), Vector3(0, 0, -1))
	spawner.spawn_heavy_hit(Vector3(-3.1, 1.25, -5.4), Vector3(0, 0, 1))
	spawner.spawn_ground_slam(Vector3(-0.35, 0.02, 0.4))
	spawner.spawn_dust(Vector3(1.2, 0.02, 1.5), Vector3.UP, 0.9)


func _toggle_world() -> void:
	_ash.set_active(not _ash.active)
	_embers.set_active(not _embers.active)
	_ceiling_dust.set_active(not _ceiling_dust.active)
	_rain.set_active(not _rain.active)
	_spray.set_active(not _spray.active)


func _bomb_moment() -> void:
	if not _bomb.visible:
		return
	_bomb_glow.set_urgency(1.0)
	spawner.spawn_explosion(_bomb.global_position + Vector3(0, 0.4, 0))
	_bomb.visible = false
	get_tree().create_timer(2.8, false).timeout.connect(func() -> void:
		_bomb.visible = true
		_bomb_glow.set_urgency(0.0))


func _airship_moment() -> void:
	_wash.visible = true
	_wash.set_intensity(1.0)
	_freefall.set_active(true)
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void: _freefall.set_speed(v), 0.0, 1.0, 2.4)
	tween.tween_callback(func() -> void:
		_freefall.set_active(false)
		_wash.set_intensity(0.2))


func _screen_moment() -> void:
	screen.damage(0.85, Vector2(1, 0.3))
	screen.set_health_ratio(0.14)
	screen.set_ads(true)
	screen.set_extract(true, 0.4)
	get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		screen.timeslow(0.9, 0.45)
		screen.glitch(0.9, 0.16))
	get_tree().create_timer(3.2, false).timeout.connect(func() -> void:
		screen.set_ads(false)
		screen.set_extract(false)
		screen.set_health_ratio(0.55))
	get_tree().create_timer(4.2, false).timeout.connect(func() -> void:
		screen.set_health_ratio(1.0))


func _cycle_lighting() -> void:
	var presets := ["res://environments/preset_interior_facility.tscn",
			"res://environments/preset_exterior_haze.tscn",
			"res://environments/preset_drop_storm.tscn"]
	_preset_index = (_preset_index + 1) % presets.size()
	var current := get_node_or_null(^"Lighting")
	var next := (load(presets[_preset_index]) as PackedScene).instantiate()
	next.name = "Lighting"
	add_child(next)
	move_child(next, 0)
	if current:
		current.free()


# --- Scripted shots ---------------------------------------------------------------------------

func _apply_shot() -> void:
	_shot_t = 0.0
	if _freeze and _shot.begins_with("muzzle"):
		_burst = 100000
		_burst_timer = 0.0
	# First beat lands at t=0 so a short recording still shows the effect.
	match _shot:
		"muzzle_rifle":
			_rifle_burst(4)
		"muzzle_pistol":
			_pistol_burst()
		"impact":
			_spawn_impact_at(0)
		"sword":
			_sword_swing(0.9)
		"melee":
			_melee_finishers()
		"explosion":
			_bomb_moment()
		"airship":
			_airship_moment()
		"screen":
			_screen_moment()
		"world":
			pass
	match _shot:
		"muzzle_rifle":
			_move_camera(Vector3(0.5, 1.5, 1.6), Vector3(1.45, 1.5, -2.6), 32.0)
		"muzzle_pistol":
			_move_camera(Vector3(0.1, 1.45, 1.5), Vector3(-1.7, 1.38, -2.6), 38.0)
		"impact":
			_move_camera(Vector3(3.6, 1.5, -3.5), Vector3(3.5, 1.28, -5.85), 46.0)
		"sword":
			_move_camera(Vector3(0.15, 1.5, 0.5), Vector3(-0.35, 1.25, -1.35), 44.0)
		"melee":
			_move_camera(Vector3(-1.5, 1.65, 0.9), Vector3(-2.0, 1.0, -3.6), 52.0)
		"world":
			_move_camera(Vector3(0.0, 1.5, 3.2), Vector3(0, 1.05, -2.0), 55.0)
			_ash.set_active(true)
			_embers.set_active(true)
			_ceiling_dust.set_active(true)
			_spray.set_active(true)
		"explosion":
			_move_camera(Vector3(0.6, 1.4, -0.9), Vector3(0.6, 0.95, -3.4), 50.0)
		"airship":
			_move_camera(Vector3(2.6, 1.55, 3.0), Vector3(4.6, 3.1, 0.4), 52.0)
			_airship_moment()
		"screen":
			_move_camera(Vector3(0.0, 1.5, 3.2), Vector3(0, 1.05, -2.0), 55.0)
		"decal":
			_move_camera(Vector3(1.2, 1.35, -3.4), Vector3(1.2, 1.35, -5.9), 34.0)
		"flashtest":
			_move_camera(Vector3(0.0, 1.5, 1.2), Vector3(0.0, 1.5, -5.9), 40.0)
		_:
			pass


func _shot_tick(delta: float) -> void:
	_shot_t += delta
	match _shot:
		"muzzle_rifle":
			if _shot_t >= 0.6:
				_shot_t = 0.0
				_rifle_burst(5)
		"muzzle_pistol":
			if _shot_t >= 0.5:
				_shot_t = 0.0
				_pistol_burst()
		"impact":
			if _freeze or _shot_t >= 0.35:
				_shot_t = 0.0
				_spawn_impact_at(_shot_index)
				_shot_index += 1
		"sword":
			if _shot_t >= 1.15:
				_shot_t = 0.0
				_shot_index += 1
				if _shot_index % 3 == 1:
					_sword_swing(0.9)
				elif _shot_index % 3 == 2:
					_sword_swing(0.28)
				else:
					_sword_swing(0.16)
		"melee":
			if _shot_t >= 1.4:
				_shot_t = 0.0
				_melee_finishers()
		"explosion":
			if _shot_t >= 3.4:
				_shot_t = 0.0
				_bomb_moment()
		"airship":
			if _shot_t >= 3.6:
				_shot_t = 0.0
				_airship_moment()
		"screen":
			if _shot_t >= 5.0:
				_shot_t = 0.0
				_screen_moment()
		"flashtest":
			if _shot_t >= 0.25:
				_shot_t = 0.0
				spawner.spawn_muzzle_flash(VFX.Weapon.RIFLE, Vector3(0, 1.5, -4.0), Vector3(0, 0, -1))
		"decal":
			if _shot_t >= 1.2:
				_shot_t = 0.0
				spawner.spawn_impact(VFX.Surface.METAL, Vector3(1.2, 1.35, -5.9), Vector3(0, 0, 1),
						Vector3(0, 0, -1))


func _spawn_impact_at(index: int) -> void:
	var surfaces := [VFX.Surface.METAL, VFX.Surface.CONCRETE, VFX.Surface.ARMOR,
			VFX.Surface.CONCRETE, VFX.Surface.METAL, VFX.Surface.PUDDLE]
	var surface: VFX.Surface = surfaces[index % surfaces.size()]
	var at := Vector3(3.5, 1.28, -5.72)
	var normal := Vector3(0, 0, 1)
	if surface == VFX.Surface.PUDDLE:
		at = Vector3(2.5, 0.02, 0.5)
		normal = Vector3.UP
	elif surface == VFX.Surface.ARMOR:
		at = Vector3(-3.1, 1.25, -5.42)
	spawner.spawn_impact(surface, at, normal, Vector3(0, 0, -1))


func _move_camera(at: Vector3, look: Vector3, fov: float) -> void:
	camera.global_position = at
	camera.fov = fov
	camera.look_at(look)


# --- Demo timeline ----------------------------------------------------------------------------

func _advance_timeline() -> void:
	var local := fmod(_t, LOOP_LENGTH)
	for i in TIMELINE.size():
		if local >= float(TIMELINE[i][0]) and _beat < i:
			_beat = i
			_enter(TIMELINE[i][1])
	if local < 0.1 and _beat == TIMELINE.size() - 1:
		_beat = -1


## Jumps the demo clock forward to a beat (used by start=<s>).
func _run_to(time: float) -> void:
	_t = time
	var local := fmod(_t, LOOP_LENGTH)
	_beat = -1
	for i in TIMELINE.size():
		if local >= float(TIMELINE[i][0]):
			_beat = i
	if _beat >= 0:
		_enter(TIMELINE[_beat][1])


func _enter(beat: String) -> void:
	match beat:
		"pistol":
			for i in 3:
				get_tree().create_timer(0.3 * i, false).timeout.connect(_pistol_burst)
		"rifle":
			_rifle_burst(26)
		"impacts":
			_all_impacts()
			get_tree().create_timer(0.6, false).timeout.connect(_all_impacts)
		"sword":
			_sword_swing(0.9)
			get_tree().create_timer(1.15, false).timeout.connect(func() -> void: _sword_swing(0.28))
			get_tree().create_timer(1.55, false).timeout.connect(func() -> void: _sword_swing(0.16))
		"melee":
			_melee_finishers()
		"world":
			_ash.set_active(true)
			_embers.set_active(true)
			_ceiling_dust.set_active(true)
			_spray.set_active(true)
			_bomb_glow.set_urgency(0.6)
		"bomb":
			_bomb_moment()
		"airship":
			_airship_moment()
		"screen":
			_screen_moment()
		"end":
			_ash.set_active(false)
			_embers.set_active(false)
			_ceiling_dust.set_active(false)
			_rain.set_active(false)
			_spray.set_active(false)
			_wash.set_intensity(0.0)
			_wash.visible = false


# --- Set helpers ------------------------------------------------------------------------------

func _add_mesh(mesh: Mesh, material: Material, position: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	(parent if parent else self).add_child(instance)
	return instance


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _mat(color: Color, metallic := 0.0, roughness := 0.6, alpha := 1.0,
		emission := Color.BLACK, emission_energy := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.metallic = metallic
	mat.roughness = roughness
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat
