## Feeds the real weapon, ammo and health state into the existing RunnerHud labels, so the graybox
## HUD stops guessing at ammunition once combat is live. Attach as a child node of the HUD.
class_name HudCombatBridge
extends Node

var hud: RunnerHud
var combat: PlayerCombat
var _ammo_text := ""
var _weapon_text := ""
var _last_health := -1.0


func _ready() -> void:
	hud = get_parent() as RunnerHud


func _process(_delta: float) -> void:
	if hud == null or hud.player == null:
		return
	if combat == null or not is_instance_valid(combat):
		combat = hud.player.get_node_or_null(^"Combat") as PlayerCombat
		if combat == null:
			return
	var ammo: Label = hud.get_node_or_null(^"%Ammo") as Label
	var weapon: Label = hud.get_node_or_null(^"%Weapon") as Label
	var health_bar: ProgressBar = hud.get_node_or_null(^"%Health") as ProgressBar
	if combat.gun.definition and combat.gun.instance:
		var text := "%02d / %03d" % [combat.gun.instance.mag_ammo, combat.gun.reserve()]
		if text != _ammo_text and ammo:
			_ammo_text = text
			ammo.text = text
	var definition := combat.current_weapon()
	if definition and weapon and definition.display_name != _weapon_text:
		_weapon_text = definition.display_name
		weapon.text = definition.display_name
	if combat.health and health_bar and absf(combat.health.health - _last_health) > 0.01:
		_last_health = combat.health.health
		health_bar.value = combat.health.health
