## Scorch decal that fades out over its lifetime (style-guide §7: 10 cm mark, gone in ~8 s).
class_name VFXDecal
extends VFXEffect

@onready var _decal: Decal = $Decal


func _step(t: float, _delta: float) -> void:
	# Hold full strength for the first third, then fade.
	var alpha := clampf(t * 1.5, 0.0, 1.0)
	_decal.modulate.a = alpha
	_decal.visible = alpha > 0.01


func _on_play() -> void:
	_decal.visible = true
	_decal.modulate.a = 1.0
