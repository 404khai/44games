## Muzzle flash: one white-hot star card, a cross card spun 45 degrees for depth, a short barrel
## streak, and an OmniLight3D that lifts the environment for two frames (style-guide §7).
## The pistol uses an acid star, the rifle a wider orange one; both are one scene with uniforms so
## a new weapon needs no new scene.
class_name VFXMuzzleFlash
extends VFXEffect

@export var light_energy := 4.0
@export var light_decay_power := 3.0
@export var spin := true

@onready var _flash: Node3D = $Flash
@onready var _light: OmniLight3D = $Light


func _on_play() -> void:
	if spin:
		_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.85, 1.2)
	_light.light_energy = light_energy
	_light.visible = true


func _step(t: float, _delta: float) -> void:
	_light.light_energy = light_energy * pow(t, light_decay_power)
	if t <= 0.001:
		_light.visible = false
