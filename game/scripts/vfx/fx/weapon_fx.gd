## Weapon-side effects bundle: muzzle flash, shell ejection, barrel smoke and (rifle only) heat
## haze. Attach one to a weapon root and call fire() from the shooting code; it finds the Muzzle
## marker itself and keeps the sustained-fire state.
##
##	var fx := spawner.attach_weapon(VFX.Weapon.RIFLE, rifle)
##	fx.fire()                    # per shot
##	fx.set_mode(VFX.Weapon.PISTOL)  # swap weapon without a new attach
class_name VFXWeapon
extends Node3D

@export var kind: VFX.Weapon = VFX.Weapon.RIFLE
## Shots in quick succession before the barrel starts to smoke.
@export var sustained_threshold := 3.0
## Heat units added per shot and shed per second.
@export var heat_per_shot := 1.0
@export var heat_shed_per_second := 2.6

var _spawner: Node
var _muzzle: Node3D
var _grip: Node3D
var _heat := 0.0
var _side := 1.0

@onready var _smoke: GPUParticles3D = $Smoke
@onready var _haze: Node3D = $Haze


func setup(spawner: Node, muzzle: Node3D, grip: Node3D = null) -> void:
	_spawner = spawner
	_muzzle = muzzle
	_grip = grip
	top_level = false


func set_mode(weapon: VFX.Weapon) -> void:
	kind = weapon
	_heat = 0.0
	_smoke.emitting = false
	_haze.visible = false


## Barrel direction in world space, from grip to muzzle (falls back to -Z).
func barrel_axis() -> Vector3:
	if _muzzle == null:
		return -global_transform.basis.z
	var root := _grip if _grip else get_parent() as Node3D
	if root == null:
		return -_muzzle.global_transform.basis.z
	var axis := _muzzle.global_position - root.global_position
	if axis.length_squared() < 0.0001:
		return -_muzzle.global_transform.basis.z
	return axis.normalized()


func muzzle_position() -> Vector3:
	return _muzzle.global_position if _muzzle else global_position


## One shot: flash at the muzzle, a casing out of the side, heat up.
func fire() -> void:
	if _spawner == null:
		return
	var axis := barrel_axis()
	_spawner.spawn_muzzle_flash(kind, muzzle_position(), axis)
	var eject_point := muzzle_position() - axis * 0.12 + global_transform.basis.y * 0.02
	var side := global_transform.basis.x * _side
	_side = -_side
	_spawner.spawn_shell(eject_point, axis, side, kind)
	_add_heat(heat_per_shot)


func _add_heat(amount: float) -> void:
	_heat = clampf(_heat + amount, 0.0, 10.0)


func _process(delta: float) -> void:
	if _spawner == null:
		return
	_heat = maxf(_heat - heat_shed_per_second * delta, 0.0)
	var hot := _heat >= sustained_threshold
	if _smoke:
		_smoke.emitting = hot
		if hot:
			_smoke.global_position = muzzle_position() + barrel_axis() * 0.08
	if _haze:
		_haze.visible = kind == VFX.Weapon.RIFLE and _heat > sustained_threshold * 0.5
		if _haze.visible:
			_haze.global_position = muzzle_position() + barrel_axis() * 0.22
			var z := barrel_axis()
			var x := global_transform.basis.x - z * global_transform.basis.x.dot(z)
			if x.length_squared() < 0.0001:
				x = z.cross(Vector3.UP)
			x = x.normalized()
			_haze.global_basis = Basis(x, z.cross(x), z)
			var density := clampf(_heat / 8.0, 0.0, 1.0)
			for quad in _haze.get_children():
				var mat := (quad as GeometryInstance3D).material_override as ShaderMaterial
				if mat:
					mat.set_shader_parameter("density", density)
