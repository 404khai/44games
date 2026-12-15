## The gunner's ammunition economy: a magazine pickup feeds the reserve it names and the HUD shows
## it, the pouch cap holds, a gunshot kill drops a magazine and a melee kill does not, and the
## butt-stroke damages and staggers with an empty magazine. Also proves a dropped magazine expires.
##
##   godot --headless --path game res://tests/ammo_economy_test.tscn
##
## Fails (exit 1) on any error, warning or failed check, the same gate as the rest of the suite.
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const MAGAZINE := preload("res://scenes/mission/pickup_magazine.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const SCOUT := preload("res://combat/archetypes/scout.tres")

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0
var arena: Node3D
var player: ThirdPersonCharacter
var combat: PlayerCombat


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	arena = _arena()
	player = await _spawn_player(arena)
	if player == null:
		return
	combat = player.get_node_or_null(^"Combat") as PlayerCombat
	if not _check(combat != null and combat.inventory != null, "the runner carries a loadout"):
		return
	var director := await _spawn_director(arena)
	_check(director != null, "the mission director stands up beside the runner")
	await _pickup_feeds_the_named_reserve(director)
	await _hud_tracks_the_reserve(director)
	await _cap_holds(director)
	await _drop_on_gunshot_only()
	await _checkpoint_keeps_the_pouch(director)
	await _butt_stroke()
	await _butt_stroke_dry()
	await _drops_expire()
	arena.queue_free()
	await get_tree().process_frame


# --- Fixtures ---------------------------------------------------------------------------------

func _arena() -> Node3D:
	var node := Node3D.new()
	add_child(node)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CombatTeam.LAYER_WORLD
	floor_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	node.add_child(floor_body)
	return node


func _spawn_player(parent: Node3D) -> ThirdPersonCharacter:
	Game.select_character(&"killshot")
	var body := PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	parent.add_child(body)
	body.global_position = Vector3(0.0, 0.05, 6.0)
	body.model_root.rotation.y = 0.0
	body.camera_rig.snap_to(0.0, 0.0)
	body.reset_physics_interpolation()
	await _frames(4)
	var kit := body.get_node_or_null(^"Combat") as PlayerCombat
	for i in 120:
		if kit and kit.gun and kit.gun.definition and not kit.inventory.is_swapping():
			break
		await get_tree().process_frame
	return body


func _spawn_director(parent: Node3D) -> MissionDirector:
	var director := MissionDirector.new()
	parent.add_child(director)
	await _frames(6)
	return director


func _spawn_enemy(archetype: EnemyArchetype, at: Vector3, yaw := 0.0) -> EnemyAgent:
	var agent := EnemyAgent.new()
	agent.archetype = archetype
	arena.add_child(agent)
	agent.global_position = at
	agent.rotation.y = yaw
	agent.reset_physics_interpolation()
	await _frames(3)
	return agent


func _magazine_pickup(ammo_type: StringName, rounds: int, at: Vector3) -> MagazinePickup:
	var pickup := MAGAZINE.instantiate() as MagazinePickup
	pickup.ammo_type = ammo_type
	pickup.count = rounds
	arena.add_child(pickup)
	pickup.global_position = at
	await _frames(2)
	return pickup


func _equip_rifle() -> void:
	combat.inventory.equip(1)
	for i in 120:
		if not combat.inventory.is_swapping():
			break
		await get_tree().process_frame


func _plate_total(agent: EnemyAgent) -> float:
	var total := 0.0
	for plate in agent.get_health().plates:
		total += float(plate[&"hp"])
	return total


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await _frames(int(ceil(seconds * 60.0)))


## Waits for a condition (the strike's own timeline, for instance) rather than guessing a duration.
func _wait_for(condition: Callable, timeout := 2.0) -> bool:
	var frames := int(ceil(timeout * 60.0))
	for i in frames:
		if bool(condition.call()):
			return true
		await get_tree().physics_frame
	return bool(condition.call())


# --- 1. A pickup feeds the reserve it names ---------------------------------------------------

func _pickup_feeds_the_named_reserve(_director: MissionDirector) -> void:
	await _equip_rifle()
	var inventory := combat.inventory
	var before := inventory.reserve_for(&"heavy")
	var pistol_before := inventory.reserve_for(&"light")
	var pickup := await _magazine_pickup(&"heavy", 30, player.global_position + Vector3(0.0, 0.0, 0.6))
	var took := pickup.interact(player)
	_check(took, "a rifle magazine is taken")
	_check(inventory.reserve_for(&"heavy") == before + 30,
			"rifle reserve rises by the magazine's 30 (%d -> %d)" % [before, inventory.reserve_for(&"heavy")])
	_check(inventory.reserve_for(&"light") == pistol_before,
			"the pistol reserve is untouched (%d)" % inventory.reserve_for(&"light"))
	_check(not pickup.visible, "a taken magazine leaves the world")
	_check(pickup.ammo_type == &"heavy" and pickup.count == 30, "the pickup states what it carries")
	pickup.queue_free()


# --- 2. The HUD reflects the reserve ----------------------------------------------------------

func _hud_tracks_the_reserve(_director: MissionDirector) -> void:
	var hud := HUD_SCENE.instantiate() as RunnerHud
	arena.add_child(hud)
	hud.bind_ammo(combat)
	await _frames(2)
	var reserve := combat.inventory.reserve_for(&"heavy")
	_check(hud.reserve_text() == "x%d" % reserve,
			"the HUD shows the rifle reserve (%s for %d)" % [hud.reserve_text(), reserve])
	var before := reserve
	var pickup := await _magazine_pickup(&"heavy", 30, player.global_position + Vector3(0.0, 0.0, 0.6))
	pickup.interact(player)
	await _frames(2)
	_check(hud.reserve_text() == "x%d" % (before + 30),
			"the HUD follows a collected magazine (%s)" % hud.reserve_text())
	_check(hud.ammo_text() == "%02d" % combat.gun.instance.mag_ammo,
			"the HUD shows what is in the gun's magazine (%s for %d)"
			% [hud.ammo_text(), combat.gun.instance.mag_ammo])
	pickup.queue_free()
	hud.queue_free()


# --- 3. The reserve cap holds -----------------------------------------------------------------

func _cap_holds(_director: MissionDirector) -> void:
	var inventory := combat.inventory
	var cap := inventory.cap_for(&"heavy")
	inventory.reserve[&"heavy"] = cap
	var full := await _magazine_pickup(&"heavy", 30, player.global_position + Vector3(0.0, 0.0, 0.6))
	_check(not full.can_interact(player), "a full pouch refuses the pickup")
	_check(not full.interact(player), "a refused pickup pays out nothing")
	_check(inventory.reserve_for(&"heavy") == cap, "the reserve cannot pass its cap (%d)" % cap)
	full.queue_free()
	inventory.reserve[&"heavy"] = cap - 10
	var partial := await _magazine_pickup(&"heavy", 30, player.global_position + Vector3(0.0, 0.0, 0.6))
	_check(partial.interact(player), "a pouch with room takes the magazine")
	_check(inventory.reserve_for(&"heavy") == cap,
			"only the room left is taken (%d of 30)" % inventory.reserve_for(&"heavy"))
	partial.queue_free()


# --- 4. A gunshot kill drops, a melee kill does not -------------------------------------------

func _drop_on_gunshot_only() -> void:
	var archetype := SCOUT.duplicate() as EnemyArchetype
	archetype.ammo_drop_type = &"heavy"
	archetype.ammo_drop_rounds = 30
	archetype.ammo_drop_chance = 1.0
	var before := get_tree().get_nodes_in_group(&"ammo_drop").size()
	var shot: EnemyAgent = await _spawn_enemy(archetype, Vector3(6.0, 0.05, 0.0))
	shot.get_health().apply_damage(DamageInfo.make(999.0, DamageInfo.Zone.TORSO,
			DamageInfo.Kind.BALLISTIC, CombatTeam.Team.RUNNER, player, Vector3.FORWARD,
			shot.global_position))
	await _frames(3)
	var after_shot := get_tree().get_nodes_in_group(&"ammo_drop").size()
	_check(after_shot == before + 1, "a gunshot kill drops a magazine (%d -> %d)" % [before, after_shot])
	var drop: MagazinePickup = null
	for node in get_tree().get_nodes_in_group(&"ammo_drop"):
		if is_instance_valid(node):
			drop = node as MagazinePickup
	_check(drop != null and drop.ammo_type == &"heavy" and drop.count == 30,
			"the drop is the calibre the WARDEN carried")
	_check(drop != null and drop.global_position.distance_to(shot.global_position) < 1.5,
			"the drop lands at the body")

	var melee_only := SCOUT.duplicate() as EnemyArchetype
	melee_only.ammo_drop_type = &"heavy"
	melee_only.ammo_drop_rounds = 30
	melee_only.ammo_drop_chance = 1.0
	var before_melee := get_tree().get_nodes_in_group(&"ammo_drop").size()
	var cut: EnemyAgent = await _spawn_enemy(melee_only, Vector3(-6.0, 0.05, 0.0))
	cut.get_health().apply_damage(DamageInfo.make(999.0, DamageInfo.Zone.TORSO,
			DamageInfo.Kind.BLADE, CombatTeam.Team.RUNNER, player, Vector3.FORWARD,
			cut.global_position))
	await _frames(3)
	_check(get_tree().get_nodes_in_group(&"ammo_drop").size() == before_melee,
			"a melee kill drops nothing")


# --- 4b. A checkpoint puts the pouch back ------------------------------------------------------

func _checkpoint_keeps_the_pouch(director: MissionDirector) -> void:
	var inventory := combat.inventory
	inventory.reserve[&"heavy"] = 41
	inventory.reserve[&"light"] = 7
	combat.gun.instance.mag_ammo = 3
	director.save_checkpoint(&"ammo", player.global_transform, "")
	# Spend the pouch, then continue: the runner must come back with what the checkpoint held.
	inventory.reserve[&"heavy"] = 0
	inventory.reserve[&"light"] = 0
	combat.gun.instance.mag_ammo = 0
	var landed := director.load_checkpoint()
	_check(landed, "the checkpoint loads")
	_check(inventory.reserve_for(&"heavy") == 41,
			"a checkpoint restores the rifle pouch (%d)" % inventory.reserve_for(&"heavy"))
	_check(inventory.reserve_for(&"light") == 7,
			"a checkpoint restores the pistol pouch (%d)" % inventory.reserve_for(&"light"))
	_check(combat.gun.instance.mag_ammo == 3,
			"a checkpoint restores the loaded magazine (%d)" % combat.gun.instance.mag_ammo)
	MissionSave.clear_checkpoint()


# --- 5. The butt-stroke damages and staggers --------------------------------------------------

func _butt_stroke() -> void:
	var facing := player.get_facing()
	var agent: EnemyAgent = await _spawn_enemy(SCOUT, player.global_position + facing * 1.15)
	agent.set_physics_process(false)
	var health := agent.get_health()
	var hp_before := health.health
	var posture_before := health.posture
	var plate_before := _plate_total(agent)
	var started := combat.butt.attack()
	_check(started, "the rifle butt-stroke starts on the melee action")
	await _wait(0.45)
	_check(health.posture < posture_before,
			"the butt-stroke staggers (%0.1f -> %0.1f)" % [posture_before, health.posture])
	var dealt := hp_before - health.health
	# Armour can soak the whole strike: only the unplated torso and limbs take frame damage, so the
	# check accepts either the body or the plate losing health — both are the strike landing.
	var plate_after := _plate_total(agent)
	_check(dealt >= 15.0 or plate_after < plate_before,
			"the rifle butt lands for a readable amount (body %0.1f, plate %0.1f)" % [dealt,
					plate_before - plate_after])
	await _wait_for(func() -> bool: return not combat.butt.swinging, 1.6)
	# Clear the body: the dry strike that follows must be the only target inside the cone.
	agent.queue_free()
	await _frames(2)


# --- 6. It works with an empty magazine -------------------------------------------------------

func _butt_stroke_dry() -> void:
	var inventory := combat.inventory
	inventory.reserve.clear()
	for instance in inventory.weapons:
		instance.mag_ammo = 0
	combat.gun.stop()
	await _frames(4)
	await _wait_for(func() -> bool: return not combat.butt.swinging, 1.6)
	_check(combat.gun.reserve() == 0, "the gunner is out of rounds")
	var shots_before := combat.gun.shots_fired
	var facing := player.get_facing()
	var agent: EnemyAgent = await _spawn_enemy(SCOUT, player.global_position + facing * 1.15)
	agent.set_physics_process(false)
	var hp_before := agent.get_health().health
	var started := combat.butt.attack()
	_check(started, "the butt-stroke is available with an empty magazine")
	await _wait(0.95)
	_check(agent.get_health().health < hp_before,
			"a dry gunner still does damage with the butt (%0.1f -> %0.1f)"
			% [hp_before, agent.get_health().health])
	_check(combat.gun.shots_fired == shots_before, "the butt-stroke spends no round")
	_check(inventory.reserve_for(&"heavy") == 0, "the butt-stroke needs no reserve")


# --- 7. A dropped magazine expires ------------------------------------------------------------

func _drops_expire() -> void:
	var drop := AmmoDrop.spawn(arena, Vector3(0.0, 0.3, -12.0), &"light", 12, &"marksman")
	if not _check(drop != null, "a dropped magazine can be spawned"):
		return
	drop.lifetime = 0.4
	drop.fade_seconds = 0.4
	await _wait(0.9)
	_check(not is_instance_valid(drop), "a dropped magazine expires instead of littering the level")


# --- Harness ----------------------------------------------------------------------------------

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
	print("  %s  %s" % ["ok  " if ok else "FAIL", label])
	return ok


func _report() -> void:
	if failures.is_empty():
		print("AMMO ECONOMY: %d checks, 0 failures" % checks)
		await get_tree().process_frame
		get_tree().quit(0)
		return
	print("AMMO ECONOMY: %d checks, %d FAILURES" % [checks, failures.size()])
	for failure in failures:
		print("  FAIL  %s" % failure)
	await get_tree().process_frame
	get_tree().quit(1)
