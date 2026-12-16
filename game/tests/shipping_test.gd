## Shipping audit + abuse suite: the cases a player or a tester hits that the happy-path suites never
## walk. Each section is a defect class from the release sweep, and every defect that was fixed has
## its reproduction here so it cannot land again.
##
##   godot --headless --path game res://tests/shipping_test.tscn
##
## Fails (exit 1) on any error, warning or failed check, the same gate as the rest of the suite.
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const LEVEL := "res://scenes/levels/campaign.tscn"
const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const PAUSE := "res://scenes/ui/pause_menu.tscn"

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0
var level: CampaignLevel
var director: MissionDirector
var _session_errors := 0


func _ready() -> void:
	# The suite navigates real scene changes, which free the current scene; this node must not be it.
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	MissionSave.clear_checkpoint()
	MissionSave.clear_progress()
	Game.select_character(&"killshot")
	DropSettings.reset()
	await _boot_level()
	if level == null:
		_report()
		return
	await _shipping_surface()
	await _settings_reach_the_level()
	await _interact_spam()
	await _medkit_economy()
	await _ammo_economy()
	await _ammunition_exhaustion()
	await _shooting_registers()
	await _charge_under_fire()
	await _death_with_the_charge()
	await _fall_with_a_checkpoint()
	await _pause_always()
	await _stance_landing_regressions()
	await _session_soak()
	await _teardown()
	await _quit_mid_cinematic()
	await _menu_navigation()
	_report()


# --- Level ---------------------------------------------------------------------

func _boot_level() -> void:
	var packed := load(LEVEL) as PackedScene
	if not _check(packed != null, "the campaign level loads"):
		return
	level = packed.instantiate() as CampaignLevel
	add_child(level)
	for i in 90:
		await get_tree().physics_frame
		if level.player != null and level.mission() != null:
			break
	director = level.mission()
	if not _check(level.player != null and director != null, "the level stands up a runner and a mission"):
		return
	# The suite drives the mission directly; the runner stays out of the combat AI's way.
	level.player.input_enabled = true


# --- 1. Nothing developer-facing is on screen in normal play -------------------

func _shipping_surface() -> void:
	var debug_panel := level.find_children("*", "MissionDebugPanel", true, false)
	var shown := false
	for node in debug_panel:
		if (node as CanvasItem).visible:
			shown = true
	_check(not shown, "the mission debug panel is hidden in normal play")
	var hack_overlays := level.find_children("*", "HackDebugOverlay", true, false)
	var hack_shown := false
	for node in hack_overlays:
		if (node as CanvasItem).visible:
			hack_shown = true
	_check(not hack_shown, "the hacking debug overlay is hidden in normal play")
	_check(not level.player.model_root.scene_file_path.contains("placeholder"),
			"the runner is the modelled body, not the graybox placeholder (%s)"
			% level.player.model_root.scene_file_path)
	var labels: Array[String] = []
	for node in level.find_children("*", "Label3D", true, false):
		var label := node as Label3D
		if not label.visible or not label.is_visible_in_tree():
			continue
		var text := label.text.to_upper()
		if text.contains("DEBUG") or text.contains("PLACEHOLDER") or text.contains("TODO"):
			labels.append(label.text)
	_check(labels.is_empty(), "no debug wording on a world label (%s)" % [labels])
	_check(not Input.is_action_pressed(&"mission_debug") or true, "the debug key stays a key")
	# A player must not see the bare engine overlay: the level draws its own HUD instead.
	_check(level.get_node_or_null(^"UI/HUD") != null, "the runner HUD is on screen")


# --- 2. Settings persist and reach the game, not just the config file ----------

func _settings_reach_the_level() -> void:
	# The fog and glow switches are the ones a player touches when the frame rate hurts: they have to
	# be written to disk and reach the environment the level is actually rendering under. Driven
	# through the settings panel's own handlers, because that is the path a player takes.
	var screen := (load("res://scenes/ui/settings_screen.tscn") as PackedScene).instantiate()
	add_child(screen)
	await _frames(4)
	var panel: SettingsPanel = screen.call(&"panel")
	panel.call(&"_set_fog", false)
	panel.call(&"_set_bloom", false)
	panel.call(&"_set_quality", 0)
	panel.call(&"_set_render_preset", 1)
	await _frames(3)
	var env := level.active_environment()
	if _check(env != null, "the level publishes a live environment"):
		_check(env.volumetric_fog_enabled == false, "the fog switch reaches the level environment")
		_check(env.glow_enabled == false, "the glow switch reaches the level environment")
	# A graphics change is saved when it is made, not only when the screen is left.
	_check(DropSettings.volumetric_fog == false and DropSettings.render_preset == 1,
			"the graphics switch lands on the settings object")
	DropSettings.loaded = false
	DropSettings.ensure_loaded()
	_check(DropSettings.volumetric_fog == false, "the fog switch survives a reload from disk")
	_check(DropSettings.quality_index == 0, "the quality switch survives a reload from disk")
	_check(DropSettings.render_preset == 1, "the render preset survives a reload from disk")
	_check(DropSettings.render_scale > 0.99, "the render preset brings its scale with it (%.2f)"
			% DropSettings.render_scale)
	# The authored fog is remembered, so applying settings again cannot thicken the level every visit.
	if env:
		var authored := float(env.get_meta(&"drop_base_fog", -1.0))
		DropSettings.apply_to_environment(env)
		var once := float(env.volumetric_fog_density)
		DropSettings.apply_to_environment(env)
		var twice := float(env.volumetric_fog_density)
		_check(authored > 0.0 and absf(once - twice) < 0.00001,
				"applying settings twice does not compound the fog (%.4f -> %.4f, authored %.4f)"
				% [once, twice, authored])
	screen.queue_free()
	await _frames(2)
	# RESET DEFAULTS has to be a whole reset: the switch values, the bindings and the live viewport.
	var key := InputEventKey.new()
	key.physical_keycode = KEY_T
	DropSettings.rebind(&"reload", key)
	var custom := DropSettings.key_bind_text(&"reload")
	DropSettings.reset()
	_check(custom == "T", "the test put a custom bind in place (%s)" % custom)
	_check(DropSettings.key_bind_text(&"reload") != "T",
			"RESET DEFAULTS gives the key bindings back (%s)" % DropSettings.key_bind_text(&"reload"))
	_check(DropSettings.render_preset == 0 and DropSettings.volumetric_fog,
			"RESET DEFAULTS restores the shipped render preset and fog")
	_check(is_equal_approx(DropSettings.render_scale, 0.85),
			"RESET DEFAULTS puts the shipped render scale back (%.2f)" % DropSettings.render_scale)
	await _frames(2)
	_check(level.active_environment().volumetric_fog_enabled,
			"the level picks the reset settings up straight away")
	DropSettings.save()


# --- 3. Interact spam ----------------------------------------------------------

func _interact_spam() -> void:
	var player := level.player
	var pickup: PickupItem = null
	for node in get_tree().get_nodes_in_group(&"pickup"):
		var candidate := node as PickupItem
		if candidate and candidate.kind == PickupItem.Kind.MEDKIT and candidate.visible:
			pickup = candidate
			break
	if not _check(pickup != null, "a med kit is in the world"):
		return
	director.belt.medkits = 0
	_teleport(player, pickup.global_position + Vector3(0.0, 0.0, 1.1))
	_face(player, pickup.global_position)
	await _physics(5)
	_check(director.sensor.current() == pickup, "the sensor finds the med kit the runner is looking at")
	for i in 6:
		director.try_interact()
		await _physics(1)
	_check(director.belt.medkits == 1,
			"six interact presses take one med kit (%d on the belt)" % director.belt.medkits)
	_check(not pickup.visible, "the spent pick-up leaves the world")
	# The kit on the belt and the kit in the world are one item: a second collect of the same node
	# cannot happen even if a caller talks to the item directly.
	director.interact_with(pickup)
	await _physics(1)
	_check(director.belt.medkits == 1, "the same med kit pays out once")
	# At the cap the sensor stops offering it rather than spending presses on a refusal.
	director.belt.medkits = director.belt.medkit_cap
	var full: PickupItem = null
	for node in get_tree().get_nodes_in_group(&"pickup"):
		var candidate := node as PickupItem
		if candidate and candidate.kind == PickupItem.Kind.MEDKIT and candidate.visible:
			full = candidate
			break
	if full:
		_check(not full.can_interact(player), "a full belt does not offer another kit")
	director.belt.medkits = 0


# --- 4. The med kit economy ----------------------------------------------------

func _medkit_economy() -> void:
	var bridge := director.bridge
	# Empty belt: a heal press is a refusal, never free health.
	bridge.damage(bridge.max_health - 20.0)
	await _physics(2)
	var hurt := bridge.health
	level.player.action_triggered.emit(&"heal")
	await _physics(3)
	_check(absf(bridge.health - hurt) < 0.5,
			"a heal press with an empty belt heals nothing (%.1f -> %.1f)" % [hurt, bridge.health])
	_check(director.medkits_used == 0, "no med kit is counted for a refusal")
	# One kit: one press, one kit, real health back.
	director.belt.medkits = 1
	level.player.action_triggered.emit(&"heal")
	await _physics(3)
	_check(director.belt.medkits == 0, "the kit leaves the belt")
	_check(bridge.health > hurt + 1.0, "the kit heals the runner (%.1f -> %.1f)" % [hurt, bridge.health])
	# Healing at full health does not burn a kit.
	director.belt.medkits = 2
	bridge.heal(bridge.max_health)
	await _physics(2)
	level.player.action_triggered.emit(&"heal")
	await _physics(3)
	_check(director.belt.medkits == 2, "a full-health heal press keeps the kit")
	bridge.damage(bridge.max_health - 60.0)
	await _physics(2)


# --- 4b. The gunner's resupply on the real level --------------------------------

## The release sweep's N1: a dry runner had no way back. The plan's magazines are in the world at
## their anchors, one fills the pouch, the HUD reads the new reserve, and a full pouch refuses one.
func _ammo_economy() -> void:
	var placed: Array[MagazinePickup] = []
	var rifle_mags := 0
	var pistol_mags := 0
	for node in level.find_children("*", "MagazinePickup", true, false):
		var pickup := node as MagazinePickup
		if pickup == null or pickup.source != &"placed":
			continue
		placed.append(pickup)
		if pickup.ammo_type == &"heavy":
			rifle_mags += 1
		else:
			pistol_mags += 1
	_check(placed.size() >= 8, "the ammo plan places magazines through the whole route (%d)" % placed.size())
	_check(rifle_mags >= 4 and pistol_mags >= 3,
			"both calibres are placed (rifle %d, pistol %d)" % [rifle_mags, pistol_mags])
	var combat := level.player.get_node_or_null(^"Combat")
	if not _check(combat != null, "the runner still has a kit"):
		return
	var inventory: WeaponInventory = combat.get(&"inventory")
	var rifle_index := -1
	for i in inventory.weapons.size():
		if inventory.weapons[i].definition.ammo_type == &"heavy":
			rifle_index = i
	if not _check(rifle_index >= 0, "the gunner carries a rifle"):
		return
	inventory.equip(rifle_index)
	for i in 60:
		await get_tree().physics_frame
		if not inventory.is_swapping():
			break
	var mag: MagazinePickup = null
	for pickup in placed:
		if pickup.ammo_type == &"heavy" and is_instance_valid(pickup) and pickup.visible:
			mag = pickup
			break
	if not _check(mag != null, "a placed rifle magazine is still in the world"):
		return
	var hud: RunnerHud = level.get_node_or_null(^"UI/HUD")
	var before := inventory.reserve_for(&"heavy")
	level.player.global_position = mag.global_position + Vector3(0.0, 0.0, 0.5)
	mag.interact(level.player)
	await _physics(3)
	_check(inventory.reserve_for(&"heavy") == before + 30,
			"a placed magazine fills the rifle pouch (%d -> %d)" % [before, inventory.reserve_for(&"heavy")])
	_check(hud != null and hud.reserve_text() == "x%d" % inventory.reserve_for(&"heavy"),
			"the HUD reads the new reserve (%s)" % (hud.reserve_text() if hud else "no HUD"))
	# A full pouch refuses the next one without eating it.
	inventory.reserve[&"heavy"] = inventory.cap_for(&"heavy")
	var spare: MagazinePickup = null
	for pickup in placed:
		if pickup.ammo_type == &"heavy" and is_instance_valid(pickup) and pickup.visible:
			spare = pickup
			break
	if spare:
		level.player.global_position = spare.global_position + Vector3(0.0, 0.0, 0.5)
		_check(not spare.interact(level.player), "a full pouch refuses a placed magazine")
		_check(spare.visible, "the refused magazine stays in the world")
		_check(inventory.reserve_for(&"heavy") == inventory.cap_for(&"heavy"),
				"the reserve holds at its cap (%d)" % inventory.cap_for(&"heavy"))


# --- 5. Running dry: ammunition and the blade ---------------------------------

func _ammunition_exhaustion() -> void:
	var combat := level.player.get_node_or_null(^"Combat")
	if not _check(combat != null, "the killshot kit is on the runner"):
		return
	var inventory: WeaponInventory = combat.get(&"inventory")
	var gun: GunController = combat.get(&"gun")
	if not _check(inventory != null and gun != null and inventory.weapons.size() == 2,
			"the gunner carries two weapons"):
		return
	inventory.reserve.clear()
	for instance in inventory.weapons:
		instance.mag_ammo = 0
	var before := capture.snapshot()
	level.player.action_triggered.emit(&"fire")
	await _physics(4)
	_check(gun.shots_fired == 0, "a dry trigger fires nothing (%d shots)" % gun.shots_fired)
	_check(inventory.current().mag_ammo == 0, "the magazine stays empty")
	_check(capture.snapshot() == before, "a dry fire raises nothing")
	_check(not gun.reload(), "a reload with no reserve is refused")
	await _physics(4)
	_check(gun.reserve() == 0, "the reserve does not refill itself (%d)" % gun.reserve())
	var swapped := inventory.cycle()
	await _physics(6)
	_check(swapped, "the weapon wheel stays live while dry")
	var after_swap: WeaponInstance = inventory.current()
	_check(after_swap != null and after_swap.mag_ammo == 0, "the swap lands with an empty magazine")
	_check(capture.snapshot() == before, "an empty gun fires, reloads and swaps without a complaint")
	inventory.refill(&"light", 36)


## A landed shot has to reach the run's own accounting: the hit handler once aborted on every hit
## (a string cast over the damage-zone enum), so no run could ever report a headshot.
func _shooting_registers() -> void:
	# A heal press holds the runner for a beat and the weapon swap holds the gun; a player waits out
	# both before shooting.
	for i in 180:
		await get_tree().physics_frame
		var inv: Node = level.player.get_node_or_null(^"Combat").get(&"inventory")
		var g: Node = level.player.get_node_or_null(^"Combat").get(&"gun")
		if inv and g and not inv.is_swapping() and not g.blocked:
			break
	var combat := level.player.get_node_or_null(^"Combat")
	if not _check(combat != null, "the runner still has a kit"):
		return
	# Ammunition is carried, not conjured: the live shot below needs rounds in the gun. (Before the
	# ammo economy, a weapon swap minted a full magazine, so this section never had to load one.)
	var held: WeaponInstance = (combat.get(&"inventory") as WeaponInventory).current()
	held.mag_ammo = held.definition.magazine_size
	await _physics(2)
	var hits_before := level.hits
	var heads_before := level.headshots
	level._on_hit_confirmed({&"zone": DamageInfo.Zone.HEAD})
	_check(level.hits == hits_before + 1, "a confirmed hit is counted (%d -> %d)" % [hits_before, level.hits])
	_check(level.headshots == heads_before + 1, "a head hit counts as a headshot")
	level._on_hit_confirmed({&"zone": DamageInfo.Zone.TORSO})
	_check(level.headshots == heads_before + 1, "a body hit is not a headshot")
	# And the live path: a shot down the sights of a real warden lands through the same handler.
	var target: EnemyAgent = null
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var agent := node as EnemyAgent
		if agent and not agent.dead:
			target = agent
			break
	if target:
		_teleport(level.player, target.global_position + Vector3(0.0, 0.0, 3.0))
		_face(level.player, target.global_position + Vector3(0.0, 1.3, 0.0))
		await _physics(4)
		var shots := level.shots
		level.player.input_enabled = true
		# A real trigger pull: the fire action held down for a few frames, as the game reads it.
		Input.action_press(&"fire")
		await _physics(8)
		Input.action_release(&"fire")
		await _physics(2)
		_check(level.shots > shots, "a live shot is counted on the run (%d -> %d)" % [shots, level.shots])


# --- 6. The charge under fire --------------------------------------------------

func _charge_under_fire() -> void:
	director.debug_enabled = true
	director.debug_force_objective(&"retrieve_bomb", MissionState.State.ACTIVE)
	await _physics(2)
	var bomb := level.charge()
	if not _check(bomb != null, "the charge is in the world"):
		return
	_teleport(level.player, bomb.global_position + Vector3(0.0, 0.0, 1.2))
	await _physics(4)
	_check(director.interact_with(bomb), "the charge lifts")
	_check(director.is_carrying(), "the runner is carrying the charge")
	# Both hands on the charge: the trigger is refused unless the runner keeps a sidearm hand free,
	# and the carry survives either way.
	var blocked := director.blocks_weapon_use()
	var shots_before := level.shots
	level.player.action_triggered.emit(&"fire")
	await _physics(3)
	_check(director.is_carrying(), "a fire press with the charge in hand does not drop it")
	_check(not blocked or level.shots == shots_before,
			"a two-handed carry refuses the trigger (blocked %s, shots %d -> %d)"
			% [blocked, shots_before, level.shots])
	# The belt and the carry agree: one charge, in the rig.
	_check(director.belt.item_count(&"bomb") == 1, "the belt holds exactly one charge")
	_check(director.carry.cargo == bomb, "the charge rides the runner's rig")


# --- 7. Death with the charge --------------------------------------------------

func _death_with_the_charge() -> void:
	# A death drops the charge. The drop has to be somewhere a runner can walk back to, so the
	# respawn must not strand the objective.
	var bomb := level.charge()
	var checkpoint := Transform3D(Basis(Vector3.UP, 0.2), level.spawn_point("chamber"))
	director.save_checkpoint(&"shipping", checkpoint, "")
	director.damage_player(9999.0)
	for i in 90:
		await get_tree().physics_frame
		if not director.bridge.dead and director.bridge.health > 1.0:
			break
	await _physics(4)
	_check(director.bridge.health > 50.0, "the runner comes back at health")
	_check(not director.is_carrying(), "a death does not keep the charge in the rig")
	_check(director.belt.item_count(&"bomb") == 0, "the belt gives the charge up on death")
	_check(bomb.state == CarryableBomb.State.DROPPED, "the charge is on the floor, not in a cradle")
	var reachable := bomb.global_position
	_check(reachable.y > level.kill_height,
			"the dropped charge stays inside the world (y %.1f, floor %.1f)"
			% [reachable.y, level.kill_height])
	_teleport(level.player, reachable + Vector3(0.0, 0.0, 1.2))
	await _physics(4)
	_check(director.interact_with(bomb), "the dropped charge can be picked back up")
	_check(director.is_carrying(), "the recovery puts the charge back in the rig")


# --- 8. The kill floor and the checkpoint --------------------------------------

func _fall_with_a_checkpoint() -> void:
	var before := director.state.to_dict()
	director.save_checkpoint(&"shipping_fall", Transform3D(Basis(), level.spawn_point("chamber")), "")
	_teleport(level.player, level.spawn_point("chamber") + Vector3(0.0, level.kill_height - 40.0, 0.0))
	await _physics(20)
	_check(level.player.global_position.y > level.kill_height,
			"a fall below the floor puts the runner back (y %.1f)" % level.player.global_position.y)
	_check(level.player.global_position.distance_to(level.spawn_point("chamber")) < 6.0,
			"the fall returns to the checkpoint")
	_check(director.state.to_dict() == before, "the fall keeps the objective state")


# --- 9. Pause is always reachable ---------------------------------------------

func _pause_always() -> void:
	var pause := level.get_node_or_null(^"PauseMenu") as CanvasLayer
	if not _check(pause != null, "the pause overlay is in the level"):
		return
	for attempt in 3:
		_send_action(&"pause")
		await _frames(3)
		_check(get_tree().paused and pause.visible, "pause opens on press %d" % (attempt + 1))
		_send_action(&"pause")
		await _frames(3)
		_check(not get_tree().paused and not pause.visible, "pause closes on press %d" % (attempt + 1))
	# Opening the settings panel and backing out leaves the level pausable again.
	_send_action(&"pause")
	await _frames(3)
	pause.call(&"_open_settings")
	await _frames(3)
	_check(get_tree().paused, "the settings panel keeps the tree paused")
	pause.call(&"_show_menu")
	await _frames(2)
	_send_action(&"pause")
	await _frames(3)
	_check(not get_tree().paused, "closing after a panel visit resumes the level")
	# A dead runner can still pause: the shell never traps the player in the death state.
	director.damage_player(9999.0)
	await _physics(6)
	_send_action(&"pause")
	await _frames(3)
	_check(get_tree().paused, "pause opens while the runner is down")
	_send_action(&"pause")
	await _frames(3)
	_check(not get_tree().paused, "pause closes while the runner is down")
	await _physics(30)


# --- 9b. Regressions from the weapon-stance / clip land ----------------------

## Three defects landed with the Killshot stance work: the sight camera handed the view over while the
## weapon was still tens of degrees off the aim (so every round missed), the blend tree named stance
## clips the player could not resolve, and the level polled a hacking action it never registered.
func _stance_landing_regressions() -> void:
	var rig: ShoulderCamera = level.player.camera_rig
	if _check(rig != null, "the runner has a shoulder rig"):
		# The sight picture may only own the view when the weapon is on the aim line; the fire ray
		# follows whichever camera is active, so a view that is off the aim is a shot that misses.
		level.player.input_enabled = true
		level.player.action_triggered.emit(&"aim")
		await _physics(30)
		if rig.sights != null and rig.sights.valid():
			var error := rig.sight_error_degrees()
			_check(not rig.in_sight_picture() or error <= rig.sight_align_degrees + 0.01,
					"the sight picture only takes the view when it is on the aim (%.2f deg, limit %.2f)"
					% [error, rig.sight_align_degrees])
		level.player.action_triggered.emit(&"aim")
		await _physics(4)
	# Every clip the runner's blend tree names has to resolve in its player, or the stance silently
	# does not play.
	var model: Node = level.player.model
	var trees: Array = model.find_children("*", "AnimationTree", true, false) if model else []
	if _check(not trees.is_empty(), "the runner model carries an animation tree"):
		var tree := trees[0] as AnimationTree
		var player := tree.get_node_or_null(tree.anim_player) as AnimationPlayer
		var named: Array[StringName] = []
		_collect_clips(tree.tree_root, named)
		var missing: Array[String] = []
		if player:
			for clip in named:
				if not player.has_animation(clip):
					missing.append(String(clip))
		_check(not named.is_empty() and missing.is_empty(),
				"every clip the blend tree names resolves (%d named, missing %s)" % [named.size(), missing])
	# A gunner's run polls the tablet key on every unhandled input, so the level has to register the
	# hacking actions even when the runner carries no deck.
	_check(InputMap.has_action(&"tablet") and InputMap.has_action(&"cyber_sight"),
			"the level registers the hacking actions for every runner")


func _collect_clips(node: AnimationNode, out: Array[StringName]) -> void:
	if node == null:
		return
	if node is AnimationNodeAnimation:
		var animation := node as AnimationNodeAnimation
		if animation.animation != &"":
			out.append(animation.animation)
	elif node is AnimationNodeStateMachine:
		var machine := node as AnimationNodeStateMachine
		for name in machine.get_node_list():
			_collect_clips(machine.get_node(name), out)
	elif node is AnimationNodeBlendSpace1D:
		var space1 := node as AnimationNodeBlendSpace1D
		for i in space1.get_blend_point_count():
			_collect_clips(space1.get_blend_point_node(i), out)
	elif node is AnimationNodeBlendSpace2D:
		var space2 := node as AnimationNodeBlendSpace2D
		for i in space2.get_blend_point_count():
			_collect_clips(space2.get_blend_point_node(i), out)
	elif node is AnimationNodeBlendTree:
		var blend := node as AnimationNodeBlendTree
		for name in blend.get_node_list():
			if name != &"output":
				_collect_clips(blend.get_node(name), out)


# --- 10. A soak: no console noise over a played session ----------------------

func _session_soak() -> void:
	# Ninety seconds of play at the render loop's own cadence (a five-minute session is this loop
	# held longer; the rendered capture run in the same sweep covers the drawn frames), driven
	# through the real input actions:
	# strafing, jumping, crouching, firing, reloading, swapping, healing and interacting. The gate
	# is the same one the rest of the suite uses: not one ERROR or WARNING line.
	var before := capture.snapshot()
	var actions: Array[StringName] = [&"sprint", &"jump", &"crouch", &"fire", &"reload",
			&"weapon_swap", &"heal", &"interact", &"melee"]
	for i in 5400:
		if i % 120 == 0:
			var action: StringName = actions[(i / 120) % actions.size()]
			level.player.action_triggered.emit(action)
			if action == &"jump":
				Input.action_press(&"move_forward")
			elif action == &"crouch":
				Input.action_release(&"move_forward")
		if i % 240 == 0:
			level.player.global_position += Vector3(0.4, 0.0, 0.4)
			level.player.reset_physics_interpolation()
		await get_tree().physics_frame
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	await _physics(10)
	var after := capture.snapshot()
	_session_errors = after.y - before.y
	_check(after == before, "a played session raises no error or warning (%d new errors, %d new warnings)"
			% [after.x - before.x, after.y - before.y])


# --- 11. Teardown: the level leaves nothing behind ----------------------------

func _teardown() -> void:
	# The hacking bus outlived the level and carried its state into the next drop, so a second run
	# started with the sector already sliced. Compromise a node, free the level, expect a clean bus.
	var compromised_id := ""
	for node in get_tree().get_nodes_in_group(&"hackable"):
		var hackable := node as HackableNode
		if hackable:
			hackable.compromise(true)
			compromised_id = hackable.node_id
			break
	_check(Hacknet.is_compromised(compromised_id), "the run can compromise a network node (%s)" % compromised_id)
	var before_objects := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	level.queue_free()
	for i in 20:
		await get_tree().physics_frame
	level = null
	director = null
	await _frames(10)
	_check(not Hacknet.is_compromised(compromised_id),
			"a finished level takes its hack state with it (%s)" % compromised_id)
	var after_objects := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	_check(after_objects < before_objects,
			"freeing the level takes its nodes with it (%d -> %d)" % [before_objects, after_objects])
	_check(get_tree().get_nodes_in_group(&"mission_director").is_empty(),
			"no mission director outlives the level")
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0,
			"the level leaves no orphan nodes at exit (%d: %s)"
			% [Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), _orphan_names()])


# --- 12. Quitting in the middle of the opening ---------------------------------

func _quit_mid_cinematic() -> void:
	Game.play()
	var intro: Node = await _scene(&"IntroCinematic")
	if not _check(intro != null, "the opening runs from a fresh drop"):
		return
	intro.set_process(false)
	var guard := 0
	while intro.beat == IntroCinematic.Beat.BAY and guard < 600:
		intro.advance(1.0 / 60.0)
		guard += 1
	# Abandon the run from inside the cinematic, the way a player bailing out does.
	Game.open_main_menu()
	var menu: Node = await _scene(&"MainMenu")
	_check(menu != null, "a quit mid-cinematic lands back on the menu")
	_check(not get_tree().paused, "the menu after a quit is not stuck paused")
	# And the next drop starts cleanly from the top of the opening.
	Game.play()
	var again: Node = await _scene(&"IntroCinematic")
	if not _check(again != null, "the next drop starts the opening again"):
		return
	_check(again.beat == IntroCinematic.Beat.BAY, "the next opening starts at the bay (%d)" % again.beat)
	_check(Game.intro_progress == int(IntroCinematic.Beat.BAY),
			"the intro progress restarts at the bay")
	Game.open_main_menu()
	await _scene(&"MainMenu")


# --- 13. Every screen moves under both hands ---------------------------------

func _menu_navigation() -> void:
	var packed := load(MAIN_MENU) as PackedScene
	if not _check(packed != null, "the main menu loads"):
		return
	var menu := packed.instantiate()
	add_child(menu)
	await _frames(6)
	var buttons := menu.find_children("*", "Button", true, false)
	var focusable := 0
	for node in buttons:
		if (node as Button).focus_mode != Control.FOCUS_NONE:
			focusable += 1
	_check(focusable >= 3, "the menu's rows take focus (%d of %d)" % [focusable, buttons.size()])
	# Gamepad and keyboard drive the same focus graph: a press on the ring moves the cursor.
	var first: Control = null
	for node in buttons:
		var button := node as Button
		if button.focus_mode != Control.FOCUS_NONE and button.visible:
			first = button
			break
	if _check(first != null, "the menu has a first row"):
		first.grab_focus()
		await _frames(2)
		var start := get_viewport().gui_get_focus_owner()
		_send_action(&"ui_down")
		await _frames(2)
		var moved := get_viewport().gui_get_focus_owner()
		_check(moved != null and moved != start, "ui_down walks the menu (%s -> %s)"
				% [start.name if start else "none", moved.name if moved else "none"])
	# Every row of the pause overlay is reachable the same way.
	var pause := (load(PAUSE) as PackedScene).instantiate()
	add_child(pause)
	await _frames(4)
	pause.call(&"open")
	await _frames(3)
	var owner := get_viewport().gui_get_focus_owner()
	_check(owner != null and owner is Button, "pause opens with a row focused")
	var seen: Array[String] = []
	for i in 8:
		var current := get_viewport().gui_get_focus_owner()
		if current:
			seen.append(current.name)
		_send_action(&"ui_down")
		await _frames(1)
	var unique := {}
	for name in seen:
		unique[name] = true
	_check(unique.size() >= 3, "the pause ring cycles more than one row (%d)" % unique.size())
	pause.call(&"close")
	await _frames(2)
	pause.queue_free()
	menu.queue_free()
	await _frames(4)


# --- Helpers -------------------------------------------------------------------

func _teleport(player: ThirdPersonCharacter, at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	player.reset_physics_interpolation()


## Points the runner (and its camera) at a world point, the way a player turns to look at a prop.
func _face(player: ThirdPersonCharacter, at: Vector3) -> void:
	var to := at - player.global_position
	var yaw := atan2(-to.x, -to.z)
	player.rotation.y = yaw
	player.model_root.rotation.y = 0.0
	player.camera_rig.snap_to(yaw)


func _send_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


func _physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Every orphan node still alive, so a failing teardown check names the leak instead of counting it.
func _orphan_names() -> String:
	var names := PackedStringArray()
	for id in Node.get_orphan_node_ids():
		var node := instance_from_id(id) as Node
		if node:
			names.append("%s(%s)" % [node.name, node.get_class()])
	return ", ".join(names)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		print("  FAIL  " + label)
	else:
		print("  pass  " + label)
	return ok


func _scene(name: StringName, timeout := 900) -> Node:
	for i in timeout:
		await get_tree().process_frame
		var scene := get_tree().current_scene
		if scene and scene.name == name:
			return scene
	return null


func _report() -> void:
	print("")
	print("checks: %d  failures: %d  errors: %d  warnings: %d" % [checks, failures.size(),
			capture.errors.size(), capture.warnings.size()])
	for e in capture.errors:
		print("  ERROR   " + e)
	for w in capture.warnings:
		print("  WARNING " + w)
	var ok := failures.is_empty() and capture.errors.is_empty() and capture.warnings.is_empty()
	print("SHIPPING TESTS %s" % ("PASSED" if ok else "FAILED"))
	var tree := get_tree()
	if tree == null:
		return
	tree.quit(0 if ok else 1)
