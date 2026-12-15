## Screen-space effects. One CanvasLayer at layer 5: above the 3D viewport and the HUD, below the
## pause menu (layer 10), so damage and state washes compose with the HUD instead of fighting it.
##
##	var screen := spawner.get_screen()
##	screen.damage(0.5, screen.dir_from_world(hit_point, camera))
##	screen.set_health_ratio(0.22)
##	screen.set_ads(true)
##	screen.timeslow(0.8, 0.5)
class_name VFXScreen
extends CanvasLayer

@export var damage_decay := 2.4
@export var flash_decay := 9.0

var _damage := 0.0
var _flash := 0.0
var _flash_dir := Vector2(0.0, -1.0)
var _health_ratio := 1.0
var _ads_target := 0.0
var _ads := 0.0
var _slow_target := 0.0
var _slow := 0.0
var _glitch := 0.0
var _glitch_decay := 4.0
var _extract_target := 0.0
var _extract := 0.0
var _extract_progress := 0.0

@onready var _damage_rect: ColorRect = $Damage
@onready var _ads_rect: ColorRect = $Ads
@onready var _slow_rect: ColorRect = $Timeslow
@onready var _glitch_rect: ColorRect = $Glitch
@onready var _health_rect: ColorRect = $LowHealth
@onready var _extract_rect: ColorRect = $Extract
## Each screen-reading overlay gets its own copy of the frame so it stacks on the ones below it.
## The copies are off (no cost) unless their overlay is showing.
@onready var _copy_ads: BackBufferCopy = $CopyAds
@onready var _copy_slow: BackBufferCopy = $CopySlow
@onready var _copy_glitch: BackBufferCopy = $CopyGlitch


func _process(delta: float) -> void:
	_damage = maxf(_damage - damage_decay * delta, 0.0)
	_flash = maxf(_flash - flash_decay * delta, 0.0)
	_glitch = maxf(_glitch - _glitch_decay * delta, 0.0)
	_ads = move_toward(_ads, _ads_target, delta * 3.5)
	_slow = move_toward(_slow, _slow_target, delta * 2.0)
	_extract = move_toward(_extract, _extract_target, delta * 1.6)
	_glitch_rect.visible = _glitch > 0.001
	var dmat := _damage_rect.material as ShaderMaterial
	dmat.set_shader_parameter("amount", _damage)
	dmat.set_shader_parameter("flash", _flash)
	dmat.set_shader_parameter("dir", _flash_dir)
	_damage_rect.visible = _damage > 0.001 or _flash > 0.001
	var amat := _ads_rect.material as ShaderMaterial
	amat.set_shader_parameter("amount", _ads)
	_ads_rect.visible = _ads > 0.001
	_copy_ads.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if _ads > 0.001 else BackBufferCopy.COPY_MODE_DISABLED
	var smat := _slow_rect.material as ShaderMaterial
	smat.set_shader_parameter("strength", _slow)
	_slow_rect.visible = _slow > 0.001
	_copy_slow.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if _slow > 0.001 else BackBufferCopy.COPY_MODE_DISABLED
	var gmat := _glitch_rect.material as ShaderMaterial
	gmat.set_shader_parameter("strength", _glitch)
	_copy_glitch.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if _glitch > 0.001 else BackBufferCopy.COPY_MODE_DISABLED
	var hmat := _health_rect.material as ShaderMaterial
	var severity := clampf(inverse_lerp(0.5, 0.08, _health_ratio), 0.0, 1.0)
	hmat.set_shader_parameter("severity", severity)
	_health_rect.visible = severity > 0.001
	var emat := _extract_rect.material as ShaderMaterial
	emat.set_shader_parameter("amount", _extract)
	emat.set_shader_parameter("progress", _extract_progress)
	_extract_rect.visible = _extract > 0.001


## A hit landed: `amount` 0-1 grows the edge vignette, and the flash appears in the direction the
## shot came from.
func damage(amount: float, screen_dir: Vector2 = Vector2(0, -1)) -> void:
	_damage = clampf(maxf(_damage, amount), 0.0, 1.0)
	_flash = clampf(maxf(_flash, amount * 1.4), 0.0, 1.0)
	if screen_dir.length_squared() > 0.0001:
		_flash_dir = screen_dir.normalized()


## World point -> screen-space direction from the centre (x right, y down).
func dir_from_world(world_point: Vector3, camera: Camera3D) -> Vector2:
	if camera == null:
		return Vector2(0, -1)
	var local := camera.global_transform.affine_inverse() * world_point
	var dir := Vector2(local.x, -local.y)
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector2(0, -1)


func set_health_ratio(ratio: float) -> void:
	_health_ratio = clampf(ratio, 0.0, 1.0)


func set_ads(active: bool) -> void:
	_ads_target = 1.0 if active else 0.0


func timeslow(strength: float, duration: float) -> void:
	_slow_target = clampf(strength, 0.0, 1.0)
	if duration > 0.0:
		var timer := get_tree().create_timer(duration, false)
		timer.timeout.connect(func() -> void: _slow_target = 0.0)


func set_timeslow_strength(strength: float) -> void:
	_slow_target = clampf(strength, 0.0, 1.0)


func glitch(strength: float, duration := 0.12) -> void:
	_glitch = clampf(maxf(_glitch, strength), 0.0, 1.0)
	_glitch_decay = _glitch / maxf(duration, 0.01)


func set_extract(active: bool, progress := 0.0) -> void:
	_extract_target = 1.0 if active else 0.0
	_extract_progress = clampf(progress, 0.0, 1.0)


func reset() -> void:
	_damage = 0.0
	_flash = 0.0
	_glitch = 0.0
	_ads_target = 0.0
	_slow_target = 0.0
	_extract_target = 0.0
	_health_ratio = 1.0
