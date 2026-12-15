## Owns the mission: the objective graph, the belt, the carried charge, checkpoints and the
## extraction. Every mission system talks to the world through this node, which lives in group
## "mission_director" and is found with MissionDirector.find(node).
class_name MissionDirector
extends Node

signal objective_changed(id: StringName, state: int)
signal objective_progress(id: StringName, count: int, required: int)
signal objective_failed(id: StringName, reason: String)
signal message_posted(text: String, tone: StringName)
signal prompt_changed(text: String)
signal carrying_changed(carrying: bool)
signal belt_changed
signal extraction_changed(progress: float, remaining: float)
signal health_changed(health: float, max_health: float, shield: float)
signal checkpoint_saved(tag: StringName)
signal mission_started
signal mission_finished(stats: Dictionary)

const DEFAULT_MISSION := "res://resources/mission/mission_drop_01.tres"
const DEFAULT_CARRY := "res://resources/mission/carry_bomb.tres"
const AMMO_NAMES := {&"heavy": "QDC RIFLE", &"light": "SIDEARM"}

@export var mission: MissionDefinition
@export var carry_profile: CarryProfile
@export var player_path: NodePath
## Lets debug tools pull objectives forward and lift the charge before its objective is live.
@export var debug_enabled := false

var state: MissionState
var belt: BeltInventory
var bridge: CombatBridge
var carry: CarryRig
var sensor: InteractSensor
var heal: HealAction
var player: ThirdPersonCharacter
var elapsed := 0.0
var medkits_used := 0
var blocked_actions := 0
var checkpoint_tag: StringName = &""
## Where the level puts the runner back before any checkpoint exists (a fall on the drop zone).
var fallback_transform := Transform3D()
var has_fallback := false
var checkpoint_transform := Transform3D.IDENTITY
var cleared_encounters: Array[StringName] = []
var finished := false

var _markers: Array = []
var _encounters: Array = []
var _pickups: Array = []
var _carrying := false
var _carried_bomb: CarryableBomb
var _doubled := false
var _last_prompt := ""
var _pending_ammo: Dictionary = {}


func _ready() -> void:
	add_to_group(&"mission_director")
	if mission == null:
		mission = load(DEFAULT_MISSION) as MissionDefinition
	if carry_profile == null:
		carry_profile = load(DEFAULT_CARRY) as CarryProfile
	state = MissionState.new()
	state.setup(mission)
	belt = BeltInventory.new()
	state.objective_state_changed.connect(_on_objective_state_changed)
	state.objective_progress_changed.connect(func(id: StringName, count: int, required: int) -> void:
		objective_progress.emit(id, count, required))
	state.objective_failed.connect(func(id: StringName, reason: String) -> void:
		objective_failed.emit(id, reason))
	state.mission_completed.connect(_on_mission_completed)
	bridge = CombatBridge.new()
	bridge.name = "CombatBridge"
	add_child(bridge)
	bridge.health_changed.connect(func(h: float, m: float, s: float) -> void:
		health_changed.emit(h, m, s))
	bridge.damaged.connect(_on_damaged)
	bridge.died.connect(_on_died)
	heal = HealAction.new()
	heal.name = "HealAction"
	add_child(heal)
	heal.finished.connect(func() -> void: post_message("MED KIT SPENT // BELT %d/%d"
			% [belt.medkits, belt.medkit_cap], &"accepted"))
	belt.changed.connect(func() -> void: belt_changed.emit())
	call_deferred(&"_late_setup")


static func find(node: Node) -> MissionDirector:
	if node == null or node.get_tree() == null:
		return null
	return node.get_tree().get_first_node_in_group(&"mission_director") as MissionDirector


func _late_setup() -> void:
	_bind_player()
	_discover_world()
	mission_started.emit()
	post_message("MISSION LIVE // %s" % mission.title, &"accepted")
	if checkpoint_tag == &"" and has_checkpoint():
		post_message("CHECKPOINT ON FILE // CONTINUE AVAILABLE", &"info")


func _physics_process(delta: float) -> void:
	if not _pending_ammo.is_empty():
		_apply_pending_ammo()
	if player == null:
		_bind_player()
		return
	if finished:
		return
	elapsed += delta
	if sensor:
		var target := sensor.current()
		var text := target.interaction_text(player) if target else ""
		if text != _last_prompt:
			_last_prompt = text
			prompt_changed.emit(text)


# --- Player wiring ------------------------------------------------------------

func _bind_player() -> void:
	var found: Node = null
	if player_path != NodePath():
		found = get_node_or_null(player_path)
	if found == null:
		found = get_tree().get_first_node_in_group(&"player")
	if found == null:
		found = _find_character(get_tree().current_scene)
	player = found as ThirdPersonCharacter
	if player == null:
		return
	player.add_to_group(&"player")
	bridge.bind_player(player)
	if player.action_triggered.is_connected(_on_player_action) == false:
		player.action_triggered.connect(_on_player_action)
	if sensor == null and player.camera_rig and player.camera_rig.camera:
		sensor = InteractSensor.new()
		sensor.name = "InteractSensor"
		sensor.player = player
		player.camera_rig.camera.add_child(sensor)
	if carry == null:
		carry = CarryRig.new()
		player.add_child(carry)
		carry.setup(player, carry_profile)
	health_changed.emit(bridge.health, bridge.max_health, bridge.shield)


func _discover_world() -> void:
	_markers.clear()
	for node in get_tree().get_nodes_in_group(&"objective_marker"):
		_markers.append(node)
	_encounters.clear()
	for node in get_tree().get_nodes_in_group(&"encounter_tracker"):
		var tracker := node as EncounterTracker
		if tracker and not _encounters.has(tracker):
			_encounters.append(tracker)
			if cleared_encounters.has(tracker.encounter_id):
				tracker.apply_saved_clear()
	for node in get_tree().get_nodes_in_group(&"extraction_zone"):
		var zone := node as ExtractionZone
		if zone and not zone.hold_changed.is_connected(_on_extraction_hold):
			zone.hold_changed.connect(_on_extraction_hold)
	_refresh_markers()


func _on_extraction_hold(progress: float, remaining: float) -> void:
	extraction_changed.emit(progress, remaining)


func _find_character(node: Node) -> Node:
	if node == null:
		return null
	if node is ThirdPersonCharacter:
		return node
	for child in node.get_children():
		var found := _find_character(child)
		if found:
			return found
	return null


# --- Objective graph ----------------------------------------------------------

func report(objective_id: StringName, context: Dictionary = {}) -> bool:
	var held := belt.item_ids()
	var merged := context.duplicate()
	merged["items"] = held
	var definition := mission.objective(objective_id) if mission else null
	var landed := state.report(objective_id, merged)
	if not landed and definition and state.is_active(objective_id) and not state.can_complete(objective_id, merged):
		post_message("CONDITION NOT MET // %s" % _missing_items(definition, held), &"denied")
	return landed


func progress_objective(objective_id: StringName, amount := 1) -> bool:
	return state.progress(objective_id, amount, {"items": belt.item_ids()})


func _missing_items(definition: ObjectiveDefinition, held: Array) -> String:
	for needed in definition.required_items:
		if not held.has(needed):
			return String(needed).to_upper() + " REQUIRED"
	return "CONDITION NOT MET"


func _on_objective_state_changed(objective_id: StringName, next: int, _previous: int) -> void:
	objective_changed.emit(objective_id, next)
	var definition := mission.objective(objective_id)
	if definition == null:
		return
	if next == MissionState.State.COMPLETE:
		if definition.clearance_level > 0 and belt.raise_clearance(definition.clearance_level):
			post_message("CLEARANCE GRANTED // %s" % mission.clearance_label(definition.clearance_level),
					&"accepted")
		post_message("OBJECTIVE COMPLETE // %s" % definition.title, &"accepted")
	elif next == MissionState.State.FAILED:
		post_message(definition.fail_message if definition.fail_message != "" else "OBJECTIVE FAILED",
				&"denied")
	_refresh_markers()


func register_takedown(objective_id: StringName = &"takedown_officer") -> void:
	bridge.register_takedown()
	report(objective_id)


func note_clearance_retry(_level: int) -> void:
	var definition := mission.objective(&"sector_clearance")
	if definition and definition.retry_hint != "":
		post_message("RETRY // %s" % definition.retry_hint, &"info")


# --- Belt, pickups, healing ---------------------------------------------------

func collect(pickup: PickupItem) -> bool:
	match pickup.kind:
		PickupItem.Kind.MEDKIT:
			if belt.add_medkit(maxi(pickup.count, 1)) == 0:
				post_message("BELT FULL // %d MED KITS" % belt.medkits, &"denied")
				return false
			post_message("MED KIT STOWED // BELT %d/%d" % [belt.medkits, belt.medkit_cap], &"accepted")
		PickupItem.Kind.CHIP:
			if pickup.objective_id != &"" and state.is_failed(pickup.objective_id):
				state.retry(pickup.objective_id)
			belt.add_item(BeltInventory.ITEM_CHIP)
			post_message("ID CHIP RECOVERED // %s" % pickup.caption, &"accepted")
		PickupItem.Kind.SHARD:
			var shard := pickup.shard_id if pickup.shard_id != &"" else StringName(pickup.name)
			if not belt.add_shard(shard):
				return false
			MissionSave.record_shard(shard)
			post_message("DATA SHARD // %02d/%02d" % [belt.shards.size(), belt.shard_catalog.size()],
					&"accepted")
		PickupItem.Kind.MAGAZINE:
			var ammo_type := pickup.ammo_type
			var accepted := add_magazine(ammo_type, maxi(pickup.count, 1))
			if accepted <= 0:
				post_message("POUCH FULL // %s %d/%d" % [ammo_name(ammo_type),
						ammo_reserve(ammo_type), ammo_cap(ammo_type)], &"denied")
				return false
			post_message("MAGAZINE STOWED // %s +%d  %d/%d" % [ammo_name(ammo_type), accepted,
					ammo_reserve(ammo_type), ammo_cap(ammo_type)], &"accepted")
		_:
			belt.add_item(pickup.item_id, maxi(pickup.count, 1))
	if pickup.objective_id != &"":
		report(pickup.objective_id)
	belt_changed.emit()
	return true


# --- Ammunition ---------------------------------------------------------------

## The runner's pouch: the loadout's own reserve dictionary, found through the combat kit so the
## mission never owns a second copy of it.
func ammo_inventory() -> WeaponInventory:
	if player == null:
		return null
	var combat := player.get_node_or_null(^"Combat")
	if combat == null:
		return null
	return combat.get(&"inventory") as WeaponInventory


func ammo_reserve(ammo_type: StringName) -> int:
	var inventory := ammo_inventory()
	return inventory.reserve_for(ammo_type) if inventory else 0


func ammo_cap(ammo_type: StringName) -> int:
	var inventory := ammo_inventory()
	return inventory.cap_for(ammo_type) if inventory else 0


func can_take_ammo(ammo_type: StringName) -> bool:
	var inventory := ammo_inventory()
	return inventory != null and not inventory.is_full(ammo_type)


## Puts a magazine's rounds in the reserve and reports what fit (the cap is the pouch's limit).
func add_magazine(ammo_type: StringName, rounds: int) -> int:
	var inventory := ammo_inventory()
	if inventory == null:
		return 0
	var taken := inventory.add_reserve(ammo_type, rounds)
	if taken > 0:
		belt_changed.emit()
	return taken


## The pouch as data: reserve per calibre and rounds loaded per weapon, so a checkpoint can put the
## runner back with the ammunition they actually had.
func ammo_state() -> Dictionary:
	var inventory := ammo_inventory()
	if inventory == null:
		return {}
	var reserve_out: Dictionary = {}
	for key in inventory.reserve:
		reserve_out[String(key)] = inventory.reserve_for(key)
	var loaded_out: Dictionary = {}
	for instance in inventory.weapons:
		if instance.definition:
			loaded_out[String(instance.definition.id)] = instance.mag_ammo
	return {"reserve": reserve_out, "loaded": loaded_out}


func apply_ammo_state(data: Dictionary) -> void:
	var inventory := ammo_inventory()
	if inventory == null or data.is_empty():
		return
	var reserve_in: Dictionary = data.get("reserve", {})
	for key in reserve_in:
		var ammo_type := StringName(key)
		inventory.reserve[ammo_type] = clampi(int(reserve_in[key]), 0, inventory.cap_for(ammo_type))
	var loaded_in: Dictionary = data.get("loaded", {})
	for instance in inventory.weapons:
		if instance.definition == null:
			continue
		var key := String(instance.definition.id)
		if loaded_in.has(key):
			instance.mag_ammo = clampi(int(loaded_in[key]), 0, instance.definition.magazine_size)
	var held := inventory.current()
	if held and held.definition:
		inventory.ammo_changed.emit(held.mag_ammo, inventory.reserve_for(held.definition.ammo_type))


## Runs the held checkpoint ammunition into the pouch as soon as the kit exists.
func _apply_pending_ammo() -> void:
	if _pending_ammo.is_empty() or ammo_inventory() == null:
		return
	var saved := _pending_ammo
	_pending_ammo = {}
	apply_ammo_state(saved)


func ammo_name(ammo_type: StringName) -> String:
	return AMMO_NAMES.get(ammo_type, String(ammo_type).to_upper())


## The F3 readout: every reserve the loadout draws on, what is loaded, and what is still lying
## around to be picked up.
func ammo_snapshot() -> Dictionary:
	var inventory := ammo_inventory()
	var types: Array[Dictionary] = []
	if inventory:
		var types_seen: Array[StringName] = []
		for instance in inventory.weapons:
			if instance.definition == null or types_seen.has(instance.definition.ammo_type):
				continue
			var ammo_type := instance.definition.ammo_type
			types_seen.append(ammo_type)
			var loaded := 0
			for carried in inventory.weapons:
				if carried.definition and carried.definition.ammo_type == ammo_type:
					loaded = carried.mag_ammo
			types.append({
				&"ammo_type": ammo_type,
				&"name": ammo_name(ammo_type),
				&"loaded": loaded,
				&"reserve": inventory.reserve_for(ammo_type),
				&"cap": inventory.cap_for(ammo_type),
			})
	var drops := 0
	var placed := 0
	for node in get_tree().get_nodes_in_group(&"magazine_pickup"):
		var pickup := node as MagazinePickup
		if pickup == null or not pickup.visible:
			continue
		if pickup.source == &"placed":
			placed += 1
		else:
			drops += 1
	return {&"types": types, &"drops": drops, &"placed": placed}


func heal_runner() -> bool:
	if bridge.health >= bridge.max_health:
		post_message("INTEGRITY NOMINAL // MED KIT SAVED", &"info")
		return false
	if not belt.take_medkit():
		post_message("NO MED KITS // BELT EMPTY", &"denied")
		return false
	medkits_used += 1
	heal.play(player)
	bridge.heal(heal.health_restore)
	belt_changed.emit()
	return true


func damage_player(amount: float) -> void:
	bridge.damage(amount)


# --- The charge ---------------------------------------------------------------

func is_carrying() -> bool:
	return _carrying


func blocks_weapon_use() -> bool:
	return _carrying and carry != null and carry.blocks_weapon_use()


## A charge in the cradle waits for its objective; a dropped charge is always fair game.
func may_lift(bomb: CarryableBomb) -> bool:
	if bomb == null or debug_enabled:
		return bomb != null
	if state.is_active(bomb.objective_id):
		return true
	return state.is_complete(bomb.objective_id) and bomb.state == CarryableBomb.State.DROPPED


func request_carry(bomb: CarryableBomb) -> bool:
	if bomb == null:
		return false
	if _carrying:
		post_message("HANDS FULL // %s" % carry_profile.display_name, &"denied")
		return false
	if not may_lift(bomb):
		post_message(bomb.locked_message, &"denied")
		return false
	var item := carry_profile.item_id
	carry.attach(bomb)
	bomb.mark_carried()
	belt.add_item(item)
	_carrying = true
	_carried_bomb = bomb
	carrying_changed.emit(true)
	belt_changed.emit()
	post_message("CHARGE LIFTED // %s" % carry.pose_name(), &"accepted")
	report(bomb.objective_id)
	return true


func drop_carried(at := Vector3.INF) -> bool:
	if not _carrying or _carried_bomb == null:
		return false
	var bomb := _carried_bomb
	var where := at
	if where == Vector3.INF:
		where = player.global_position + player.get_facing() * 0.55
	carry.release()
	bomb.mark_dropped(where)
	belt.remove_item(carry_profile.item_id)
	_carrying = false
	_carried_bomb = null
	carrying_changed.emit(false)
	belt_changed.emit()
	post_message("CHARGE DOWN // PICK IT BACK UP", &"alarm")
	_refresh_markers()
	return true


func delivered_cargo() -> CarryableBomb:
	return _carried_bomb


# --- Extraction ---------------------------------------------------------------

func complete_extraction(zone: ExtractionZone) -> void:
	if finished:
		return
	zone.progress = zone.hold_seconds
	report(zone.objective_id)
	if _carrying:
		var bomb := _carried_bomb
		carry.release()
		if bomb:
			bomb.mark_delivered()
		belt.remove_item(carry_profile.item_id)
		_carrying = false
		_carried_bomb = null
		carrying_changed.emit(false)


func _on_mission_completed() -> void:
	if finished:
		return
	finished = true
	if player:
		player.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	MissionSave.record_completion(mission.id, mission_stats())
	MissionSave.clear_checkpoint()
	mission_finished.emit(mission_stats())


func mission_stats() -> Dictionary:
	var optional_total := 0
	var optional_done := 0
	for one in mission.objectives:
		if one.optional:
			optional_total += 1
			if state.is_complete(one.id):
				optional_done += 1
	return {
		"mission": String(mission.id),
		"title": mission.title,
		"codename": mission.codename,
		"time": snappedf(elapsed, 0.1),
		"takedowns": bridge.takedowns,
		"medkits_used": medkits_used,
		"shards": belt.shards.size(),
		"shard_total": belt.shard_catalog.size(),
		"damage_taken": snappedf(bridge.damage_taken, 0.1),
		"deaths": bridge.deaths,
		"optional_done": optional_done,
		"optional_total": optional_total,
	}


# --- Checkpoints --------------------------------------------------------------

func save_checkpoint(tag: StringName, at: Transform3D, message := "") -> void:
	checkpoint_tag = tag
	checkpoint_transform = at
	var data := {
		"mission": String(mission.id),
		"checkpoint": String(tag),
		"transform": {"pos": [at.origin.x, at.origin.y, at.origin.z],
				"yaw": at.basis.get_euler().y},
		"state": state.to_dict(),
		"belt": belt.to_dict(),
		"ammo": ammo_state(),
		"cleared": _cleared_ids(),
		"elapsed": elapsed,
		"stats": mission_stats(),
		# What the runner has mapped is progress, not scenery: a continue puts the explored sheets
		# back the way the checkpoint left them.
		"map": MapReveal.to_dict(),
	}
	MissionSave.write_checkpoint(data)
	if message != "":
		post_message(message, &"accepted")
	checkpoint_saved.emit(tag)


func has_checkpoint() -> bool:
	return MissionSave.has_checkpoint(mission.id)


## Continue: restores the objective graph, the belt, cleared encounters and the respawn point.
func load_checkpoint() -> bool:
	var data := MissionSave.read_checkpoint(mission.id)
	if data.is_empty():
		return false
	return apply_checkpoint(data)


func apply_checkpoint(data: Dictionary) -> bool:
	if not state.from_dict(data.get("state", {})):
		return false
	belt.from_dict(data.get("belt", {}))
	# The combat kit builds itself deferred, after its controller's model, so on a cold continue the
	# pouch may not exist yet. Hold the saved ammunition and apply it the moment the kit is there.
	_pending_ammo = data.get("ammo", {})
	_apply_pending_ammo()
	elapsed = float(data.get("elapsed", 0.0))
	MapReveal.from_dict(data.get("map", {}))
	checkpoint_tag = StringName(data.get("checkpoint", ""))
	var saved: Dictionary = data.get("transform", {})
	if not saved.is_empty():
		var pos: Array = saved.get("pos", [0.0, 0.0, 0.0])
		var basis := Basis(Vector3.UP, float(saved.get("yaw", 0.0)))
		checkpoint_transform = Transform3D(basis, Vector3(pos[0], pos[1], pos[2]))
	cleared_encounters.clear()
	for one in data.get("cleared", []):
		cleared_encounters.append(StringName(one))
	for tracker in _encounters:
		var node := tracker as EncounterTracker
		if node and cleared_encounters.has(node.encounter_id):
			node.apply_saved_clear()
	_move_player(checkpoint_transform)
	_sync_pickups()
	_refresh_markers()
	belt_changed.emit()
	objective_changed.emit(&"", MissionState.State.LOCKED)
	post_message("CONTINUE // %s" % String(checkpoint_tag).to_upper(), &"accepted")
	return true


func _move_player(at: Transform3D) -> void:
	if player == null:
		return
	player.velocity = Vector3.ZERO
	player.global_position = at.origin
	player.model_root.rotation.y = at.basis.get_euler().y
	player.camera_rig.snap_to(at.basis.get_euler().y)
	player.reset_physics_interpolation()


func _cleared_ids() -> Array:
	var out: Array = []
	for one in cleared_encounters:
		out.append(String(one))
	return out


func _sync_pickups() -> void:
	# A pickup can be freed by the level (or a test) before the checkpoint lands: a registered
	# reference is not a promise it still exists.
	var live: Array = []
	for entry in _pickups:
		if is_instance_valid(entry):
			live.append(entry)
	_pickups = live
	for entry in _pickups:
		var pickup := entry as PickupItem
		if pickup == null:
			continue
		if pickup.kind == PickupItem.Kind.SHARD and belt.has_shard(pickup.shard_id):
			pickup.set_available(false)
			pickup.visible = false
		elif pickup.kind == PickupItem.Kind.CHIP and belt.has_item(BeltInventory.ITEM_CHIP):
			pickup.set_available(false)
			pickup.visible = false


# --- Death and retry ----------------------------------------------------------

func _on_damaged(amount: float, _remaining: float) -> void:
	if _carrying and amount >= carry_profile.struggle_drop_damage:
		if randf() < carry_profile.struggle_drop_chance:
			post_message("THE CHARGE SLIPPED // GRAB IT", &"alarm")
			drop_carried()


func _on_died() -> void:
	if _doubled:
		return
	_doubled = true
	if _carrying:
		drop_carried()
	for objective_id in state.active_ids():
		var definition := mission.objective(objective_id)
		if definition == null or not definition.volatile:
			continue
		if not definition.required_items.is_empty() and _holds_requirements(definition):
			continue
		state.fail(objective_id, definition.fail_message)
	_respawn()
	_doubled = false


func _holds_requirements(definition: ObjectiveDefinition) -> bool:
	for needed in definition.required_items:
		if not belt.has_item(needed):
			return false
	return true


func _respawn() -> void:
	if player == null:
		return
	# A fall before the first checkpoint still has to put the runner back on the level: the level
	# hands its own start anchor over for exactly that, and the message only fires when we moved.
	var where := String(checkpoint_tag)
	if checkpoint_tag != &"":
		_move_player(checkpoint_transform)
	elif has_fallback:
		_move_player(fallback_transform)
		where = "drop zone"
	else:
		where = ""
	bridge.revive()
	if where != "":
		post_message("SHELL RECOMPILED // %s" % where.to_upper(), &"alarm")
	_refresh_markers()


# --- World registration -------------------------------------------------------

func register_marker(marker: MissionMarker) -> void:
	if marker and not _markers.has(marker):
		_markers.append(marker)
		marker.set_shown(marker.should_show(state, belt))


func register_encounter(tracker: EncounterTracker) -> void:
	if tracker and not _encounters.has(tracker):
		_encounters.append(tracker)
		if cleared_encounters.has(tracker.encounter_id):
			tracker.apply_saved_clear()


func register_pickup(pickup: PickupItem) -> void:
	if pickup == null or _pickups.has(pickup):
		return
	_pickups.append(pickup)
	if pickup.kind == PickupItem.Kind.SHARD and pickup.shard_id != &"":
		if not belt.shard_catalog.has(pickup.shard_id):
			belt.shard_catalog.append(pickup.shard_id)


func encounter_cleared(encounter_id: StringName) -> void:
	if cleared_encounters.has(encounter_id):
		return
	cleared_encounters.append(encounter_id)


func _refresh_markers() -> void:
	for entry in _markers:
		var marker := entry as MissionMarker
		if is_instance_valid(marker):
			marker.set_shown(marker.should_show(state, belt))


# --- Messages and input -------------------------------------------------------

func post_message(text: String, tone: StringName = &"info") -> void:
	message_posted.emit(text, tone)


func _on_player_action(action: StringName) -> void:
	if finished:
		return
	match action:
		&"interact":
			try_interact()
		&"heal":
			heal_runner()
		&"fire", &"reload", &"melee", &"weapon_swap":
			if blocks_weapon_use():
				blocked_actions += 1
				post_message("BOTH HANDS ON THE CHARGE // DROP IT TO SHOOT", &"denied")


func _unhandled_input(event: InputEvent) -> void:
	if finished or not event.is_action_pressed(&"drop_item"):
		return
	if _carrying:
		drop_carried()
		get_viewport().set_input_as_handled()


func try_interact() -> bool:
	if sensor == null:
		return false
	var target := sensor.current()
	if target == null:
		return false
	return target.interact(player)


## Test and debug hook: interact with a specific node without the sensor.
func interact_with(target: Interactable) -> bool:
	if target == null or player == null:
		return false
	return target.interact(player)


# --- Debug --------------------------------------------------------------------

func force_clearance(level := 3) -> void:
	if belt.raise_clearance(level):
		post_message("CLEARANCE FORCED // %s" % mission.clearance_label(level), &"accepted")
	belt_changed.emit()


func grant_items(medkits := 3) -> void:
	belt.add_medkit(medkits)
	belt_changed.emit()
	post_message("BELT GRANTED // %d MED KITS" % belt.medkits, &"info")


func debug_force_objective(objective_id: StringName, target: int) -> void:
	var definition := mission.objective(objective_id)
	if definition == null:
		return
	if target == MissionState.State.ACTIVE or target == MissionState.State.COMPLETE:
		for dep in definition.depends_on:
			state.force(dep, MissionState.State.COMPLETE)
	state.force(objective_id, target)
	_refresh_markers()


func debug_complete_all() -> void:
	for one in mission.objectives:
		if not one.optional:
			state.force(one.id, MissionState.State.COMPLETE)


## Restart from the last checkpoint: the save stays on disk and the reloaded level applies it, so
## the continue point survives a restart instead of being spent by it.
func restart() -> void:
	get_tree().paused = false
	Game.resume_checkpoint = has_checkpoint()
	get_tree().reload_current_scene()


## Level hook: put the runner back on the last checkpoint (the kill floor, a fall, a restart).
func respawn_now() -> void:
	_respawn()
