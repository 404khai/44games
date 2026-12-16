## Frame-timing and weather suite: the headless half of the timing proof.
##
## tools/vfx_timing_capture.gd measures the rendered pixels; this measures the staging they come
## from, exactly, by stepping each effect at a fixed 60 fps and asking what was visible on each
## frame. Between the two, "a two-frame flash" stops being a decoration in a document and becomes a
## build failure if it drifts.
##
## Run: godot --headless --path game res://tests/vfx_timing_test.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const FPS := VFXTiming.REFERENCE_FPS

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	_muzzle_timing()
	await _impact_timing()
	await _blast_timing()
	_weather()
	await _weather_effects()


# --- Muzzle flash: 2 frames of light, 3 of shape ------------------------------------------------

func _muzzle_timing() -> void:
	var scene: PackedScene = load("res://scenes/vfx/muzzle_flash_rifle.tscn")
	var fx := scene.instantiate() as VFXMuzzleFlash
	add_child(fx)
	await get_tree().process_frame
	var spawner := VFXSpawner.new()
	add_child(spawner)
	fx.play()
	var core: MeshInstance3D = fx.find_child("FlashCore", true, false)
	var star: MeshInstance3D = fx.find_child("Star", true, false)
	var cone: MeshInstance3D = fx.find_child("Cone", true, false)
	var light: OmniLight3D = fx.find_child("Light", true, false)
	var smoke: GPUParticles3D = fx.find_child("Smoke", true, false)
	var core_frames := 0
	var light_frames := 0
	var smoke_start := -1
	var star_frames := 0
	var cone_frames := 0
	for frame in 8:
		if core and core.visible:
			core_frames += 1
		if light and light.visible and light.light_energy > 0.01:
			light_frames += 1
		if star and star.visible:
			star_frames += 1
		if cone and cone.visible:
			cone_frames += 1
		if smoke and smoke.emitting and smoke_start < 0:
			smoke_start = frame
		_advance(fx)
	_check(core_frames == VFXTiming.FLASH_CORE_FRAMES,
			"muzzle core visible %d frames (want %d)" % [core_frames, VFXTiming.FLASH_CORE_FRAMES])
	_check(light_frames == VFXTiming.FLASH_LIGHT_FRAMES,
			"muzzle light lit %d frames (want %d)" % [light_frames, VFXTiming.FLASH_LIGHT_FRAMES])
	_check(star_frames == VFXTiming.FLASH_SPIKES_FRAMES,
			"muzzle star holds %d frames (want %d)" % [star_frames, VFXTiming.FLASH_SPIKES_FRAMES])
	_check(cone_frames == VFXTiming.FLASH_CONE_FRAMES,
			"barrel cone %d frames (want %d)" % [cone_frames, VFXTiming.FLASH_CONE_FRAMES])
	_check(smoke_start == VFXTiming.MUZZLE_SMOKE_DELAY_FRAMES,
			"smoke starts on frame %d (want %d)" % [smoke_start, VFXTiming.MUZZLE_SMOKE_DELAY_FRAMES])
	_check(VFXTiming.FLASH_LIGHT_FRAMES == 2 and VFXTiming.FLASH_CORE_FRAMES == 2,
			"the documented flash is two frames, not twelve")
	fx.queue_free()
	spawner.queue_free()
	await get_tree().process_frame


func _impact_timing() -> void:
	var scene: PackedScene = load("res://scenes/vfx/impact_metal.tscn")
	var fx := scene.instantiate() as VFXImpact
	add_child(fx)
	await get_tree().process_frame
	fx.play()
	var flash: MeshInstance3D = fx.find_child("Flash", true, false)
	var light: OmniLight3D = fx.find_child("Light", true, false)
	var flash_frames := 0
	var light_frames := 0
	for frame in 8:
		if flash and flash.visible:
			flash_frames += 1
		if light and light.visible and light.light_energy > 0.01:
			light_frames += 1
		_advance(fx)
	_check(flash_frames == VFXTiming.IMPACT_FLASH_FRAMES,
			"impact flash %d frame(s) (want %d)" % [flash_frames, VFXTiming.IMPACT_FLASH_FRAMES])
	_check(light_frames >= 1 and light_frames <= 3,
			"impact light %d frames (want 1-3)" % light_frames)
	fx.queue_free()
	await get_tree().process_frame


func _blast_timing() -> void:
	var scene: PackedScene = load("res://scenes/vfx/explosion.tscn")
	var fx := scene.instantiate() as VFXExplosion
	add_child(fx)
	await get_tree().process_frame
	fx.play()
	var light: OmniLight3D = fx.find_child("Light", true, false)
	var ring: MeshInstance3D = fx.find_child("Ring", true, false)
	var core: MeshInstance3D = fx.find_child("Core", true, false)
	var full_light_frames := 0
	var core_frames := 0
	var ring_frames := 0
	var peak: float = light.light_energy
	for frame in 24:
		if light.light_energy >= peak * 0.95:
			full_light_frames += 1
		if core and core.visible:
			core_frames += 1
		if ring and ring.visible:
			ring_frames += 1
		_advance(fx)
	_check(full_light_frames == VFXTiming.BLAST_FLASH_FRAMES,
			"blast holds full light %d frames (want %d)" % [full_light_frames,
					VFXTiming.BLAST_FLASH_FRAMES])
	_check(core_frames == VFXTiming.BLAST_CORE_FRAMES,
			"fireball core %d frames (want %d)" % [core_frames, VFXTiming.BLAST_CORE_FRAMES])
	_check(absi(ring_frames - VFXTiming.BLAST_RING_FRAMES) <= 1,
			"shockwave ring %d frames (want %d)" % [ring_frames, VFXTiming.BLAST_RING_FRAMES])
	_check(ring_frames > core_frames, "the shockwave outlives the fireball")
	fx.queue_free()
	await get_tree().process_frame


# --- Weather ------------------------------------------------------------------------------------

func _weather() -> void:
	var interior: Environment = load("res://environments/env_interior_facility.tres")
	var storm: Environment = load("res://environments/env_drop_storm.tres")
	var haze: Environment = load("res://environments/env_exterior_haze.tres")
	VFXAtmosphere.sample(interior)
	var interior_density := VFXAtmosphere.density
	var interior_wet := VFXAtmosphere.wetness
	VFXAtmosphere.sample(storm)
	var storm_density := VFXAtmosphere.density
	var storm_wet := VFXAtmosphere.wetness
	VFXAtmosphere.sample(haze)
	var haze_density := VFXAtmosphere.density
	_check(interior_density > 0.05 and interior_density < 0.3,
			"interior fog reads light (%.2f)" % interior_density)
	_check(storm_density > 0.85, "storm fog reads heavy (%.2f)" % storm_density)
	_check(haze_density < storm_density, "exterior haze is thinner than the storm")
	_check(interior_wet < 0.05, "a dry interior is not wet (%.2f)" % interior_wet)
	_check(storm_wet > 0.9, "the storm is wet (%.2f)" % storm_wet)
	VFXAtmosphere.sample(storm)
	var wet_scale := VFXAtmosphere.spark_life_scale()
	VFXAtmosphere.sample(interior)
	var dry_scale := VFXAtmosphere.spark_life_scale()
	_check(wet_scale < dry_scale, "sparks die faster in the rain (%.2f < %.2f)" % [
			wet_scale, dry_scale])
	_check(is_equal_approx(dry_scale, 1.0), "a dry world keeps the full spark lifetime")


## The lifetime cut has to reach the actual particle systems, not just the atmosphere object.
func _weather_effects() -> void:
	var scene: PackedScene = load("res://scenes/vfx/impact_metal.tscn")
	var sparkless: Array[float] = []
	for wet in [0.0, 1.0]:
		VFXAtmosphere.set_wetness(wet)
		var fx := scene.instantiate() as VFXEffect
		add_child(fx)
		await get_tree().process_frame
		var sparks: GPUParticles3D = fx.find_child("SparkStreaks", true, false)
		var base := sparks.lifetime
		fx.play()
		sparkless.append(sparks.lifetime)
		_check(sparks.lifetime <= base, "spark lifetime never grows in the rain")
		fx.queue_free()
		await get_tree().process_frame
	VFXAtmosphere.set_wetness(-1.0)
	_check(sparkless[1] < sparkless[0] * 0.75,
			"wet spark lifetime %.3f is well under dry %.3f" % [sparkless[1], sparkless[0]])
	VFXAtmosphere.sample(null)


# --- Helpers ------------------------------------------------------------------------------------

## Steps an effect by exactly one reference frame, the way a 60 fps capture would.
func _advance(fx: VFXEffect) -> void:
	fx._process(1.0 / float(FPS))


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("  pass  %s" % label)
	else:
		print("  FAIL  %s" % label)
		failures.append(label)


func _report() -> void:
	if failures.is_empty():
		print("VFX TIMING TEST GREEN (%d checks)" % checks)
	else:
		print("VFX TIMING TEST FAIL (%d checks, %d failed)" % [checks, failures.size()])
		for failure in failures:
			print("  - %s" % failure)
	get_tree().quit(1 if not failures.is_empty() else 0)
