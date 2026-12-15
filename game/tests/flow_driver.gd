## End-to-end driver for the loop: menu -> character select -> briefing -> cinematic -> level ->
## mission -> results, driven through the real scene changes rather than by calling the systems in
## isolation. It lives outside the current scene so it survives every navigation, and it asserts the
## state of each step before moving on.
##
## Owned by tests/flow_test.gd, which registers the error capture and quits.
extends Node

signal finished_ok
signal finished_failed

const RUNNER := &"neuromancer"
const HACK_NODE := "sec_reader"

var checks := 0
var failures: PackedStringArray = []
var level: CampaignLevel
var director: MissionDirector


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred(&"_run")


func _run() -> void:
	MissionSave.clear_checkpoint()
	MissionSave.clear_progress()
	Game.select_character(RUNNER)
	if not await _menu_step():
		return _finish()
	if not await _select_step():
		return _finish()
	if not await _briefing_step():
		return _finish()
	if not await _cinematic_step():
		return _finish()
	if not await _level_step():
		return _finish()
	if not await _mission_step():
		return _finish()
	if not await _extraction_step():
		return _finish()
	if not await _results_step():
		return _finish()
	if not await _runners_step():
		return _finish()
	if not await _second_run_step():
		return _finish()
	_finish()


func _finish() -> void:
	if failures.is_empty():
		finished_ok.emit()
	else:
		finished_failed.emit()


# --- Steps ---------------------------------------------------------------------------

func _menu_step() -> bool:
	# Seed the saved pick instead of trusting whatever the previous suite left in the profile: the menu
	# restores the runner from user://drop_settings.cfg, so a stale runner from an earlier suite in the
	# same harness run would fail this check while the same test passes on its own.
	DropSettings.runner_id = String(RUNNER)
	DropSettings.save()
	Game.runner_chosen = false
	Game.open_main_menu()
	var scene := await _scene(&"MainMenu")
	if not _check(scene != null, "the shell opens on the main menu"):
		return false
	var rows := scene.find_children("*", "Button", true, false)
	var labels: Array[String] = []
	for row in rows:
		row = row as Button
		labels.append(row.text.to_upper())
	_check(labels.any(func(text: String) -> bool: return text.begins_with("PLAY")),
			"the menu offers PLAY")
	_check(labels.any(func(text: String) -> bool: return text.begins_with("CHARACTER SELECT")),
			"the menu offers character select")
	_check(labels.any(func(text: String) -> bool: return text.begins_with("QUIT")),
			"the menu offers quit")
	_check(Game.selected.id == RUNNER, "the chosen runner is on the game state (%s)" % RUNNER)
	return true


func _select_step() -> bool:
	Game.open_character_select()
	var scene := await _scene(&"CharacterSelect")
	if not _check(scene != null, "character select opens"):
		return false
	var cards := scene.get_node_or_null(^"CardList")
	_check(cards != null and cards.get_child_count() == Game.characters.size(),
			"one card per runner (%d)" % (cards.get_child_count() if cards else -1))
	var stage := scene.find_children("*", "CharacterStage", true, false)
	var first := stage[0] as CharacterStage if not stage.is_empty() else null
	_check(first != null and first.model != null and not first.using_placeholder(),
			"the select stage hosts a real runner model")
	Game.select_character(RUNNER)
	_check(Game.selected.display_name == "NEUROMANCER", "the netrunner is the active runner")
	return true


func _briefing_step() -> bool:
	ScreenNav.return_path = ScreenNav.CHARACTER_SELECT
	ScreenNav.go(ScreenNav.BRIEFING)
	var scene := await _scene(&"MissionBriefing")
	if not _check(scene != null, "the briefing opens after the select"):
		return false
	var deploy := scene.get_node_or_null(^"Deploy") as Button
	if not _check(deploy != null, "the briefing offers deployment"):
		return false
	deploy.pressed.emit()
	var intro := await _scene(&"IntroCinematic")
	_check(intro != null, "deployment starts the opening cinematic, not the level")
	return intro != null


func _cinematic_step() -> bool:
	var intro := get_tree().current_scene as IntroCinematic
	if not _check(intro != null, "the cinematic is running"):
		return false
	_check(intro.definition != null and intro.definition.id == RUNNER,
			"the cinematic runs the chosen runner (%s)" % RUNNER)
	_check(intro.player != null and intro.player.definition.id == RUNNER,
			"the runner in the bay is the one from the menu")
	_check(intro.hud != null, "the cinematic drives the visor HUD")
	intro.set_process(false)
	var guard := 0
	while intro.beat == IntroCinematic.Beat.BAY and guard < 1200:
		intro.advance(1.0 / 60.0)
		guard += 1
	# The bay intro ends with the player standing at the open ramp, in control.
	_check(intro.beat == IntroCinematic.Beat.EDGE and intro.player.input_enabled,
			"the bay intro hands control back at the ramp")
	_check(intro.is_at_bay_edge(), "the runner is at the ramp edge when control returns")
	intro.trigger_jump()
	intro.advance(1.0 / 60.0)
	_check(intro.beat == IntroCinematic.Beat.DIVE, "the player's jump starts the dive")
	guard = 0
	while not intro.handed_off and guard < 4000:
		intro.advance(1.0 / 60.0)
		guard += 1
	_check(intro.handed_off and intro.player.input_enabled, "the landing hands the runner back")
	# The cinematic holds the runner in control for `link_seconds`, then hands the run to the level.
	intro.advance(intro.link_seconds + 0.1)
	var campaign := await _scene(&"Campaign")
	_check(campaign != null, "the landing hands off to the campaign level")
	_check(campaign != null and campaign.player != null
			and campaign.player.global_position.distance_to(Game.spawn_transform.origin) < 0.6,
			"the level spawns the runner where the cinematic landed")
	return campaign != null


func _level_step() -> bool:
	level = get_tree().current_scene as CampaignLevel
	if not _check(level != null, "the campaign level is live"):
		return false
	director = level.mission()
	if not _check(director != null, "the level stands up a mission director"):
		return false
	await _physics(4)
	var runner := Game.selected
	_check(level.player != null, "the level has a player")
	if level.player == null:
		return false
	_check(level.player.definition.id == runner.id, "the player runs the chosen runner")
	_check(level.player.model != null, "the runner model instantiated")
	_check(level.player.model.get_node_or_null(^"AnimationTree") != null,
			"the runner model carries an animation tree")
	var hud := level.get_node_or_null(^"UI/HUD") as RunnerHud
	_check(hud != null and hud.skin != null and hud.skin.id == runner.id,
			"the HUD wears the runner's skin (skin %s, def %s, direct %s, exists %s)" % [
				hud.skin.id if hud and hud.skin else &"none",
				hud.definition.id if hud and hud.definition else &"none",
				HudSkin.for_runner(runner.id).id,
				ResourceLoader.exists("res://ui/hud/skins/skin_%s.tres" % runner.id)])
	var pause := level.get_node_or_null(^"PauseMenu")
	_check(pause != null, "the pause menu is in the level")
	# Every screen of the run has a way out: the pause rows are built before it ever opens.
	var rows: Array[String] = []
	if pause:
		for row in pause.find_children("*", "", true, false):
			var text := String(row.get("text") if row.get("text") != null else "")
			if rows.has(text) == false and text != "":
				rows.append(text)
	_check(rows.has("RESTART") and rows.has("MAIN MENU") and rows.has("QUIT"),
			"pause offers restart, abort and quit (%s)" % [rows])
	var rig := level.player.get_node_or_null(^"HackingRig")
	_check(rig != null, "the netrunner carries the deck")
	var combat := level.player.get_node_or_null(^"Combat")
	_check(combat != null, "the runner has a combat kit")
	var weapons: Node = combat.get(&"inventory") if combat else null
	var count := 0
	if weapons:
		var list: Array = weapons.get(&"weapons")
		count = list.size()
	_check(count == 0, "the netrunner carries no guns (%d)" % count)
	var bridge: CombatBridge = director.bridge
	_check(bridge.component() != null, "the mission health is the runner's real health")
	_check(director.state.is_active(&"reach_facility"), "the first objective is live on landing")
	_check(director.player == level.player, "the director drives this player")
	# The kill floor before any checkpoint: a fall on the island returns the runner to the drop,
	# and the shell message fires once, not on every frame below the floor.
	var drop := level.spawn_point("drop")
	level.player.global_position = Vector3(drop.x, level.kill_height - 6.0, drop.z)
	level.player.reset_physics_interpolation()
	await _physics(20)
	_check(level.player.global_position.y > level.kill_height,
			"a fall before the first checkpoint puts the runner back (y %.1f)" % level.player.global_position.y)
	_check(level.player.global_position.distance_to(drop) < 6.0,
			"the fall returns to the drop zone (%.1f m)" % level.player.global_position.distance_to(drop))
	# One heal press, one kit.
	director.belt.medkits = 2
	var kits := director.belt.medkits
	director.damage_player(director.bridge.max_health - 10.0)
	await _physics(2)
	level.player.action_triggered.emit(&"heal")
	await _physics(2)
	_check(director.belt.medkits == kits - 1,
			"one heal press spends one kit (%d -> %d)" % [kits, director.belt.medkits])
	return true


func _mission_step() -> bool:
	var player := level.player
	# 1. First objective: the facility gate.
	_teleport(player, level.spawn_point("entrance"))
	await _physics(8)
	_check(director.state.is_complete(&"reach_facility"), "the apron gate reports on arrival")
	_check(director.state.is_active(&"takedown_officer"), "the takedown objective opens")
	# 2. A combat encounter: the atrium fight and its tracker.
	var targets: Array[EnemyAgent] = []
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var agent := node as EnemyAgent
		if is_instance_valid(agent) and not agent.dead and agent != level.officer():
			targets.append(agent)
	_check(targets.size() >= 4, "the level spawned the warden fights (%d alive)" % targets.size())
	var victim := targets[0]
	var tracker := _tracker_for(victim)
	_check(tracker != null, "the units belong to a tracked encounter")
	var before := level.kills
	director.damage_player(6.0)
	await _physics(3)
	_check(director.bridge.health < director.bridge.max_health,
			"damage reaches the runner's real health (%.0f)" % director.bridge.health)
	victim.health.kill()
	await _physics(3)
	_check(level.kills == before + 1, "a warden kill is counted")
	if tracker:
		_check(tracker.remaining < tracker.units.size(), "the encounter tracker counts the kill")
	# 3. A takedown: stagger the officer and take him down through the combat kit.
	var officer := level.officer()
	if not _check(officer != null and not officer.dead, "the ID carrier is on the floor"):
		return false
	officer.staggered = true
	officer.set("_stagger_left", 30.0)
	_teleport(player, officer.global_position + Vector3(0.0, 0.0, 1.4))
	player.camera_rig.snap_to(atan2(-(officer.global_position.x - player.global_position.x),
			-(officer.global_position.z - player.global_position.z)))
	await _physics(4)
	var takedowns: Node = combat_of(player).get(&"takedown")
	_check(combat_of(player).takedown_performed.get_connections().size() > 0,
			"the level listens for takedowns (%d)" % combat_of(player).takedown_performed.get_connections().size())
	var resolved := {"hit": false}
	takedowns.takedown_resolved.connect(func(_target: Node) -> void: resolved["hit"] = true)
	var started: bool = takedowns.try_takedown()
	_check(started, "the takedown starts on a staggered warden")
	for i in 240:
		await get_tree().physics_frame
		if resolved["hit"] or officer.dead:
			break
	_check(resolved["hit"] or officer.dead, "the takedown resolves")
	await _physics(4)
	_check(director.state.is_complete(&"takedown_officer"),
			"the takedown reports to the mission (state %d, takedowns %d)" % [
				director.state.state_of(&"takedown_officer"), director.bridge.takedowns])
	# 4. The ID chip: pick it up and open the sector.
	var chip := level.get_node_or_null(^"MissionWorld/Chip_WD00") as PickupItem
	if not _check(chip != null, "the chip is in the world"):
		return false
	_check(chip.visible, "the chip is revealed once the carrier is down")
	_teleport(player, chip.global_position + Vector3(0.0, 0.0, 1.1))
	await _physics(4)
	_check(director.interact_with(chip), "the chip comes off the body")
	_check(director.belt.has_item(BeltInventory.ITEM_CHIP), "the chip lands on the belt")
	_check(director.state.is_active(&"sector_clearance"), "the sector gate unlocks")
	# 5. A hack: the deck reads the sector reader.
	var rig: HackerRig = player.get_node_or_null(^"HackingRig")
	if not _check(rig != null, "the deck is rigged"):
		return false
	var reader := _hackable(HACK_NODE)
	if not _check(reader != null, "the sector reader is on the network"):
		return false
	var door := level.get_node_or_null(^"MissionWorld/SectorDoor") as SectorDoor
	var landed := {"hacked": false, "tripped": false}
	rig.deck.session_landed.connect(func(_node: HackableNode, tripped: bool) -> void:
		landed["hacked"] = true
		landed["tripped"] = tripped)
	# Stand where the level lands the runner at the gate and look at the reader: the deck needs a
	# line, so the test walks in on the corridor floor rather than onto the reader's own origin.
	_teleport(player, level.spawn_point(&"gate_door"))
	var to_reader := reader.anchor_position() - player.global_position
	player.rotation.y = atan2(-to_reader.x, -to_reader.z)
	await _physics(3)
	rig.deck.deploy()
	for i in 60:
		await get_tree().process_frame
		if rig.deck.is_deployed():
			break
	_check(rig.deck.is_deployed(), "the deck deploys")
	rig.deck.refresh_candidates()
	_check(not rig.deck.entries.is_empty(), "the deck sees the network from the corridor")
	_select_node(rig, reader)
	var seconds := rig.deck.execute()
	_check(seconds > 0.0, "the hack starts (%.1f s)" % seconds)
	var session: Dictionary = rig.deck.session
	if not session.is_empty():
		session["elapsed"] = float(seconds) + 0.05
	for i in 120:
		await get_tree().process_frame
		if landed["hacked"]:
			break
	_check(landed["hacked"], "the session lands")
	_check(not landed["tripped"], "the reader hack is not counter-intruded")
	_check(reader.state == HackTypes.NodeState.COMPROMISED, "the reader is compromised")
	if door:
		_check(door.is_open, "the compromised reader drops the sector lock")
	_check(director.report(&"sector_clearance"), "the clearance presents to the mission")
	# 6. Three decks down to the charge: the descent counts on the real landings (the third is the
	# service deck at -32) and then the secure deck's chamber reports.
	for key in ["sector_b", "industrial", "deep_service"]:
		_teleport(player, level.spawn_point(key))
		await _physics(8)
	_teleport(player, level.spawn_point("chamber"))
	await _physics(8)
	_check(director.state.is_complete(&"descend_levels"), "three decks count for the descent")
	_check(director.state.is_complete(&"bomb_chamber"), "the charge chamber reports")
	_check(director.state.is_active(&"retrieve_bomb"), "the cradle unlocks for the lift")
	var bomb := level.charge()
	if not _check(bomb != null, "the charge is in the cradle"):
		return false
	_teleport(player, bomb.global_position + Vector3(0.0, 0.0, 1.2))
	await _physics(6)
	_check(director.interact_with(bomb), "the charge lifts off the cradle")
	_check(director.is_carrying(), "the runner is carrying the charge")
	_check(director.belt.has_item(BeltInventory.ITEM_BOMB), "the charge is on the belt")
	_check(director.state.is_complete(&"retrieve_bomb"), "the lift reports to the mission")
	return true


func _extraction_step() -> bool:
	var zone := level.extraction_zone()
	if not _check(zone != null, "the extraction pad is in the world"):
		return false
	zone.hold_seconds = 0.6
	_teleport(level.player, zone.global_position + Vector3(0.0, 1.0, 0.0))
	for i in 240:
		await get_tree().physics_frame
		if director.finished:
			break
	_check(director.finished, "holding the pad with the charge ends the mission")
	var stats := ScreenNav.last_result
	_check(not stats.is_empty(), "the run leaves a result payload")
	_check(float(stats.get("time", 0.0)) > 0.0, "the result carries the run time")
	_check(int(stats.get("hostiles", 0)) >= 1, "the result counts the kills")
	var objectives: Array = stats.get("objectives", [0, 0])
	_check(int(objectives[0]) >= 5, "the result counts the objectives (%d/%d)"
			% [int(objectives[0]), int(objectives[1])])
	_check(String(stats.get("rank", "")) != "", "the result carries a rank")
	return true


func _results_step() -> bool:
	var scene := await _scene(&"MissionResults")
	if not _check(scene != null, "the extraction opens the results screen"):
		return false
	var quit := scene.get_node_or_null(^"Quit") as Button
	_check(quit != null, "the results screen offers quit")
	_check(ScreenNav.last_result.get("mission", "") != "", "the results screen reads the real run")
	return true


## Every runner, in the same level: model, rig, animation tree, controller stats, HUD skin and kit.
func _runners_step() -> bool:
	var expected := {
		&"killshot": {"guns": 2, "deck": false, "skin": &"killshot"},
		&"sentinel": {"guns": 1, "deck": false, "skin": &"sentinel"},
		&"neuromancer": {"guns": 0, "deck": true, "skin": &"neuromancer"},
	}
	for id: StringName in expected:
		var definition := Game.characters.filter(func(c: CharacterDefinition) -> bool:
			return c.id == id)
		if not _check(not definition.is_empty(), "the roster holds %s" % id):
			return false
		Game.selected = definition[0]
		var scene := (load("res://scenes/levels/campaign.tscn") as PackedScene).instantiate()
		add_child(scene)
		await _physics(6)
		var level_instance := scene as CampaignLevel
		var player := level_instance.player
		_check(level_instance.mission() != null, "%s: the mission stands up" % id)
		_check(player != null and player.definition.id == id, "%s: the runner is the player" % id)
		_check(player.model != null and player.model.get_node_or_null(^"AnimationTree") != null,
				"%s: the model carries a rig and an animation tree" % id)
		_check(is_equal_approx(player.sprint_speed, definition[0].sprint_speed),
				"%s: the controller takes the runner's sprint (%.1f m/s)" % [id, player.sprint_speed])
		var hud := level_instance.get_node_or_null(^"UI/HUD") as RunnerHud
		_check(hud != null and hud.skin != null and hud.skin.id == expected[id]["skin"],
				"%s: the HUD wears its own optics" % id)
		var combat := player.get_node_or_null(^"Combat")
		var inventory: Node = combat.get(&"inventory") if combat else null
		var guns := 0
		if inventory:
			var list: Array = inventory.get(&"weapons")
			guns = list.size()
		_check(guns == int(expected[id]["guns"]), "%s: the kit is right (%d weapons)" % [id, guns])
		var deck := player.get_node_or_null(^"HackingRig") != null
		_check(deck == bool(expected[id]["deck"]),
				"%s: the deck is %s" % [id, "fitted" if deck else "absent"])
		scene.queue_free()
		await _physics(4)
	_check(get_tree().get_nodes_in_group(&"mission_director").size() <= 1,
			"freeing a level leaves no stale directors behind")
	Game.select_character(RUNNER)
	return true


func _second_run_step() -> bool:
	# A fresh drop from the shell: no state from the first run may leak into the second.
	Game.play()
	var intro := await _scene(&"IntroCinematic")
	if not _check(intro != null, "a second run starts the cinematic again"):
		return false
	_check(Game.intro_progress == 0, "the second run starts at the top of the intro")
	_check(ScreenNav.last_result.is_empty(), "the last result is cleared for the new run")
	intro.skip()
	intro.advance(intro.link_seconds + 0.1)
	var campaign := await _scene(&"Campaign")
	if not _check(campaign != null, "the second run reaches the level"):
		return false
	level = campaign as CampaignLevel
	director = level.mission()
	await _physics(4)
	_check(get_tree().get_nodes_in_group(&"mission_director").size() == 1,
			"exactly one mission director is live")
	_check(get_tree().get_nodes_in_group(&"player").size() == 1, "exactly one player is live")
	_check(level.find_children("*", "ThirdPersonCharacter", true, false).size() == 1,
			"the level holds one runner, not two")
	_check(director.state.is_active(&"reach_facility"), "the second run starts at the first objective")
	_check(director.belt.medkits == 0 and not director.belt.has_item(BeltInventory.ITEM_CHIP),
			"the second run starts with an empty belt")
	_check(level.kills == 0, "the second run starts with no kills")
	# Checkpoint and death: save, die, come back at the checkpoint with the objective state held.
	var here := Transform3D(Basis(Vector3.UP, 0.4), director.player.global_position)
	director.save_checkpoint(&"flow", here, "CHECKPOINT // FLOW")
	_check(director.has_checkpoint(), "the checkpoint writes to disk")
	director.damage_player(900.0)
	for i in 60:
		await get_tree().physics_frame
		if director.bridge.health > 1.0:
			break
	_check(director.bridge.dead == false, "the runner is restored after dying")
	_check(director.bridge.health > 50.0, "the runner comes back at health")
	var back := director.checkpoint_transform.origin
	_check(director.player.global_position.distance_to(back) < 1.5,
			"the respawn lands on the checkpoint")
	# The pause menu's RESTART: back into the level at the continue point, save intact.
	var was_active := director.state.is_active(&"reach_facility")
	var was_chip := director.belt.has_item(BeltInventory.ITEM_CHIP)
	director.restart()
	var again := await _scene(&"Campaign")
	if not _check(again != null, "restart re-enters the level"):
		return false
	level = again as CampaignLevel
	director = level.mission()
	await _physics(4)
	_check(director.has_checkpoint(), "restart keeps the checkpoint on disk")
	_check(director.checkpoint_tag == &"flow", "restart re-applies the continue point (%s)" % director.checkpoint_tag)
	_check(director.state.is_active(&"reach_facility") == was_active,
			"restart keeps the objective state the checkpoint held")
	_check(director.belt.has_item(BeltInventory.ITEM_CHIP) == was_chip,
			"restart keeps the belt the checkpoint held")
	return true


# --- Helpers -------------------------------------------------------------------------

func _scene(name: StringName, timeout := 900) -> Node:
	for i in timeout:
		await get_tree().process_frame
		var scene := get_tree().current_scene
		if scene and scene.name == name:
			return scene
	_check(false, "the scene %s never arrived" % name)
	return null


func _physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _teleport(player: ThirdPersonCharacter, at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	player.reset_physics_interpolation()


func _tracker_for(unit: Node) -> EncounterTracker:
	for tracker in level.trackers():
		if tracker.is_ancestor_of(unit):
			return tracker
	return null


func _hackable(id: String) -> HackableNode:
	for node in get_tree().get_nodes_in_group(&"hackable"):
		var hackable := node as HackableNode
		if hackable and hackable.node_id == id:
			return hackable
	return null


func _select_node(rig: HackerRig, node: HackableNode) -> void:
	for i in rig.deck.entries.size():
		if rig.deck.entries[i].node == node:
			rig.deck.selected = i
			return


func combat_of(player: ThirdPersonCharacter) -> Node:
	return player.get_node_or_null(^"Combat")


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		print("  FAIL  " + label)
	else:
		print("  pass  " + label)
	return ok
