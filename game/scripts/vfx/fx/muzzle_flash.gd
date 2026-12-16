## Muzzle flash: the two-frame punch that has to read before the eye can follow it.
##
## Staged on five cards, each with its own frame count (VFXTiming):
##   Flash   the saturated core, 2 frames. Collapses as it dies so it reads as combustion, not a
##           sticker flicking off.
##   Star    the signal-coloured spike card, holds 3 frames - one past the core - so the shape of
##           the flash is what the player remembers.
##   Cross   a second spike card spun 45 degrees, giving the star depth from the side.
##   Cone    the barrel flame, 4 frames, shrinking back into the muzzle.
##   Smoke   a short wisp that only starts the frame after the light is out.
##   Light   an OmniLight3D pulse held for exactly 2 frames: this is what tints the character, the
##           weapon and the wall behind, and it must be dark again before it reads as a lamp.
##
## The pistol uses an acid star, the rifle a wider orange one; both are one scene with uniforms so
## a new weapon needs no new scene.
class_name VFXMuzzleFlash
extends VFXEffect

## Peak light energy at the muzzle. High enough to paint a wall two metres away.
@export var light_energy := 14.0
## Frames the light is up for. Set from VFXTiming by build_vfx, and what the lighting audit reads to
## class this scene as a transient rather than as a practical.
@export var light_frames := float(VFXTiming.FLASH_LIGHT_FRAMES)
## Set by build_vfx: how far the core collapses at the end of its two frames.
@export var core_collapse := 0.45

var _age_frames := 0.0

@onready var _flash: Node3D = $Flash
@onready var _light: OmniLight3D = $Light
@onready var _smoke: GPUParticles3D = get_node_or_null(^"Smoke") as GPUParticles3D

var _smoke_started := false


func _on_play() -> void:
	_age_frames = 0.0
	# No random spin: the barrel cone is a child of Flash, so rotating the group tips the flame off
	# the barrel axis, and the star cards are billboards that ignore node rotation anyway. Variation
	# comes from the star card's own size instead.
	_flash.scale = Vector3.ONE * randf_range(0.88, 1.15)
	var core := _flash.get_node_or_null(^"FlashCore") as MeshInstance3D
	if core:
		core.visible = true
	var star := _flash.get_node_or_null(^"Star") as MeshInstance3D
	if star:
		star.visible = true
	var cross := _flash.get_node_or_null(^"Cross") as MeshInstance3D
	if cross:
		cross.visible = true
	pulse_light(_light, light_energy, light_frames, 1.6)
	# The wisp waits for the light to be out: a flash with smoke in the same frame reads as a puff,
	# not a gunshot.
	_smoke_started = false
	if _smoke:
		_smoke.emitting = false


func _step(_t: float, delta: float) -> void:
	_age_frames += delta * VFXTiming.REFERENCE_FPS
	_frame_cards()


## Per-frame card staging. Public so the timing test can step fixed frames without a renderer.
func _frame_cards() -> void:
	var core := _flash.get_node_or_null(^"FlashCore") as MeshInstance3D
	if core:
		var alive := _age_frames < float(VFXTiming.FLASH_CORE_FRAMES)
		core.visible = alive
		if alive:
			var fall := 1.0 - _age_frames / float(VFXTiming.FLASH_CORE_FRAMES)
			core.scale = Vector3.ONE * lerpf(core_collapse, 1.0, fall)
	var star := _flash.get_node_or_null(^"Star") as MeshInstance3D
	if star:
		star.visible = _age_frames < float(VFXTiming.FLASH_SPIKES_FRAMES)
	var cross := _flash.get_node_or_null(^"Cross") as MeshInstance3D
	if cross:
		cross.visible = _age_frames < float(VFXTiming.FLASH_SPIKES_FRAMES)
	if _smoke and not _smoke_started \
			and _age_frames >= float(VFXTiming.MUZZLE_SMOKE_DELAY_FRAMES):
		_smoke_started = true
		_smoke.restart()
		_smoke.emitting = true
	var cone := _flash.get_node_or_null(^"Cone") as MeshInstance3D
	if cone:
		var alive_cone := _age_frames < float(VFXTiming.FLASH_CONE_FRAMES)
		cone.visible = alive_cone
		if alive_cone:
			var k := 1.0 - _age_frames / float(VFXTiming.FLASH_CONE_FRAMES)
			cone.scale = Vector3(lerpf(0.4, 1.0, k), lerpf(0.55, 1.0, k), lerpf(0.4, 1.0, k))
