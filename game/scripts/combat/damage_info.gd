## One resolved hit, handed from a weapon (or a blade cone, or a takedown) to a HealthComponent.
class_name DamageInfo
extends RefCounted

enum Zone { NONE, HEAD, TORSO, LIMB }
enum Kind { BALLISTIC, BLADE, EXPLOSIVE, FALL, SHOCK }

var amount := 0.0
var zone: Zone = Zone.NONE
var kind: Kind = Kind.BALLISTIC
var direction := Vector3.FORWARD
var position := Vector3.ZERO
var normal := Vector3.UP
var team := CombatTeam.Team.NEUTRAL
var source: Node = null
var weapon_id: StringName = &""
## Bone the hitbox belongs to, so a breakable armour plate can cover its region.
var hit_bone: StringName = &""
var hitbox: Node = null
## Posture damage (stagger); blade hits push targets toward a finisher window.
var stagger := 0.0
var is_finisher := false
var is_takedown := false
var is_critical := false


static func make(
		hit_amount: float,
		hit_zone: Zone,
		hit_kind: Kind,
		hit_team: int,
		hit_source: Node,
		hit_direction: Vector3,
		hit_position: Vector3,
		id: StringName = &""
) -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = hit_amount
	info.zone = hit_zone
	info.kind = hit_kind
	info.team = hit_team
	info.source = hit_source
	info.direction = hit_direction.normalized()
	info.position = hit_position
	info.weapon_id = id
	return info


func zone_label() -> String:
	match zone:
		Zone.HEAD:
			return "HEAD"
		Zone.TORSO:
			return "TORSO"
		Zone.LIMB:
			return "LIMB"
	return "NONE"
