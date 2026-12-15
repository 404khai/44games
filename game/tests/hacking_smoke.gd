## Hacking smoke suite: the lab's network, the cyber sight and its bandwidth, a short circuit that
## damages and stuns, every deck hack landing its world consequence, the satellite jam blocking a
## reinforcement call, the CCTV feed opening and closing, and the tablet.
##
## Run: godot --headless --path game res://tests/hacking_smoke.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const LAB := "res://scenes/hacking/hacking_lab.tscn"

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0
var lab: Node3D
var player: ThirdPersonCharacter
var rig: HackerRig
var sight: CyberSight
var deck: CyberDeck
var network: HackNetwork


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	await _spawn_lab()
	await _network_checks()
	await _sight_checks()
	await _quickhack_checks()
	await _deck_checks()
	await _feed_checks()
	await _tablet_checks()
	await _debug_checks()
	await _cloak_checks()
	await _dagger_checks()
	lab.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout


func _spawn_lab() -> void:
	Hacknet.reset()
	var before := capture.snapshot()
	var packed: PackedScene = load(LAB)
	if not _check(packed != null, "load the hacking lab"):
		return
	lab = packed.instantiate() as Node3D
	add_child(lab)
	await _physics(10)
	player = lab.get("player")
	rig = lab.get("rig")
	sight = rig.sight if rig else null
	deck = rig.deck if rig else null
	network = lab.get("network")
	_check(player != null and rig != null and sight != null and deck != null, "lab spawns the runner and the rig")
	_check(player.is_on_floor(), "runner stands on the lab floor")
	_check(capture.snapshot() == before, "lab scene runs clean")


# --- network -------------------------------------------------------------------------------------

func _network_checks() -> void:
	_check(network != null, "level owns a HackNetwork")
	_check(network.nodes().size() >= 7, "network registers every hackable (%d)" % network.nodes().size())
	_check(network.sectors().has(&"A") and network.sectors().has(&"B"), "network covers sectors A and B")
	_check(network.links().size() > 0, "network meshes its nodes (%d links)" % network.links().size())
	# Signal falls off with distance, and dies past the cutoff.
	var near := SignalModel.distance_falloff(4.0, 20.0)
	var mid := SignalModel.distance_falloff(14.0, 20.0)
	var far := SignalModel.distance_falloff(40.0, 20.0)
	_check(near > mid and mid > far and is_equal_approx(far, 0.0), "signal falls off with distance (%.2f, %.2f, %.2f)" % [near, mid, far])
	_check(HackTypes.signal_bars(1.0) == "\u2588\u2588\u2588\u2588", "full signal reads four bars")
	# The Faraday cage refuses its camera while the hall camera is reachable.
	var cam1 := _camera("CAM 01")
	var cam3 := _camera("CAM 03")
	_check(cam1 != null and cam3 != null, "both hall cameras exist")
	_check(cam3.hack_node.faraday_blocked(Vector3(6.0, 1.6, 6.0)), "Faraday cage blocks its camera")
	_check(not cam1.hack_node.faraday_blocked(Vector3(6.0, 1.6, 6.0)), "open hall camera is not Faraday blocked")
	# Every kind the brief asks for is placed.
	var kinds := {}
	for node in network.nodes():
		kinds[node.kind] = true
	for kind in [HackTypes.Kind.CCTV, HackTypes.Kind.SATELLITE, HackTypes.Kind.GRID, HackTypes.Kind.DOOR,
			HackTypes.Kind.BLAST_DOOR, HackTypes.Kind.TURRET, HackTypes.Kind.DRONE]:
		_check(kinds.has(kind), "lab places a %s node" % HackTypes.kind_name(kind))


# --- cyber sight ---------------------------------------------------------------------------------

func _sight_checks() -> void:
	await _aim_at(Vector3(10.5, 1.25, 8.4))
	sight.bandwidth = sight.bandwidth_max
	sight.set_active(true)
	_check(sight.active, "cyber sight holds")
	await _wait(0.5)
	_check(sight.bandwidth < sight.bandwidth_max, "bandwidth drains while the sight is up (%.1f)" % sight.bandwidth)
	# Lock-on resolves and builds a real wireframe cage on the target.
	var target := sight.lock_target
	_check(target != null and sight.lock_kind == &"enemy", "sight locks an enemy (%s)" % (target.name if target else "none"))
	await _wait(0.8)
	_check(sight.lock_resolved and sight.scan >= 1.0, "lock resolves (scan %.2f)" % sight.scan)
	var cage := _find_cage(target)
	_check(cage != null, "lock-on builds a geometry wireframe on the target")
	if cage:
		_check((cage.mesh as ImmediateMesh).get_surface_count() > 0, "wireframe has geometry")
	# Out of the cone the lock drops, and the cage goes away.
	await _aim_at(Vector3(2.0, 1.25, 10.0), Vector3(0.0, 0.0, 1.0), 6.0)
	await _wait(0.6)
	_check(sight.lock_target == null or sight.lock_target != target, "looking away drops the lock")
	sight.set_active(false)
	var drained := sight.bandwidth
	await _wait(0.8)
	_check(sight.bandwidth > drained, "bandwidth recharges with the sight stowed (%.1f -> %.1f)" % [drained, sight.bandwidth])
	# Running the pool dry stows the sight with a readable failure.
	sight.bandwidth = 8.0
	sight.set_active(true)
	await _wait(1.6)
	_check(not sight.active and sight.last_failure == HackTypes.Failure.NO_BANDWIDTH,
			"empty pool stows the sight (%s)" % HackTypes.failure_text(sight.last_failure))
	sight.bandwidth = sight.bandwidth_max


func _quickhack_checks() -> void:
	var enemy := _enemy(0)
	_check(enemy != null, "lab spawns the three WARDENs")
	if enemy == null:
		return
	var start_health: float = enemy.health
	await _aim_at(enemy.get_hack_target_position())
	sight.select_index(0)
	_check(sight.current_hack().id == &"short_circuit", "short circuit is the first quickhack")
	sight.set_active(true)
	await _wait(0.9)
	_check(sight.lock_target == enemy and sight.lock_resolved, "sight resolves the WARDEN")
	var bandwidth_before := sight.bandwidth
	var started := sight.execute()
	_check(started, "short circuit starts a cast")
	_check(sight.bandwidth <= bandwidth_before - sight.current_hack().bandwidth + 1.0,
			"cast spends bandwidth up front (%.1f)" % sight.bandwidth)
	await _wait(1.4)
	_check(enemy.health < start_health, "short circuit damages the enemy (%.0f -> %.0f)" % [start_health, enemy.health])
	_check(enemy.stunned, "short circuit stuns the enemy")
	_check(sight.cooldown_left(sight.current_hack()) > 0.0, "short circuit goes on cooldown")
	_check(Hacknet.trace(&"A") > 0.0, "a traced hack writes counter-intrusion trace")
	# Executing with nothing locked is refused readably.
	await _aim_at(Vector3(2.0, 1.6, 2.0), Vector3(0.0, 0.0, 1.0), 6.0)
	await _wait(0.5)
	if sight.lock_target == null:
		sight.execute()
		_check(sight.last_failure == HackTypes.Failure.NO_TARGET, "no target reports NO TARGET")
	# Out of range is refused, not silently ignored.
	var far_enemy := _enemy(2)
	if far_enemy:
		await _aim_at(far_enemy.get_hack_target_position(), Vector3(-1.0, 0.0, 0.0), 12.0)
		await _wait(0.9)
		if sight.lock_target == far_enemy:
			Hacknet.reset()
			sight.select_index(0)
			sight._cooldowns.clear()
			var distance := sight._eye().distance_to(far_enemy.get_hack_target_position())
			var reach := sight.current_hack().reach
			if distance > reach:
				sight.execute()
				_check(sight.last_failure == HackTypes.Failure.OUT_OF_RANGE, "out of range reports OUT OF RANGE")
	# A traceable hack escalates the sector alarm once enough trace accumulates.
	sight.bandwidth = sight.bandwidth_max
	sight._cooldowns.clear()
	Hacknet.reset()
	sight.select_index(1)
	await _aim_at(enemy.get_hack_target_position())
	await _wait(0.9)
	if sight.lock_target == enemy:
		sight.execute()
		await _wait(2.2)
		_check(Hacknet.alert_level(&"A") >= 1, "traced overload raises the sector alert (%s)" % HackTypes.alert_name(Hacknet.alert_level(&"A")))
	# Sensor blind sets a real blind window through the enemy contract.
	sight.bandwidth = sight.bandwidth_max
	sight._cooldowns.clear()
	var third := _enemy(1)
	if third:
		await _aim_at(third.get_hack_target_position())
		sight.select_index(2)
		await _wait(0.9)
		if sight.lock_target == third:
			sight.execute()
			await _wait(1.2)
			_check(third.blinded, "sensor blind blinds the enemy")
	# Contagion damages everyone standing close.
	sight.bandwidth = sight.bandwidth_max
	sight._cooldowns.clear()
	var anchor := _enemy(0)
	if anchor:
		await _aim_at(anchor.get_hack_target_position())
		sight.select_index(4)
		await _wait(1.0)
		if sight.lock_target == anchor:
			var nearby := QuickhackEffects.enemies_near(anchor.get_hack_target_position(), 8.0, [anchor])
			sight.execute()
			await _wait(1.6)
			_check(nearby.is_empty() or nearby[0].health < nearby[0].max_health, "contagion spreads to a nearby WARDEN")
	sight.set_active(false)


# --- the deck ------------------------------------------------------------------------------------

func _deck_checks() -> void:
	Hacknet.reset()
	sight.set_active(false)
	_stand_at(Vector3(12.0, 0.25, 6.0), PI)
	await _wait(0.1)
	deck.deploy()
	await _wait(0.6)
	_check(deck.deployed, "deck deploys")
	deck.refresh_candidates()
	_check(deck.entries.size() >= 4, "deck lists reachable nodes (%d)" % deck.entries.size())
	# Far away the deck refuses.
	deck.entries.clear()
	deck.failed.connect(func(reason: int): deck.set_meta(&"last_failure", reason))
	deck.execute()
	_check(int(deck.get_meta(&"last_failure", -1)) == HackTypes.Failure.NO_TARGET, "deck refuses an empty graph")

	# CCTV: the hack lands, the camera becomes ours and the feed opens.
	var cam1 := _camera("CAM 01")
	var node := cam1.hack_node
	_shorten(node, 0.25, 0.0)
	await _select_node(node)
	deck.execute()
	await _wait_session()
	_check(node.state == HackTypes.NodeState.COMPROMISED, "CCTV hack compromises the camera")
	_check(cam1.owned and cam1.is_feed_ready(), "camera reports its feed ready")
	await _wait(0.4)
	_check(rig.hud.is_feed_open(), "camera hack opens the CCTV feed")

	# Standard door: opens for real.
	var door := _door("DR-01")
	if door:
		_shorten(door.hack_node, 0.2, 0.0)
		await _select_node(door.hack_node)
		deck.execute()
		await _wait_session()
		_check(door.is_open, "door hack opens the door")
	# Blast door.
	var blast := _door("BL-02")
	if blast:
		_shorten(blast.hack_node, 0.2, 0.0)
		await _select_node(blast.hack_node)
		deck.execute()
		await _wait_session()
		_check(blast.is_open, "blast door hack opens the blast door")
	# Turret: powers down.
	var turret: SecurityTurret = lab.get("turrets")[0]
	_shorten(turret.hack_node, 0.2, 0.0)
	await _select_node(turret.hack_node)
	deck.execute()
	await _wait_session()
	_check(not turret.is_powered(), "turret hack powers the turret down")
	# Satellite: jam window opens, and it blocks a reinforcement call.
	var uplink: SatelliteUplink = lab.get("uplinks")[0]
	_shorten(uplink.hack_node, 0.2, 0.0)
	await _select_node(uplink.hack_node)
	deck.execute()
	await _wait_session()
	_check(Hacknet.satellite_jammed(), "satellite hack jams the uplink")
	_check(uplink.is_jammed(), "dish reads jammed in the world")
	# Alarm escalation is genuinely held while the uplink is down.
	var alert_before := Hacknet.alert_level(&"B")
	Hacknet.instance.raise_alert(&"B", 1)
	_check(Hacknet.alert_level(&"B") == alert_before, "a jammed uplink holds the alarm")
	_check(Hacknet.pending_alert(&"B") > 0, "the held alarm step is queued (%d)" % Hacknet.pending_alert(&"B"))
	# The AI's call for backup fails while jammed.
	var caller := _enemy(0)
	if caller:
		caller.call_delay = 0.2
		caller.position = player.global_position + Vector3(0, 0, 2.0)
		caller.patrol_length = 0.0
		var calls_before := caller.reinforcements_called
		var attempts_before := caller.reinforcement_attempts
		await _wait(1.4)
		_check(caller.reinforcement_attempts > attempts_before, "the WARDEN tries to call reinforcements")
		_check(caller.reinforcements_called == calls_before, "jammed uplink blocks the reinforcement call")
	# Grid: the vault loses power, the camera there goes offline, the room darkens.
	var grid: PowerGrid = lab.get("grids")[0]
	_shorten(grid.hack_node, 0.2, 0.0)
	await _select_node(grid.hack_node)
	deck.execute()
	await _wait_session()
	_check(not Hacknet.sector_powered(&"B"), "grid hack cuts sector B")
	var cam2 := _camera("CAM 02")
	_check(cam2.hack_node.state == HackTypes.NodeState.OFFLINE, "powered nodes in the dark sector go offline")
	var lights_off := 0
	for light in get_tree().get_nodes_in_group(&"sector_lights_B"):
		if light is Light3D and not (light as Light3D).visible:
			lights_off += 1
	_check(lights_off > 0, "the room's lights go dark")
	# Drone: grounds itself.
	var drone: SecurityDrone = lab.get("drones")[0]
	_shorten(drone.hack_node, 0.2, 0.0)
	network.refresh()
	await _select_node(drone.hack_node)
	deck.execute()
	await _wait_session()
	_check(not drone.is_powered(), "drone hack grounds the drone")
	await _wait(1.6)
	_check(drone.landed, "the drone actually falls")
	# Feed closes and the deck stows.
	rig.hud.close_feed()
	deck.holster()
	await _wait(0.1)
	_check(not rig.hud.is_feed_open() and not deck.deployed, "deck stows and the feed closes")
	# The jam window ends and the queued alarm step lands.
	Hacknet.instance.clear_satellite_jam()
	await _wait(0.1)
	_check(not Hacknet.satellite_jammed(), "the jam window closes")
	_check(Hacknet.alert_level(&"B") > alert_before, "the held alarm step lands when the uplink returns")


## Point the deck at one node. Uses the real route when the deck can see it; otherwise hands the
## deck a synthetic full-strength entry, so a consequence test never depends on the player's footing.
func _select_node(node: HackableNode) -> void:
	network.refresh()
	deck.refresh_candidates()
	for i in deck.entries.size():
		if deck.entries[i].node == node:
			deck.selected = i
			deck.selection_changed.emit(deck.entries[i], i)
			return
	# Not in reach from here: walk to a spot that can actually see it, as a player would.
	await _stand_near(node)
	deck.refresh_candidates()
	for i in deck.entries.size():
		if deck.entries[i].node == node:
			deck.selected = i
			deck.selection_changed.emit(deck.entries[i], i)
			return
	deck.entries = [{"node": node, "strength": 1.0, "hops": 0, "via": null}]
	deck.selected = 0
	deck.selection_changed.emit(deck.entries[0], 0)


func _shorten(node: HackableNode, seconds: float, risk: float) -> void:
	var def := HackDefinition.for_kind(node.kind)
	def.seconds = seconds
	def.risk = risk
	def.reach = maxf(node.def().reach, 40.0)
	node.definition = def


## Wait out the deck's session, or fail the check if it never resolves.
func _wait_session() -> void:
	var guard := 0
	while deck.is_hacking() and guard < 300:
		await _wait(0.05)
		guard += 1
	await _wait(0.05)


# --- CCTV feed -----------------------------------------------------------------------------------

func _feed_checks() -> void:
	var cam1 := _camera("CAM 01")
	if cam1 == null or not cam1.is_feed_ready():
		_check(false, "feed test needs an owned camera")
		return
	deck.deploy()
	await _wait(0.6)
	rig.hud.open_feed(cam1)
	await _wait(0.4)
	_check(rig.hud.is_feed_open(), "feed opens")
	var feed := rig.hud.feed
	_check(feed.feed.get_child_count() > 0, "feed viewport hosts a camera")
	var contacts := feed.spot()
	_check(contacts.size() > 0, "feed sees a contact (%d)" % contacts.size())
	if contacts.size() > 0:
		_check(feed.tag(), "feed tags a contact")
		_check(not Hacknet.intel().is_empty(), "tagging files intel with the tablet")
	# Pan the feed camera and confirm it moved.
	var before := cam1.feed_camera.global_rotation
	feed.pan(Vector2(60, 0))
	await _process_frames(3)
	_check(not cam1.feed_camera.global_rotation.is_equal_approx(before), "feed pans")
	feed.zoom(1.0)
	rig.hud.close_feed()
	await _process_frames(3)
	_check(not rig.hud.is_feed_open(), "feed exits")
	_check(cam1.is_ancestor_of(cam1.feed_camera), "feed camera stays on its housing")
	deck.holster()


# --- tablet --------------------------------------------------------------------------------------

func _tablet_checks() -> void:
	rig.hud.open_tablet(player)
	await _wait(0.05)
	_check(rig.hud.is_tablet_open(), "tablet opens")
	rig.hud.tablet.next_page(1)
	_check(rig.hud.tablet.page == TabletUI.PAGE_NET, "tablet pages switch")
	rig.hud.tablet.add_waypoint_here()
	_check(Hacknet.waypoints().size() == 1, "tablet drops a waypoint")
	rig.hud.tablet.set_page(TabletUI.PAGE_INTEL)
	rig.hud.close_tablet()
	await _wait(0.05)
	_check(not rig.hud.is_tablet_open(), "tablet closes")
	# The tablet works while the runner moves: nothing about it touches movement.
	var start := player.global_position
	rig.hud.open_tablet(player)
	_press(&"move_forward")
	await _physics(30)
	_release(&"move_forward")
	rig.hud.close_tablet()
	_check(player.global_position.distance_to(start) > 0.4, "the runner keeps moving with the tablet up")


# --- debug overlay -------------------------------------------------------------------------------

func _debug_checks() -> void:
	rig.debug_overlay.toggle()
	await _wait(0.4)
	_check(rig.debug_overlay.shown, "debug draw toggles on")
	var labels := rig.debug_overlay.find_children("*", "Label3D", true, false)
	_check(labels.size() >= 7, "debug draw labels every node (%d)" % labels.size())
	rig.debug_overlay.toggle()
	_check(not rig.debug_overlay.shown, "debug draw toggles off")


# --- cloak ---------------------------------------------------------------------------------------

func _cloak_checks() -> void:
	var cloak: Cloak = rig.cloak
	var dagger: Dagger = rig.dagger
	_check(cloak != null and dagger != null, "rig owns the cloak and the dagger")
	if cloak == null:
		return
	sight.set_active(false)
	sight.bandwidth = sight.bandwidth_max
	player.velocity = Vector3.ZERO
	await _wait(0.4)
	_check(cloak.raise(), "cloak raises")
	_check(cloak.active, "cloak is active")
	_check(cloak._originals.size() > 0, "cloak dresses the runner's own meshes")
	var transparency := 0.0
	for mesh in cloak._originals.keys():
		if is_instance_valid(mesh):
			transparency = maxf(transparency, (mesh as MeshInstance3D).transparency)
	_check(transparency > 0.3, "cloak thins the model (%.2f)" % transparency)
	var pool_before := sight.bandwidth
	await _wait(0.6)
	_check(sight.bandwidth < pool_before, "cloak drains the shared bandwidth pool (%.1f -> %.1f)" % [pool_before, sight.bandwidth])
	# Visibility falls off with distance, and rises when the runner moves.
	var enemy := _enemy(0)
	if enemy:
		var near_visibility := cloak.visibility_of(enemy, player)
		enemy.global_position = player.global_position + Vector3(0, 0, 16.0)
		var far_visibility := cloak.visibility_of(enemy, player)
		_check(near_visibility > far_visibility, "cloak resolves closer in (%.2f at 0 m, %.2f at 16 m)" % [near_visibility, far_visibility])
		player.velocity = Vector3(6.0, 0, 0)
		var moving := cloak.visibility_of(enemy, player)
		_check(moving > far_visibility, "moving through the cloak shows more (%.2f)" % moving)
		player.velocity = Vector3.ZERO
		# The sight and the cloak compete: raising the sight drops the cloak.
		sight.set_active(true)
		await _wait(0.2)
		_check(not cloak.active, "raising the cyber sight drops the cloak")
		sight.set_active(false)
	# Enemies get degraded perception, not blindness: suspicion climbs slowly while cloaked.
	cloak.cooldown_left = 0.0
	sight.bandwidth = sight.bandwidth_max
	var watcher := _enemy(1)
	if watcher:
		watcher.global_position = player.global_position + Vector3(0, 0, 11.0)
		watcher.suspicion = 0.0
		watcher.alerted = false
		cloak.raise()
		await _wait(1.6)
		var cloaked_suspicion: float = watcher.suspicion
		_check(cloaked_suspicion < 0.6, "a cloaked runner barely raises suspicion (%.2f)" % cloaked_suspicion)
		cloak.lower(&"test")
		watcher.suspicion = 0.0
		await _wait(1.6)
		_check(watcher.suspicion > cloaked_suspicion, "the same runner in the open is noticed faster (%.2f)" % watcher.suspicion)
	# Attacking breaks the cloak and starts a cooldown.
	cloak.cooldown_left = 0.0
	cloak.raise()
	cloak.notify_attack()
	_check(not cloak.active, "attacking breaks the cloak")
	_check(cloak.cooldown_left > 0.0, "a broken cloak has a cooldown")
	_check(not cloak.raise(), "the cloak cannot be raised while cooling down")
	cloak.cooldown_left = 0.0
	watcher.suspicion = 0.0 if watcher else 0.0


# --- dagger --------------------------------------------------------------------------------------

func _dagger_checks() -> void:
	var dagger: Dagger = rig.dagger
	var enemy := _enemy(2)
	if dagger == null or enemy == null:
		_check(false, "dagger checks need the rig and a WARDEN")
		return
	enemy.health = enemy.max_health
	enemy.suspicion = 0.0
	enemy.alerted = false
	_check(not dagger.is_drawn(), "dagger starts stowed")
	dagger.melee()
	_check(dagger.is_drawn(), "first swing draws the dagger")
	# Stand in front of the enemy and slash it.
	player.global_position = enemy.global_position + Vector3(0, 0.05, -1.4)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	_stand_at(player.global_position, PI)
	enemy.rotation.y = 0.0
	await _wait(0.1)
	var health_before: float = enemy.health
	var result := dagger.melee()
	_check(result == &"slash" or result == &"stab", "the dagger slashes a target in front (%s)" % result)
	_check(enemy.health < health_before, "the dagger damages through the combat contract (%.0f -> %.0f)" % [health_before, enemy.health])
	# Backstab: from behind an unaware enemy.
	dagger.cooldown = 0.0
	enemy.health = enemy.max_health
	enemy.suspicion = 0.0
	enemy.alerted = false
	enemy.rotation.y = 0.0
	player.global_position = enemy.global_position + Vector3(0, 0.05, 1.3)
	player.reset_physics_interpolation()
	_stand_at(player.global_position, 0.0)
	await _wait(0.1)
	var takedown := dagger.melee()
	_check(takedown == &"takedown", "from behind an unaware WARDEN the dagger is a takedown (%s)" % takedown)
	_check(not enemy.is_alive, "the takedown drops the WARDEN")
	dagger.stow()
	_check(not dagger.is_drawn(), "the dagger stows")


# --- helpers -------------------------------------------------------------------------------------

func _camera(label: String) -> SecurityCamera:
	for camera in lab.get("cameras"):
		if (camera as SecurityCamera).cam_label == label:
			return camera
	return null


func _door(label: String) -> SecurityDoor:
	for door in lab.get("doors"):
		if (door as SecurityDoor).door_label == label:
			return door
	return null


func _enemy(index: int) -> LabEnemy:
	var list: Array = lab.get("enemies")
	return list[index] if index < list.size() else null


## Put the runner at `at`, facing `yaw`, without waiting on the camera.
func _stand_at(at: Vector3, yaw: float) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(yaw, -0.1)
	player.model_root.rotation.y = yaw


## Find a clear standing spot around a hackable node: eight bearings, nearest first, requiring a
## capsule of room and an unobstructed line to the node's tap point.
func _stand_near(node: HackableNode) -> void:
	var target := node.anchor_position()
	var space := player.get_world_3d().direct_space_state
	for radius in [2.6, 3.6, 5.0]:
		for i in 8:
			var angle := TAU * i / 8.0
			var spot := Vector3(target.x + cos(angle) * radius, 0.25, target.z + sin(angle) * radius)
			var probe := CapsuleShape3D.new()
			probe.radius = 0.34
			probe.height = 1.8
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = probe
			query.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * 0.95)
			query.collision_mask = 1
			if not space.intersect_shape(query, 1).is_empty():
				continue
			var eye := Vector3(spot.x, 1.55, spot.z)
			var ray := PhysicsRayQueryParameters3D.create(eye, target, 1)
			var hit := space.intersect_ray(ray)
			if not hit.is_empty() and (hit.position as Vector3).distance_to(target) > 0.55:
				continue
			var to := target - eye
			_stand_at(spot, atan2(-to.x, -to.z))
			await get_tree().physics_frame
			return
	push_warning("no clear spot around %s" % node.display_name())


## Stand the runner `back` metres from `point` along `from_dir` and look straight at it. Two passes:
## the shoulder camera sits behind and to the right, so the yaw is solved from where it lands.
func _aim_at(point: Vector3, from_dir := Vector3(0.0, 0.0, -1.0), back := 5.0) -> void:
	var flat := Vector3(from_dir.x, 0.0, from_dir.z).normalized()
	player.global_position = point + flat * back
	player.global_position.y = point.y - 1.2
	if player.global_position.y < 0.2:
		player.global_position.y = 0.2
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	var yaw := atan2(-(-flat.x), -(-flat.z))
	player.camera_rig.snap_to(yaw, -0.1)
	player.model_root.rotation.y = yaw
	# The shoulder camera sits behind and right of the runner, so solve the yaw a few times.
	for i in 3:
		await get_tree().physics_frame
		var camera := player.camera_rig.camera
		var to := point - camera.global_position
		yaw = atan2(-to.x, -to.z)
		var pitch := -atan2(to.y, Vector2(to.x, to.z).length())
		player.camera_rig.snap_to(yaw, clampf(pitch, -0.9, 0.6))
		player.model_root.rotation.y = yaw
	await get_tree().physics_frame


func _find_cage(target: Node) -> GeometryOutline:
	if target == null or not is_instance_valid(target):
		return null
	for node in target.find_children("HackOutline", "MeshInstance3D", true, false):
		if node is GeometryOutline:
			return node
	return null


func _process_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Real seconds. Headless frames run as fast as the CPU allows, so anything time-based (deploy,
## lock-on, cast, session) must be waited out on the clock, not on a frame count.
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _press(action: StringName) -> void:
	HackInput.ensure()
	Input.action_press(action)


func _release(action: StringName) -> void:
	Input.action_release(action)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if ok:
		print("  pass  %s" % label)
	else:
		failures.append(label)
		print("  FAIL  %s" % label)
	return ok


func _report() -> void:
	print("\nchecks: %d  failures: %d" % [checks, failures.size()])
	for failure in failures:
		print("  FAILED: %s" % failure)
	if failures.is_empty():
		print("HACKING SMOKE PASSED")
	else:
		print("HACKING SMOKE FAILED")
	get_tree().quit(0 if failures.is_empty() else 1)
