## The bomb blast, staged as one event on one frame clock.
##
## The reference breakdown (docs/vfx-references: detonation F0-F3, expansion F3-F20, dissipation
## F20+) becomes concrete here, in frames at 60 fps:
##
##   F0-F1   Flash. A clipped white core card, an OmniLight at peak. Two frames, no more.
##   F1-F10  Fireball. The core card swells and cools white -> orange -> soot as it dissolves into
##           the smoke; the light decays but stays up for ~10 frames, because a blast genuinely
##           lights a room for a sixth of a second, unlike a muzzle flash.
##   F0-F12  Shockwave. Two rings accelerate out, thinning as they go; the ground ring at a lower
##           pressure than the air one so the blast has a direction.
##   F0-F6   Lit smoke. The first puff comes out already glowing, then goes cold: that is what ties
##           the fireball to the column instead of leaving two unrelated effects.
##   F0-F150 The column itself, rising and drifting, which is the part the player remembers.
##
## Debris, embers and shards are GPU particles with their own bodies (fx_debris_body /
## fx_spark_body), so they arc and tumble instead of trucking in a straight line.
class_name VFXExplosion
extends VFXEffect

@export var flash_energy := 26.0
## How many reference frames the light is up for, declared so the lighting audit can class this scene
## (it is a lamp-shaped light, ten frames, not a two-frame flash). Set from VFXTiming by build_vfx.
@export var light_frames := float(VFXTiming.BLAST_LIGHT_FRAMES)
@export var core_size := 1.6
@export var ring_reach := 26.0
@export var secondary_reach := 16.0

var _age_frames := 0.0

@onready var _light: OmniLight3D = $Light
@onready var _core: MeshInstance3D = $Core
@onready var _ring: MeshInstance3D = $Ring
@onready var _ring2: MeshInstance3D = $Ring2


func _on_play() -> void:
	_age_frames = 0.0
	_light.visible = true
	_light.light_color = Color("#FFE9C4")
	_light.light_energy = flash_energy * VFXAtmosphere.light_gain()
	_core.visible = true
	_core.scale = Vector3.ONE * core_size * 0.35
	_ring.visible = true
	_ring2.visible = true
	_set_ring(_ring, 0.06, 0.02)
	_set_ring(_ring2, 0.03, 0.015)
	_set_smoke_lit(1.0)


func _step(_t: float, delta: float) -> void:
	_age_frames += delta * VFXTiming.REFERENCE_FPS
	var flash_frames := float(VFXTiming.BLAST_FLASH_FRAMES)
	# Light: full for the flash frames, then a short hot decay so the room stays warm a beat.
	if _age_frames < flash_frames:
		_light.light_energy = flash_energy * VFXAtmosphere.light_gain()
	else:
		# +1 so the first frame after the flash is already below peak: the pulse is exactly
		# BLAST_FLASH_FRAMES long, not one frame longer.
		var decay := maxf(float(light_frames) - flash_frames + 1.0, 1.0)
		var k := clampf(1.0 - (_age_frames - flash_frames + 1.0) / decay, 0.0, 1.0)
		_light.light_energy = flash_energy * VFXAtmosphere.light_gain() * pow(k, 2.4)
		_light.light_color = Color("#FFD9A8").lerp(Color("#FF7A2A"), 1.0 - k)
		_light.visible = k > 0.0
	# Fireball: swell and cool through the first ten frames.
	if _core:
		var core_frames := float(VFXTiming.BLAST_CORE_FRAMES)
		var c := clampf(_age_frames / core_frames, 0.0, 1.0)
		_core.visible = c < 1.0
		_core.scale = Vector3.ONE * core_size * (0.35 + 1.5 * sqrt(c))
		var mat := _core.material_override as ShaderMaterial
		if mat:
			mat.set_shader_parameter("intensity", 7.5 * (1.0 - c) * (1.0 - c) + 0.4)
			mat.set_shader_parameter("tint", Color("#FFF3DA").lerp(Color("#FF6A1A"), c))
			mat.set_shader_parameter("hot", 1.0 - c)
	# Shockwave: both fronts accelerate out and thin to nothing by the ring frame count.
	var ring_frames := float(VFXTiming.BLAST_RING_FRAMES)
	var r := clampf(_age_frames / ring_frames, 0.0, 1.0)
	if _ring:
		_ring.visible = r < 1.0
		var grow := sqrt(r)
		_ring.scale = Vector3.ONE * (0.6 + grow * ring_reach)
		_set_ring(_ring, 0.10 + grow * 0.75, maxf(0.004, 0.075 * (1.0 - r)))
	if _ring2:
		var r2 := clampf((_age_frames - 1.0) / (ring_frames * 0.85), 0.0, 1.0)
		_ring2.visible = r2 < 1.0
		_ring2.scale = Vector3.ONE * (0.3 + sqrt(r2) * secondary_reach)
		_set_ring(_ring2, 0.05 + sqrt(r2) * 0.6, maxf(0.003, 0.05 * (1.0 - r2)))
	# The smoke comes out lit by the fireball and cools over the first six frames.
	_set_smoke_lit(clampf(1.0 - _age_frames / 6.0, 0.0, 1.0))


func _set_smoke_lit(value: float) -> void:
	for node in find_children("*", "GPUParticles3D", true, false):
		var mat := (node as GeometryInstance3D).material_override as ShaderMaterial
		if mat and mat.shader and mat.shader.resource_path.contains("fx_soft"):
			mat.set_shader_parameter("lit", value)


func _set_ring(node: MeshInstance3D, radius: float, thickness: float) -> void:
	var mat := node.material_override as ShaderMaterial
	if mat:
		mat.set_shader_parameter("radius", radius)
		mat.set_shader_parameter("thickness", thickness)
