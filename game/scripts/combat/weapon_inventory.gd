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


## The definition that feeds this reserve, so a magazine pickup knows what a full pouch is.
func definition_for(ammo_type: StringName) -> WeaponDefinition:
	for instance in weapons:
		if instance.definition and instance.definition.ammo_type == ammo_type:
			return instance.definition
	return null


## The reserve ceiling the loadout's own weapon declares; 0 when nothing in the kit eats it.
func cap_for(ammo_type: StringName) -> int:
	var definition := definition_for(ammo_type)
	return definition.reserve_max if definition else 0


func is_full(ammo_type: StringName) -> bool:
	var cap := cap_for(ammo_type)
	return cap > 0 and reserve_for(ammo_type) >= cap


## Puts rounds in the pouch and reports what actually fit, so a pickup can be refused instead of
## silently eating itself when the runner is already topped up.
func add_reserve(ammo_type: StringName, amount: int) -> int:
	if amount <= 0:
		return 0
	var cap := cap_for(ammo_type)
	if cap <= 0:
		return 0
	var taken := mini(reserve_for(ammo_type) + amount, cap) - reserve_for(ammo_type)
	if taken <= 0:
		return 0
	reserve[ammo_type] = reserve_for(ammo_type) + taken
	var held := current()
	if held and held.definition and held.definition.ammo_type == ammo_type:
		ammo_changed.emit(held.mag_ammo, reserve_for(ammo_type))
	return taken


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
