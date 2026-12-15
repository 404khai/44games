## The carried loadout: which weapons are held, the active index, per-ammo-type reserves and swap
## timing. Guns read their magazine from a WeaponInstance and refill from here.
class_name WeaponInventory
extends Node

signal weapon_changed(instance: WeaponInstance, index: int)
signal ammo_changed(mag: int, reserve: int)

var weapons: Array[WeaponInstance] = []
var index := 0
var reserve: Dictionary = {}
var swap_timer := 0.0
var swap_duration := 0.0


func add(definition: WeaponDefinition) -> WeaponInstance:
	var instance := WeaponInstance.new(definition)
	weapons.append(instance)
	if not reserve.has(definition.ammo_type):
		reserve[definition.ammo_type] = definition.reserve_start
	return instance


func clear() -> void:
	weapons.clear()
	reserve.clear()
	index = 0


func current() -> WeaponInstance:
	if weapons.is_empty():
		return null
	return weapons[clampi(index, 0, weapons.size() - 1)]


func is_swapping() -> bool:
	return swap_timer > 0.0


func equip(target: int) -> bool:
	if weapons.is_empty() or is_swapping():
		return false
	target = clampi(target, 0, weapons.size() - 1)
	if target == index:
		return false
	index = target
	var def := current().definition
	swap_timer = def.swap_time
	swap_duration = def.swap_time
	weapon_changed.emit(current(), index)
	ammo_changed.emit(current().mag_ammo, reserve_for(def.ammo_type))
	return true


func cycle() -> bool:
	if weapons.size() < 2:
		return false
	return equip((index + 1) % weapons.size())


func reserve_for(ammo_type: StringName) -> int:
	return int(reserve.get(ammo_type, 0))


func take_reserve(ammo_type: StringName, amount: int) -> int:
	var available := reserve_for(ammo_type)
	var taken := mini(available, amount)
	reserve[ammo_type] = available - taken
	return taken


func refill(ammo_type: StringName, amount: int, maximum := 999) -> void:
	reserve[ammo_type] = mini(reserve_for(ammo_type) + amount, maximum)


func _process(delta: float) -> void:
	if swap_timer > 0.0:
		swap_timer = maxf(swap_timer - delta, 0.0)
