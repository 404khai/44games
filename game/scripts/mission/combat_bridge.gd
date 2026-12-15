## The seam to the combat thread. It owns a small health model so mission systems (carrying under
## fire, medkits, dying mid-objective) can be built and tested before combat lands; when a real
## combat component exposes take_damage()/health_changed it takes over and the bridge only relays.
class_name CombatBridge
extends Node

signal health_changed(health: float, max_health: float, shield: float)
signal damaged(amount: float, remaining: float)
signal died

@export var max_health := 100.0
@export var max_shield := 40.0
## While true the bridge relays to an external combat component instead of simulating.
var external := false
var health := 100.0
var shield := 40.0
var dead := false
var deaths := 0
var damage_taken := 0.0
var takedowns := 0

var _player: Node
var _component: Node


func bind_player(target: Node) -> void:
	_player = target
	health = max_health
	shield = max_shield
	dead = false
	external = target != null and target.has_method(&"take_damage")
	if external and target.has_signal(&"health_changed"):
		target.connect(&"health_changed", _on_external_health)
	if external and target.has_signal(&"died"):
		target.connect(&"died", _on_external_death)
	health_changed.emit(health, max_health, shield)


func damage(amount: float) -> void:
	if dead or amount <= 0.0:
		return
	if _component and _component.has_method(&"apply_damage"):
		_component.call(&"apply_damage", DamageInfo.make(amount, DamageInfo.Zone.TORSO,
				DamageInfo.Kind.BALLISTIC, CombatTeam.Team.WARDEN, null, Vector3.FORWARD,
				Vector3.ZERO))
		return
	if external and _player:
		_player.call(&"take_damage", amount)
		return
	damage_taken += amount
	var through_shield := minf(shield, amount)
	shield -= through_shield
	var health_loss := amount - through_shield
	health = maxf(health - health_loss, 0.0)
	damaged.emit(amount, health)
	health_changed.emit(health, max_health, shield)
	if health <= 0.0:
		dead = true
		deaths += 1
		died.emit()


func heal(amount: float) -> float:
	if _component and _component.has_method(&"heal"):
		_component.call(&"heal", amount)
		return amount
	if external and _player and _player.has_method(&"heal"):
		_player.call(&"heal", amount)
		return amount
	var before := health
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health, shield)
	return health - before


func revive() -> void:
	if _component:
		var owner_combat := _component.get_parent()
		if owner_combat and owner_combat.has_method(&"revive"):
			owner_combat.call(&"revive")
		elif _component.has_method(&"heal"):
			_component.call(&"heal", 9999.0)
		dead = false
		health = max_health
		health_changed.emit(health, max_health, shield)
		return
	dead = false
	health = max_health
	shield = max_shield
	health_changed.emit(health, max_health, shield)


func register_takedown() -> void:
	takedowns += 1


## Binds the mission to the runner's real combat body: a HealthComponent from the combat layer.
## The mission's health read-out, medkits, death and respawn then act on the same hit points the
## enemies hit, instead of a second model that only the mission can see.
func bind_component(component: Node) -> bool:
	if component == null or not component.has_signal(&"health_changed"):
		return false
	external = true
	_component = component
	if component.has_signal(&"health_changed"):
		var handler := func(current: float, maximum: float) -> void:
			health = current
			max_health = maximum
			health_changed.emit(health, max_health, shield)
		if not component.is_connected(&"health_changed", handler):
			component.set_meta(&"mission_health_handler", handler)
			component.connect(&"health_changed", handler)
	if component.has_signal(&"damaged"):
		var damaged_handler := func(info: DamageInfo, _result: Dictionary) -> void:
			var amount := info.amount if info else 0.0
			damage_taken += amount
			damaged.emit(amount, health)
		component.connect(&"damaged", damaged_handler)
	if component.has_signal(&"died") and not component.is_connected(&"died", _on_component_died):
		component.connect(&"died", _on_component_died)
	health = float(component.get(&"health"))
	max_health = float(component.get(&"max_health"))
	health_changed.emit(health, max_health, shield)
	return true


func component() -> Node:
	return _component


func damage_player(amount: float) -> void:
	damage(amount)


func _on_component_died(_info: Variant = null) -> void:
	if dead:
		return
	dead = true
	deaths += 1
	died.emit()


func _on_external_health(current: float, maximum: float, current_shield: float) -> void:
	health = current
	max_health = maximum
	shield = current_shield
	health_changed.emit(health, max_health, shield)


func _on_external_death() -> void:
	if dead:
		return
	dead = true
	deaths += 1
	died.emit()
