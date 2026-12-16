## Wires the runner's combat kit onto the ThirdPersonCharacter: loadout, weapon holder, gun or blade,
## recoil, hit zones, health, takedowns and the feedback overlay. Character-agnostic: the loadout is
## chosen from the CharacterDefinition id, and a runner swap rebuilds the kit against the new model.
class_name PlayerCombat
extends Node

signal loadout_changed(definition: WeaponDefinition)
signal hit_confirmed(result: Dictionary)
signal damaged(amount: float, info: DamageInfo)
signal died
signal revived
signal prompt_changed(visible: bool, text: String)
signal id_chip_collected(chip_id: StringName)
signal ammo_changed(mag: int, reserve: int)
signal takedown_performed(target: Node)

## Guns for the gunner, the blade for the sword, and no guns at all for the netrunner: his kit is
## the cyberdeck, the short dagger and the cloak, which live on his HackerRig.
const LOADOUTS := {
	&"killshot": ["res://combat/weapons/pistol.tres", "res://combat/weapons/rifle.tres"],
	&"sentinel": ["res://combat/weapons/sword.tres"],
	&"neuromancer": [],
}

@export var max_health := 100.0
@export var hurtbox_height_scale := 1.0

var player: ThirdPersonCharacter
var health: HealthComponent
var hitboxes: HitboxRig
var animator: CombatAnimation
var holder: WeaponHolder
var inventory: WeaponInventory
var gun: GunController
var sword: SwordCombat
var butt: GunMelee
var recoil: RecoilController
var takedown: TakedownSystem
var feedback: Node
var is_dead := false

var _model: Node3D
var _definition: WeaponDefinition
var _prompt := ""


var _built := false


func _ready() -> void:
	player = get_parent() as ThirdPersonCharacter
	if player == null:
		push_warning("PlayerCombat must sit under a ThirdPersonCharacter")
		return
	# The runner is still assembling its own children when this node is ready, so build after it.
	_setup.call_deferred()


func _setup() -> void:
	if _built:
		return
	_built = true
	_build_nodes()
	player.action_triggered.connect(_on_action)
	_bind_model()
	_apply_loadout()


func _build_nodes() -> void:
	health = HealthComponent.new()
	health.name = "Health"
	health.max_health = max_health
	health.team = CombatTeam.Team.RUNNER
	health.max_posture = 100.0
	add_child(health)
	health.died.connect(_on_died)
	health.damaged.connect(_on_damaged)
	health.damage_filter = filter_damage

	animator = CombatAnimation.new()
	animator.name = "CombatAnimation"
	add_child(animator)

	holder = WeaponHolder.new()
	holder.name = "WeaponHolder"
	add_child(holder)

	inventory = WeaponInventory.new()
	inventory.name = "Inventory"
	add_child(inventory)
	inventory.weapon_changed.connect(_on_weapon_changed)
	inventory.ammo_changed.connect(_on_ammo_changed)

	gun = GunController.new()
	gun.name = "Gun"
	add_child(gun)
	gun.fired.connect(_on_gun_fired)
	gun.recoil_requested.connect(_on_recoil)
	gun.ammo_changed.connect(_on_ammo_changed)

	butt = GunMelee.new()
	butt.name = "Butt"
	add_child(butt)
	butt.recoil_hint.connect(func(strength: float) -> void:
		if recoil:
			recoil.nudge(randf_range(-1.0, 1.0) * strength, -strength * 0.6))

	sword = SwordCombat.new()
	sword.name = "Sword"
	add_child(sword)
	sword.recoil_hint.connect(func(strength: float) -> void:
		if recoil:
			recoil.nudge(randf_range(-1.0, 1.0) * strength, -strength * 0.8))

	recoil = RecoilController.new()
	recoil.name = "Recoil"
	add_child(recoil)
	recoil.bind(player.camera_rig, 7)

	hitboxes = HitboxRig.new()
	hitboxes.name = "HitboxRig"
	# The runner is soft: a round that lands on him throws fluid, not plate sparks.
	hitboxes.armoured = false
	player.add_child(hitboxes)

	takedown = TakedownSystem.new()
	takedown.name = "Takedown"
	add_child(takedown)
	takedown.configure(player, animator, player.camera_rig)
	takedown.chip_retrieved.connect(func(id: StringName) -> void: id_chip_collected.emit(id))
	takedown.takedown_resolved.connect(func(target: Node) -> void:
		takedown_performed.emit(target)
		if feedback and feedback.has_method(&"show_kill"):
			feedback.call(&"show_kill", "TAKEDOWN"))
	takedown.prompt_changed.connect(_on_takedown_prompt)

	feedback = get_tree().get_first_node_in_group(&"combat_feedback")


func _bind_model() -> void:
	if player == null or player.model == null:
		return
	_model = player.model
	player.camera_rig.aim_collision_mask |= CombatTeam.LAYER_HITBOXES
	animator.attach(_model)
	holder.bind(_model)
	hitboxes.build(_model, health, hurtbox_height_scale * (player.definition.model_scale if player.definition else 1.0))
	# The runner's own zones are what his rounds must not stop on, and the model swap just rebuilt
	# them, so both consumers are re-pointed here rather than once at construction.
	player.camera_rig.aim_ignore = hitboxes.rids()
	gun.shooter_rig = hitboxes
	if player.definition:
		health.team = CombatTeam.Team.RUNNER
	if _definition:
		_equip(_definition)


func _apply_loadout() -> void:
	var id := player.definition.id if player.definition else &"killshot"
	inventory.clear()
	var paths: Array = LOADOUTS.get(id, LOADOUTS[&"killshot"])
	for path: String in paths:
		var definition := load(path) as WeaponDefinition
		if definition:
			inventory.add(definition)
	if inventory.weapons.is_empty():
		return
	_equip(inventory.current().definition)
	_on_ammo_changed(inventory.current().mag_ammo, inventory.reserve_for(_definition.ammo_type))


func _equip(definition: WeaponDefinition) -> void:
	_definition = definition
	var weapon := holder.equip(definition.model_scene, definition.model_scale)
	# The camera aims through whatever is in the hand: a weapon with sight markers gets the
	# first-person sight picture, a weapon without them keeps the shoulder framing.
	if player and player.camera_rig:
		player.camera_rig.sights = WeaponSights.find(weapon)
		player.camera_rig.sight_time = definition.ads_time
		if definition.sight_relief > 0.0:
			player.camera_rig.sight_relief = definition.sight_relief
	if definition.is_blade():
		gun.stop()
		gun.definition = null
		butt.definition = null
		sword.configure(definition, player, animator)
		animator.weapon_kind = WeaponDefinition.Kind.BLADE
	else:
		sword.definition = null
		butt.configure(definition, player, animator)
		gun.configure(definition, holder, player, inventory, animator, 11)
		gun.aim_camera = player.camera_rig
		gun.shooter_rig = hitboxes
		if inventory.is_swapping():
			gun.begin_swap(inventory.swap_timer)
		animator.weapon_kind = WeaponDefinition.Kind.GUN
		# Killshot's own blend tree carries a pistol stance next to the rifle one; tell it which
		# sidearm is in the hand so the aim clips match the weapon being sighted.
		if player and player.animation_tree and player.animation_tree.has_method(&"set_weapon"):
			var scene_path := definition.model_scene.resource_path if definition.model_scene else ""
			player.animation_tree.call(&"set_weapon", scene_path.contains("pistol"))
	loadout_changed.emit(definition)


func _physics_process(_delta: float) -> void:
	if player == null or not _built:
		return
	if player.model != _model:
		_bind_model()
	if is_dead:
		return
	var moving := clampf(player.get_horizontal_speed() / maxf(player.run_speed, 0.1), 0.0, 1.0)
	if gun.definition:
		gun.blocked = inventory.is_swapping()
		gun.set_trigger(player.input_enabled and Input.is_action_pressed(&"fire"))
		gun.set_aiming(player.is_aiming)
		gun.movement_ratio = moving
	else:
		gun.set_trigger(false)
	if sword.definition:
		sword.set_guard(player.is_aiming and player.input_enabled)
	_update_prompt()


func _update_prompt() -> void:
	var next := ""
	var enemy := takedown.candidate()
	if enemy:
		var chip: bool = enemy.call(&"has_id_chip") if enemy.has_method(&"has_id_chip") else false
		next = "TAKEDOWN // %s%s" % [String(enemy.call(&"display_name")).to_upper(), "  + CHIP" if chip else ""]
	elif takedown.current_chip != null and is_instance_valid(takedown.current_chip):
		next = "TAKE ID CHIP"
	if next != _prompt:
		_prompt = next
		prompt_changed.emit(next != "", next)


func _on_action(action: StringName) -> void:
	if is_dead or player == null or not player.input_enabled:
		return
	match action:
		&"fire":
			if sword.definition:
				sword.attack(true)
			elif gun.definition:
				gun.press_trigger()
		&"reload":
			if gun.definition:
				gun.reload()
		&"weapon_swap":
			_cycle_weapon()
		&"melee":
			_melee()
		&"interact":
			_interact()
		&"heal":
			# Medicine belongs to the mission director (med kits on the belt, the heal clip and its
			# commitment). Only a runner with no mission behind it heals off this press, so a heal
			# never tops the runner up for free while the belt is empty.
			if MissionDirector.find(player) == null:
				health.heal(25.0)


func _melee() -> void:
	if takedown.can_take_down():
		takedown.try_takedown()
		return
	if sword.definition:
		sword.attack(false)
	elif gun.definition and butt:
		butt.attack()


func _interact() -> void:
	var id := takedown.try_collect_chip()
	if id != &"" and feedback and feedback.has_method(&"show_callout"):
		feedback.call(&"show_callout", "ID CHIP // %s  SECURED" % String(id).to_upper(), Color("#c8ff1e"))


func _cycle_weapon() -> void:
	if inventory.weapons.size() < 2:
		return
	if inventory.cycle():
		var current := inventory.current()
		if current and feedback and feedback.has_method(&"show_callout"):
			feedback.call(&"show_callout", current.definition.display_name, Color("#8e9499"))


func _on_weapon_changed(instance: WeaponInstance, _index: int) -> void:
	if instance:
		_equip(instance.definition)


func _on_ammo_changed(mag: int, reserve: int) -> void:
	ammo_changed.emit(mag, reserve)


func _on_gun_fired(result: Dictionary) -> void:
	if not bool(result.get(&"hit", false)):
		return
	var killed := bool(result.get(&"killed", false))
	if feedback and feedback.has_method(&"show_hit"):
		feedback.call(&"show_hit", int(result.get(&"zone", DamageInfo.Zone.TORSO)), killed)
	hit_confirmed.emit(result)


func _on_recoil(pitch: float, yaw: float, recovery: float, punch: float) -> void:
	if recoil:
		recoil.kick(pitch, yaw, recovery, punch)


func _on_takedown_prompt(visible: bool, text: String, _target: Node) -> void:
	if feedback and feedback.has_method(&"set_prompt"):
		feedback.call(&"set_prompt", text if visible else "")


func _on_damaged(info: DamageInfo, result: Dictionary) -> void:
	var amount: float = result.get(&"dealt", 0.0)
	if bool(result.get(&"friendly", false)):
		return
	if feedback:
		if feedback.has_method(&"show_damage_direction"):
			feedback.call(&"show_damage_direction", -info.direction)
		if feedback.has_method(&"show_health"):
			feedback.call(&"show_health", health.health / health.max_health)
	if recoil:
		recoil.nudge(randf_range(-1.4, 1.4) * minf(amount * 0.08, 1.6), -minf(amount * 0.12, 2.4))
	damaged.emit(amount, info)


func _on_died(_info: DamageInfo) -> void:
	is_dead = true
	if player:
		player.input_enabled = false
		player.velocity = Vector3.ZERO
	if animator:
		animator.dead = true
	if feedback and feedback.has_method(&"show_callout"):
		feedback.call(&"show_callout", "SIGNAL LOST // RUNNER DOWN", Color("#ff2a3d"))
	died.emit()


## Restore the runner in place (the lab's respawn key, or a level's checkpoint hook).
func revive() -> void:
	health.alive = true
	health.health = health.max_health
	health.posture = health.max_posture
	health.health_changed.emit(health.health, health.max_health)
	is_dead = false
	if player:
		player.input_enabled = true
	if animator:
		animator.dead = false
	if inventory.current():
		_equip(inventory.current().definition)
	revived.emit()


## Put a named weapon in the runner's hands without a swap animation — the intro hands the player the
## weapon it is already holding so the handoff has nothing to pop.
func equip_named(id: StringName) -> bool:
	if inventory == null:
		return false
	for i in inventory.weapons.size():
		if inventory.weapons[i].definition.id != id:
			continue
		if inventory.index == i:
			return true
		inventory.index = i
		_equip(inventory.weapons[i].definition)
		return true
	return false


func get_health() -> HealthComponent:
	return health


func get_animator() -> CombatAnimation:
	return animator


func current_weapon() -> WeaponDefinition:
	return _definition


## HealthComponent's damage filter: a raised guard or a parry rewrites an incoming hit.
func filter_damage(info: DamageInfo) -> DamageInfo:
	if sword.definition and sword.guarding:
		return sword.intercept_damage(info)
	return info
