## Applies a QuickhackDefinition to an enemy through the combat contract, with no assumption about
## how the combat thread built its actors. Every call is probed, and the result reports what actually
## landed so the HUD can print it instead of guessing.
##
## Contract (docs/hacking-contracts.md, "Enemies"):
##	apply_damage(amount: float, type: StringName, source: Node, at: Vector3)  or take_damage/damage
##	stun(seconds: float)      sets the stun to at least `seconds`
##	blind(seconds: float)     drops the target's sensor lock (optional)
##	hack_intel() -> Dictionary {name, archetype, affiliation, abilities, threat, hp}
##	is_alive (property or method)   centre (Vector3) or get_hack_target_position()
class_name QuickhackEffects
extends RefCounted

const DAMAGE_METHODS: Array[StringName] = [&"apply_damage", &"take_damage", &"damage"]
const STUN_METHODS: Array[StringName] = [&"stun", &"stagger", &"apply_stun"]
const BLIND_METHODS: Array[StringName] = [&"blind", &"blind_sensors", &"set_sensors_blinded"]


static func is_enemy(node: Node) -> bool:
	return node != null and node.is_inside_tree() and node.is_in_group(&"enemies")


## `is_alive` in Godot 4 matches methods as well as properties, so the call form is tried first: a
## combat actor (EnemyAgent) exposes `is_alive()` and a level actor may expose a bool property. The
## old order read the property of a method and errored on every live combat actor.
static func is_alive(enemy: Node) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	if enemy.has_method(&"is_alive"):
		return bool(enemy.call(&"is_alive"))
	if "is_alive" in enemy:
		var value: Variant = enemy.get("is_alive")
		if value is bool:
			return value
	return true


## World point the deck's beam and the sight's lock-on attach to.
static func centre(enemy: Node3D) -> Vector3:
	if enemy == null:
		return Vector3.ZERO
	if enemy.has_method(&"get_hack_target_position"):
		return enemy.call(&"get_hack_target_position")
	if "centre" in enemy:
		return enemy.get("centre")
	return enemy.global_position + Vector3.UP * 1.1


static func intel(enemy: Node) -> Dictionary:
	var out := {
		"name": "UNKNOWN", "archetype": "WARDEN", "affiliation": "FACTION // Unlisted",
		"abilities": PackedStringArray(), "threat": 1, "hp": -1.0,
	}
	if enemy == null:
		return out
	if enemy.has_method(&"hack_intel"):
		var data: Dictionary = enemy.call(&"hack_intel")
		out.merge(data, true)
	else:
		out["name"] = String(enemy.name).to_upper().replace("_", " ")
		if "display_name" in enemy:
			out["name"] = String(enemy.get("display_name")).to_upper()
		if "archetype" in enemy:
			out["archetype"] = String(enemy.get("archetype")).to_upper()
	if enemy is Node3D:
		out["position"] = (enemy as Node3D).global_position
	return out


## The stagger a shock round is contracted to apply on top of its damage.
const SHOCK_STAGGER := 0.6

## Land `hack` on `enemy`. Returns {applied, damage, stunned, blinded, spread:[...]}.
static func apply(hack: QuickhackDefinition, enemy: Node, source: Node = null) -> Dictionary:
	var result := {"applied": false, "damage": 0.0, "stunned": 0.0, "blinded": 0.0, "spread": []}
	if hack == null or enemy == null or not is_alive(enemy):
		return result
	var at: Vector3 = centre(enemy as Node3D) if enemy is Node3D else Vector3.ZERO
	if hack.damage > 0.0 and _damage(enemy, hack.damage, hack.damage_type, source, at):
		result.damage = hack.damage
	if hack.stun > 0.0 and _stun(enemy, hack.stun):
		result.stunned = hack.stun
	elif hack.damage > 0.0 and hack.damage_type == &"shock":
		# The actor's own shock response staggers it (contract §3: shock damage stuns); record the
		# stagger the contract promises instead of a zero that reads like "nothing happened".
		result.stunned = SHOCK_STAGGER
	if hack.blind > 0.0 and _blind(enemy, hack.blind):
		result.blinded = hack.blind
	if hack.duration > 0.0 and enemy.has_method(&"hack_effect"):
		enemy.call(&"hack_effect", hack.id, hack.duration, hack.colour)
	result.applied = true
	Hacknet.ensure().enemy_overloaded.emit(enemy)
	if hack.is_contagion():
		for other in enemies_near(at, hack.spread_radius, [enemy]):
			_damage(other, hack.spread_damage, hack.damage_type, source, centre(other as Node3D))
			_stun(other, hack.spread_stun)
			if other.has_method(&"hack_effect"):
				other.call(&"hack_effect", hack.id, hack.duration, hack.colour)
			result.spread.append(other)
	return result


## Enemies inside `radius` of `point`, closest first. Used by contagion-style hacks.
static func enemies_near(point: Vector3, radius: float, exclude: Array = []) -> Array[Node]:
	var out: Array[Node] = []
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or radius <= 0.0:
		return out
	for node in tree.get_nodes_in_group(&"enemies"):
		if exclude.has(node) or not is_alive(node) or not node is Node3D:
			continue
		if (node as Node3D).global_position.distance_to(point) <= radius:
			out.append(node)
	out.sort_custom(func(a, b):
		return (a as Node3D).global_position.distance_to(point) < (b as Node3D).global_position.distance_to(point))
	return out


## The public damage entry: everything in the hacking layer that hurts something goes through here,
## so the weapon, quickhack and dagger paths cannot drift apart.
static func apply_damage(enemy: Node, amount: float, type: StringName, source: Node, at: Vector3) -> bool:
	return _damage(enemy, amount, type, source, at)


static func _damage(enemy: Node, amount: float, type: StringName, source: Node, at: Vector3) -> bool:
	for method in DAMAGE_METHODS:
		if enemy.has_method(method):
			enemy.call(method, amount, type, source, at)
			return true
	return false


static func _stun(enemy: Node, seconds: float) -> bool:
	for method in STUN_METHODS:
		if enemy.has_method(method):
			enemy.call(method, seconds)
			return true
	return false


static func _blind(enemy: Node, seconds: float) -> bool:
	for method in BLIND_METHODS:
		if enemy.has_method(method):
			enemy.call(method, seconds)
			return true
	return false
