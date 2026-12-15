## Per-run state of one carried weapon: what is in the magazine, how wide the spread has bloomed.
## The definition is the data, this is the wear.
class_name WeaponInstance
extends RefCounted

var definition: WeaponDefinition
var mag_ammo := 0
var bloom := 0.0
var rounds_fired := 0


func _init(def: WeaponDefinition = null) -> void:
	definition = def
	if def:
		mag_ammo = def.magazine_size


func is_empty() -> bool:
	return mag_ammo <= 0


func consume() -> void:
	mag_ammo = maxi(mag_ammo - 1, 0)
	rounds_fired += 1
	if definition:
		bloom = minf(bloom + definition.bloom_per_shot, definition.max_bloom)


func settle(delta: float) -> void:
	if definition == null or bloom <= 0.0:
		return
	bloom = maxf(bloom - definition.bloom_settle * delta, 0.0)
