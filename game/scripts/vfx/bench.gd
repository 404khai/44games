## Particle-budget bench. Runs a real 1920x1080 window (not headless), disables vsync, and measures
## frame times for the four loads in reports/CAPY-56.md: idle, combat, world fields and worst case.
## Prints average / p95 frame time, FPS and the particle count in flight for each phase.
##
## Run: game/tools/run_vfx_bench.sh      (logs to reports/../renders — copy the numbers into the report)
## Godot --path game --resolution 1920x1080 res://scenes/vfx/bench.tscn -- seconds=6
extends Node3D

const SECONDS_PER_PHASE := 8.0

var spawner: VFXSpawner
var camera: Camera3D
var _rifle_fx: VFXWeapon
var _ambient: Array[VFXAmbient] = []
var _phase := 0
var _spawn_t := 0.0
var _results: Array[String] = []
var _target := Vector3(1.0, 1.4, -5.9)
var _muzzle := Vector3(1.2, 1.35, -0.5)


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var env := (load("res://environments/preset_interior_facility.tscn") as PackedScene).instantiate()
	add_child(env)
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.5, 2.4)
	camera.fov = 55.0
	add_child(camera)
	camera.look_at(Vector3(0.8, 1.2, -4.0))
	camera.make_current()
	var light := OmniLight3D.new()
	light.position = Vector3(0, 3.2, 1.5)
	light.light_energy = 3.0
	light.omni_range = 12.0
	add_child(light)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(20, 16)
	var floor_instance := MeshInstance3D.new()
	floor_instance.mesh = floor_mesh
	add_child(floor_instance)
	var wall := BoxMesh.new()
	wall.size = Vector3(10, 4.0, 0.2)
	var wall_instance := MeshInstance3D.new()
	wall_instance.mesh = wall
	wall_instance.position = Vector3(0, 2.0, -6.0)
	add_child(wall_instance)
	spawner = VFXSpawner.new()
	add_child(spawner)
	spawner.set_camera(camera)
	var rifle := Node3D.new()
	rifle.position = _muzzle
	add_child(rifle)
	var muzzle := Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0, -0.6)
	rifle.add_child(muzzle)
	_rifle_fx = spawner.attach_weapon(VFX.Weapon.RIFLE, rifle)
	await _warmup()
	_run()


func _warmup() -> void:
	for i in 90:
		_rifle_fx.fire()
		await get_tree().process_frame
	spawner.clear()
	for i in 30:
		await get_tree().process_frame


func _run() -> void:
	var phases := ["idle", "combat", "world", "worst case"]
	for i in phases.size():
		_phase = i
		_setup_phase(phases[i])
		var samples: Array[float] = []
		var particles := 0
		var last := Time.get_ticks_usec()
		for frame in int(SECONDS_PER_PHASE * 60.0):
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			samples.append(float(now - last) / 1000.0)
			last = now
			_tick(1.0 / 60.0)
			particles = maxi(particles, spawner.active_particle_count())
		samples.sort()
		var total := 0.0
		for s in samples:
			total += s
		var avg := total / maxf(samples.size(), 1.0)
		var p95 := samples[int(samples.size() * 0.95)] if not samples.is_empty() else 0.0
		var line := "%-10s  avg %6.2f ms (%5.1f fps)   p95 %6.2f ms   particles %5d   effects %3d" % [
			phases[i], avg, 1000.0 / maxf(avg, 0.001), p95, particles,
			spawner.live_counts().size()]
		_results.append(line)
		print(line)
		_teardown_phase()
	print("VFX BENCH DONE")
	get_tree().quit()


func _setup_phase(name: String) -> void:
	match name:
		"combat":
			pass
		"world":
			for kind in [VFX.Ambient.FOG_MOTES, VFX.Ambient.ASH, VFX.Ambient.EMBERS,
					VFX.Ambient.CEILING_DUST, VFX.Ambient.SPRAY]:
				_ambient.append(spawner.spawn_ambient(kind, camera))
		"worst case":
			for kind in [VFX.Ambient.FOG_MOTES, VFX.Ambient.ASH, VFX.Ambient.EMBERS,
					VFX.Ambient.CEILING_DUST, VFX.Ambient.SPRAY]:
				_ambient.append(spawner.spawn_ambient(kind, camera))
			spawner.spawn_explosion(Vector3(0.5, 0.4, -3.4))
			spawner.get_screen().damage(0.7, Vector2(0.6, 0.2))
			spawner.get_screen().set_health_ratio(0.2)
			spawner.get_screen().set_ads(true)
			spawner.get_screen().timeslow(0.7, 6.0)


func _tick(delta: float) -> void:
	_spawn_t += delta
	match _phase:
		1, 3:
			if _spawn_t >= 1.0 / 14.0:
				_spawn_t = 0.0
				_rifle_fx.fire()
				spawner.spawn_tracer(_muzzle, _target + Vector3(randf_range(-0.4, 0.4), randf_range(-0.2, 0.3), 0), VFX.Weapon.RIFLE)
				spawner.spawn_impact(VFX.Surface.CONCRETE, _target + Vector3(randf_range(-0.4, 0.4), randf_range(-0.2, 0.3), 0),
						Vector3(0, 0, 1), Vector3(0, 0, -1))


func _teardown_phase() -> void:
	for field in _ambient:
		field.set_active(false)
		field.queue_free()
	_ambient.clear()
	spawner.clear()
