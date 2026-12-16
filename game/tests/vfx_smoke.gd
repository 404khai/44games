## VFX smoke suite: loads every shader, scene and script in the VFX folders, instantiates every
## effect scene, plays it, and drives the whole spawner API (impacts by surface, tracers, shells,
## sword trail, ambient fields, big moments, screen overlays). Fails on any error/warning or failed
## check.
## Run: tests/run_vfx_tests.sh
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const DIRS := ["res://scenes/vfx", "res://scripts/vfx", "res://assets/vfx/shaders"]
const SCENE_DIR := "res://scenes/vfx"

## Particle amounts the budget in reports/CAPY-56.md promises; a scene drifting above its ceiling
## fails the suite so the measured numbers stay honest.
const PARTICLE_BUDGET := {
	"muzzle_flash_pistol": 14,
	"muzzle_flash_rifle": 21,
	"tracer_pistol": 0,
	"tracer_rifle": 0,
	"impact_metal": 33,
	"impact_concrete": 29,
	"impact_glass": 21,
	"impact_flesh": 21,
	"impact_puddle": 21,
	"impact_foliage": 18,
	"impact_armor": 28,
	"impact_dirt": 21,
	"parry_sparks": 32,
	"tendril_discharge": 38,
	"heavy_hit": 22,
	"sword_whiff": 5,
	"whiff": 5,
	"ground_slam": 34,
	"dust_puff": 12,
	"water_splash": 24,
	"explosion": 192,
	"weapon_fx": 18,
	"ambient_motes": 96,
	"ambient_ash": 72,
	"ambient_embers": 28,
	"ambient_ceiling_dust": 42,
	"ambient_rain": 600,
	"ambient_spray": 240,
	"airship_wash": 124,
	"freefall": 170,
}

## Pool keys that are not the scene's file name. Everything else maps 1:1, and a key missing from
## PARTICLE_BUDGET used to collapse to zero and quietly shrink the worst case by ~700 particles.
const POOL_SCENE := {
	&"muzzle_pistol": "muzzle_flash_pistol",
	&"muzzle_rifle": "muzzle_flash_rifle",
	&"parry": "parry_sparks",
	&"dust": "dust_puff",
	&"splash": "water_splash",
	&"whiff": "sword_whiff",
	&"tracer_rifle": "",
	&"tracer_pistol": "",
	&"shell": "",
	&"decal": "",
	&"decal_glass": "",
}

## Per-scene particles for effects whose pool key differs from their scene name, so the totals below
## cannot silently miss one.
const EXTRA_PARTICLES := {
	"tendril_discharge": 38,
}

## The whole library's worst case, in particles: every pooled effect at its pool cap at once. The
## documented simultaneous capacity in reports/CAPY-56.md is derived from this number, so a scene that
## grows its counts has to re-argue the budget rather than quietly raise the ceiling.
const TOTAL_BUDGET := 4000

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	for path in _files(DIRS, ["gd", "gdshader", "tres", "tscn"]):
		_check(load(path) != null, "load " + path)
	for path in _files([SCENE_DIR], ["tscn"]):
		await _play_scene(path)
	await _budget_suite()
	await _spawner_suite()
	await _screen_suite()
	await _trail_suite()


func _play_scene(path: String) -> void:
	var before := capture.snapshot()
	var packed: PackedScene = load(path)
	_check(packed != null, "load scene " + path)
	if packed == null:
		return
	var node := packed.instantiate()
	add_child(node)
	var effect := node as VFXEffect
	if effect:
		effect.play()
	for i in 6:
		await get_tree().process_frame
	node.queue_free()
	await get_tree().process_frame
	_check(capture.snapshot() == before, "scene plays clean: %s" % path)
	_check_scene_particle_budget(path, packed)
	print("  scene ok  %s" % path)


func _check_scene_particle_budget(path: String, packed: PackedScene) -> void:
	var name := path.get_file().get_basename()
	if not PARTICLE_BUDGET.has(name):
		return
	var node := packed.instantiate()
	var total := 0
	for p in node.find_children("*", "GPUParticles3D", true, false):
		total += (p as GPUParticles3D).amount
	node.free()
	_check(total <= int(PARTICLE_BUDGET[name]),
			"%s particles %d <= %d" % [name, total, int(PARTICLE_BUDGET[name])])


## The library's worst case: every pooled effect alive at its pool cap at once. This is the number
## reports/CAPY-56.md turns into "how many effects can be on screen at 60 fps".
func _budget_suite() -> void:
	var total := 0
	var per_effect := {}
	for name in VFXSpawner.POOL_LIMIT:
		var count := int(VFXSpawner.POOL_LIMIT[name])
		var scene_key: String = POOL_SCENE.get(name, String(name))
		var particles := int(PARTICLE_BUDGET.get(scene_key, EXTRA_PARTICLES.get(scene_key, 0)))
		if particles > 0:
			per_effect[name] = count * particles
			total += count * particles
	# Every pooled effect must be accounted for: a pool key with no particle count is a hole in the
	# budget, not a free effect.
	for name in VFXSpawner.POOL_LIMIT:
		var scene_key: String = POOL_SCENE.get(name, String(name))
		if scene_key.is_empty():
			continue
		_check(PARTICLE_BUDGET.has(scene_key) or EXTRA_PARTICLES.has(scene_key),
				"pool %s has a particle count" % name)
	_check(total <= TOTAL_BUDGET, "worst-case particles %d <= %d" % [total, TOTAL_BUDGET])
	var worst_name := &""
	var worst := 0
	for name in per_effect:
		if int(per_effect[name]) > worst:
			worst = int(per_effect[name])
			worst_name = name
	_check(not worst_name.is_empty(), "worst single effect %s at %d particles" % [worst_name, worst])
	# Every surface the game can hit has a scene and a decal decision.
	for surface in VFX.Surface.values():
		_check(VFXSpawner.IMPACT_SCENES.has(surface),
				"surface %d has an impact scene" % surface)
		_check(VFX.SURFACE_DEBRIS.has(surface), "surface %d has a debris colour" % surface)


func _spawner_suite() -> void:
	var spawner := VFXSpawner.new()
	add_child(spawner)
	await get_tree().process_frame
	_check(VFXSpawner.instance == spawner, "spawner registers itself")
	_check(spawner.get_screen() != null, "screen layer present")

	# Every surface throws its own impact plus a decal where the style guide wants one.
	for surface in [VFX.Surface.METAL, VFX.Surface.CONCRETE, VFX.Surface.GLASS,
			VFX.Surface.FLESH, VFX.Surface.PUDDLE, VFX.Surface.FOLIAGE, VFX.Surface.ARMOR,
			VFX.Surface.DIRT]:
		spawner.spawn_impact(surface, Vector3(0, 1, 0), Vector3.UP, Vector3(0, -1, 0))
	await _frames(4)
	var counts := spawner.live_counts()
	_check(counts.size() >= 8, "impacts live by surface: %s" % counts)
	_check(spawner.active_particle_count() > 0, "impact particles are emitting")

	# Weapons.
	spawner.spawn_muzzle_flash(VFX.Weapon.PISTOL, Vector3(0, 1.5, 0), Vector3.FORWARD)
	spawner.spawn_muzzle_flash(VFX.Weapon.RIFLE, Vector3(0, 1.5, 0), Vector3.FORWARD)
	spawner.spawn_shell(Vector3(0, 1.5, 0), Vector3.FORWARD, Vector3.RIGHT, VFX.Weapon.RIFLE)
	spawner.spawn_tracer(Vector3.ZERO, Vector3(0, 0, 20), VFX.Weapon.RIFLE)
	spawner.spawn_tracer(Vector3.ZERO, Vector3(0, 0, 12), VFX.Weapon.PISTOL)
	var weapon := Node3D.new()
	add_child(weapon)
	var muzzle := Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0, -0.4)
	weapon.add_child(muzzle)
	var bundle := spawner.attach_weapon(VFX.Weapon.RIFLE, weapon)
	_check(bundle != null, "weapon bundle attaches to a Muzzle marker")
	for i in 8:
		bundle.fire()
	await _frames(6)
	_check((spawner.live_counts().get(&"muzzle_rifle", 0) as int) > 0, "rifle flash pooled and live")
	_check((spawner.live_counts().get(&"shell", 0) as int) > 0, "shell casings pooled and live")

	# Sword and melee.
	spawner.spawn_parry(Vector3(1, 1, 1), Vector3.UP)
	spawner.spawn_heavy_hit(Vector3(1, 1, 1), Vector3.FORWARD)
	spawner.spawn_ground_slam(Vector3.ZERO)
	spawner.spawn_dust(Vector3(1, 0, 1), Vector3.UP, 0.4)
	spawner.spawn_water_splash(Vector3(1, 0, 1))
	spawner.spawn_explosion(Vector3(0, 0, 4))
	await _frames(6)
	_check(spawner.live_counts().has(&"explosion"), "explosion live")

	# Ambient fields and attachments.
	var camera := Camera3D.new()
	add_child(camera)
	spawner.set_camera(camera)
	for kind in [VFX.Ambient.FOG_MOTES, VFX.Ambient.ASH, VFX.Ambient.EMBERS,
			VFX.Ambient.CEILING_DUST, VFX.Ambient.RAIN, VFX.Ambient.SPRAY]:
		var field := spawner.spawn_ambient(kind, camera)
		_check(field != null, "ambient field spawns: %d" % kind)
	var wash := spawner.attach_airship_wash(weapon)
	_check(wash != null, "airship wash attaches")
	var fall := spawner.attach_freefall(camera)
	fall.set_active(true)
	fall.set_speed(0.8)
	var glow := spawner.attach_bomb_glow(weapon)
	glow.set_urgency(0.5)
	await _frames(4)

	# Pool ceiling holds: 40 impacts in a frame must not exceed the cap.
	for i in 40:
		spawner.spawn_impact(VFX.Surface.METAL, Vector3(i * 0.1, 1, 0), Vector3.UP)
	await _frames(2)
	var metal_live: int = spawner.live_counts().get(&"impact_metal", 0)
	_check(metal_live <= 14, "impact pool caps at 14 (%d)" % metal_live)

	# Everything recycles so a level can clear its effects.
	spawner.clear()
	await _frames(2)
	_check(spawner.live_counts().is_empty(), "clear() recycles every pooled effect: %s"
			% spawner.live_counts())


func _screen_suite() -> void:
	var screen := (load("res://scenes/vfx/screen_fx.tscn") as PackedScene).instantiate() as VFXScreen
	add_child(screen)
	await get_tree().process_frame
	screen.damage(0.8, Vector2(1, 0))
	screen.set_health_ratio(0.15)
	screen.set_ads(true)
	screen.timeslow(0.9, 0.4)
	screen.glitch(0.8, 0.2)
	screen.set_extract(true, 0.6)
	await _frames(6)
	_check(screen.get_node(^"Damage").visible, "damage vignette shows on hit")
	_check(screen.get_node(^"LowHealth").visible, "low-health pulse shows below 50%")
	_check(screen.get_node(^"Ads").visible, "ADS lens shows while aiming")
	_check(screen.get_node(^"Timeslow").visible, "takedown smear shows")
	_check(screen.get_node(^"Extract").visible, "extract wash shows")
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = Vector3(0, 0, 5)
	var dir := screen.dir_from_world(Vector3(2, -1, 0), camera)
	_check(dir.x > 0.0 and dir.y > 0.0, "hit direction maps to screen (%s)" % dir)
	screen.set_ads(false)
	screen.set_extract(false)
	screen.set_health_ratio(1.0)
	await get_tree().create_timer(0.8, false).timeout
	screen.reset()
	await _frames(2)
	_check(not screen.get_node(^"Damage").visible, "damage vignette decays away")


func _trail_suite() -> void:
	var spawner := VFXSpawner.new()
	add_child(spawner)
	await get_tree().process_frame
	var blade := Node3D.new()
	add_child(blade)
	var trail := spawner.spawn_sword_trail(blade)
	_check(trail != null, "sword trail attaches to a blade node")
	# Slow swing: off-axis so the blade tip actually moves (a twist about the blade's own axis
	# would leave the sampled tip stationary).
	for i in 12:
		blade.rotation.x = sin(float(i) * 0.15) * 0.4
		await get_tree().physics_frame
	var slow_strength := trail.swing_strength()
	# Fast swing: much stronger and the ribbon widens.
	for i in 40:
		blade.rotation.x = float(i) * 0.5
		await get_tree().physics_frame
	var fast_strength := trail.swing_strength()
	_check(fast_strength > slow_strength + 0.2,
			"trail deepens with swing speed (slow %.2f -> fast %.2f)" % [slow_strength, fast_strength])
	var ribbon := trail.get_child(0) as MeshInstance3D
	_check(ribbon != null and ribbon.mesh.get_surface_count() > 0, "trail builds ribbon geometry")
	spawner.queue_free()
	blade.queue_free()
	await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("  pass  %s" % label)
	else:
		failures.append(label)
		print("  FAIL  %s" % label)


func _files(dirs: Array, extensions: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for dir_path in dirs:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var name := dir.get_next()
		while name != "":
			if not dir.current_is_dir():
				var ext := name.get_extension()
				if extensions.has(ext) and not name.ends_with(".uid"):
					out.append(dir_path.path_join(name))
			name = dir.get_next()
		dir.list_dir_end()
	out.sort()
	return out


func _report() -> void:
	if failures.is_empty():
		print("VFX SMOKE PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		print("VFX SMOKE FAIL (%d checks, %d failed)" % [checks, failures.size()])
		for f in failures:
			print("  - %s" % f)
		get_tree().quit(1)
