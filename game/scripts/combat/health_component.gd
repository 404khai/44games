## Health, breakable armour plating and posture (stagger) for any combatant.
## Plates are keyed to the bones they cover, so a hit on the pauldron hits the pauldron: the plate
## soaks it until it breaks, then the frame underneath takes zone-multiplied damage.
class_name HealthComponent
extends Node

signal damaged(info: DamageInfo, result: Dictionary)
signal plate_broken(plate_id: StringName, bone: StringName)
signal died(info: DamageInfo)
signal health_changed(current: float, maximum: float)
signal posture_changed(current: float, maximum: float)
signal posture_broken

@export var max_health := 100.0
@export var team := CombatTeam.Team.WARDEN
@export var max_posture := 100.0
@export var posture_recovery := 16.0
@export var posture_recovery_delay := 1.2

var health := 100.0
var posture := 100.0
var alive := true
var plates: Array[Dictionary] = []
var last_attacker: Node
var last_hit_direction := Vector3.FORWARD
var last_hit_position := Vector3.ZERO

var _since_posture_hit := 99.0

## Optional rewrite hook, e.g. SwordCombat's guard/parry. Receives and returns a DamageInfo.
var damage_filter: Callable


func _ready() -> void:
	health = max_health
	posture = max_posture


func _process(delta: float) -> void:
	if not alive or posture >= max_posture:
		return
	_since_posture_hit += delta
	if _since_posture_hit >= posture_recovery_delay:
		posture = minf(posture + posture_recovery * delta, max_posture)
		posture_changed.emit(posture, max_posture)


## Register a breakable plate over one bone region, e.g. ("chest", "UpperChest", 70).
func add_plate(id: StringName, bones: PackedStringArray, hit_points: float) -> void:
	plates.append({
		&"id": id,
		&"bones": bones,
		&"hp": hit_points,
		&"max_hp": hit_points,
		&"broken": false,
	})


func plate_covering(bone: StringName) -> Dictionary:
	for plate in plates:
		if plate[&"broken"]:
			continue
		if bone in plate[&"bones"]:
			return plate
	return {}


func plate_for(id: StringName) -> Dictionary:
	for plate in plates:
		if plate[&"id"] == id:
			return plate
	return {}


func plate_health(id: StringName) -> float:
	var plate := plate_for(id)
	return 0.0 if plate.is_empty() else float(plate[&"hp"])


func apply_damage(info: DamageInfo) -> Dictionary:
	var result := {
		&"dealt": 0.0,
		&"absorbed": 0.0,
		&"killed": false,
		&"plate_broken": false,
		&"plate_id": &"",
		&"friendly": false,
		&"ignored": false,
		&"zone": info.zone,
	}
	if not alive:
		result[&"ignored"] = true
		return result
	var scale := CombatTeam.damage_scale(info.team, team)
	if scale <= 0.0:
		result[&"friendly"] = true
		result[&"ignored"] = true
		damaged.emit(info, result)
		return result

	if damage_filter.is_valid():
		info = damage_filter.call(info)
	var damage := info.amount * DamageRules.multiplier(info.zone, info.kind) * scale
	last_attacker = info.source
	last_hit_direction = info.direction
	last_hit_position = info.position

	var plate := plate_covering(info.hit_bone)
	if not plate.is_empty():
		var room := float(plate[&"hp"])
		var absorbed := minf(damage, room)
		plate[&"hp"] = room - absorbed
		damage -= absorbed
		result[&"absorbed"] = absorbed
		if float(plate[&"hp"]) <= 0.001:
			plate[&"broken"] = true
			result[&"plate_broken"] = true
			result[&"plate_id"] = plate[&"id"]
			damage += absorbed * DamageRules.PLATE_OVERFLOW
			plate_broken.emit(plate[&"id"], info.hit_bone)

	if damage > 0.0:
		health = maxf(health - damage, 0.0)
		result[&"dealt"] = damage
		health_changed.emit(health, max_health)

	if info.stagger > 0.0:
		_since_posture_hit = 0.0
		posture = maxf(posture - info.stagger * scale, 0.0)
		posture_changed.emit(posture, max_posture)
		if posture <= 0.001:
			result[&"posture_broken"] = true
			posture_broken.emit()

	if health <= 0.0:
		alive = false
		result[&"killed"] = true

	damaged.emit(info, result)
	if result[&"killed"]:
		died.emit(info)
	return result


## Heal, used by the heal action and the medkit pickup (medicine is owned by another thread).
func heal(amount: float) -> void:
	if not alive:
		return
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health)


func kill(info: DamageInfo = null) -> void:
	if not alive:
		return
	health = 0.0
	alive = false
	health_changed.emit(health, max_health)
	died.emit(info if info else DamageInfo.make(0.0, DamageInfo.Zone.TORSO, DamageInfo.Kind.BALLISTIC, team, null, Vector3.FORWARD, Vector3.ZERO))
