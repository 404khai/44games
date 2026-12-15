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
	if external and _player and _player.has_method(&"heal"):
		_player.call(&"heal", amount)
		return amount
	var before := health
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health, shield)
	return health - before


func revive() -> void:
	dead = false
	health = max_health
	shield = max_shield
	health_changed.emit(health, max_health, shield)


func register_takedown() -> void:
	takedowns += 1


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
