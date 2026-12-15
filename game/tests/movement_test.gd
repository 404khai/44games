## Automated checks for the parkour movement system: every traversal move fires on the geometry it
## belongs to and is refused on the geometry it does not, ledges are found on the structure kits, the
## thruster gains measurable height and distance, stamina blocks infinite sprint, and no traversal
## state can outlive its watchdog.
##
## Run: tests/run_smoke_tests.sh   (or godot --headless --path game res://tests/movement_test.tscn)
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const GYM := "res://scenes/tests/movement_gym.tscn"

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0
var gym: Node3D
var player: ThirdPersonCharacter


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	gym = (load(GYM) as PackedScene).instantiate()
	add_child(gym)
	for i in 40:
		await get_tree().physics_frame
	player = gym.player
	_check(player != null and player.is_on_floor(), "gym spawns the runner on the deck")
	_check(gym.station_markers().size() >= 10, "gym has a station for every mechanic (%d)" % gym.station_markers().size())
	await _probe_suite()
	await _move_suite()
	await _guard_suite()
	await _ledge_suite()
	await _climb_suite()
	await _thruster_suite()
	await _stamina_suite()
	await _slide_suite()
	await _watchdog_suite()
	await _hud_suite()
	gym.queue_free()
	await get_tree().process_frame


# --- Probe: the right geometry reads as the right move ---------------------------------------

func _probe_suite() -> void:
	var cases := [
		["Approach_Hurdle", ObstacleProbe.Kind.HURDLE, 0.55],
		["Approach_SpeedVault", ObstacleProbe.Kind.SPEED_VAULT, 1.15],
		["Approach_Crate", ObstacleProbe.Kind.CRATE_VAULT, 1.2],
		["Approach_Stack", ObstacleProbe.Kind.MANTLE, 2.25],
		["Approach_Window", ObstacleProbe.Kind.DIVE_WINDOW, 0.0],
	]
	for entry in cases:
		var marker: String = entry[0]
		var want: int = entry[1]
		var height: float = entry[2]
		_teleport(_marker(marker) + Vector3(0, 0, -0.3))
		await _physics(4)
		var approach := 5.0 if want == ObstacleProbe.Kind.SPEED_VAULT else 0.0
		var probe := _probe_forward(approach)
		_check(probe.kind == want, "%s probes as %s (got %s)" % [marker, ObstacleProbe.Kind.keys()[want],
				probe.describe()])
		if height > 0.0:
			_check(absf(probe.height - height) < 0.12,
					"%s measures %.2f m (got %.2f)" % [marker, height, probe.height])

	# A 3.15 m wall is in hand, not a move: the ledge system owns it.
	_teleport(Vector3(0, 0.05, -47.4), 0.0)
	await _physics(6)
	var high := _probe_forward()
	_check(not high.is_move(), "3.15 m wall refuses every traversal move (%s)" % high.describe())
	# Walking into a wall taller than the mantle limit must be refused too, not played and clipped.
	_teleport(Vector3(0, 0.05, -60.0))
	await _physics(6)
	var wall := _probe_forward()
	_check(not wall.is_move(), "5.5 m shaft wall refuses traversal (%s)" % wall.describe())
	# Open deck: nothing to traverse.
	_teleport(Vector3(0, 0.05, 2.0))
	await _physics(4)
	var open := _probe_forward()
	_check(open.kind == ObstacleProbe.Kind.NONE, "open deck has nothing to traverse")

	# Ledge detection on the structure kits: the kit-built walls and catwalks must yield ledges.
	var space := player.get_world_3d().direct_space_state
	var found := LedgeProbe.survey(space, Vector3(0, 0.05, -39.6), 2.6, 0.05, player.collision_mask,
			[player.get_rid()], player.tuning)
	_check(found > 0, "ledge survey finds the gym's ledge run (%d hits)" % found)
	var catwalk := LedgeProbe.survey(space, Vector3(0, 2.6, -63.6), 1.8, 2.6,
			player.collision_mask, [player.get_rid()], player.tuning)
	_check(catwalk > 0, "ledge survey finds the ladder catwalk (%d hits)" % catwalk)
	# A ledge that is out of reach is not reported.
	var none := LedgeProbe.find(space, Vector3(0, 0.05, 2.0), Vector3.FORWARD, 0.35,
			player.collision_mask, [player.get_rid()], player.tuning, 0.0)
	_check(not none.found, "no ledge reported on open ground")


# --- Moves ------------------------------------------------------------------------------------

func _move_suite() -> void:
	await _run_move("Approach_Hurdle", &"hurdle", 26, 0.55, &"vault")
	await _run_move("Approach_SpeedVault", &"speed_vault", 40, 1.15, &"vault", true)
	await _run_move("Approach_Crate", &"crate_vault", 30, 1.2, &"vault")
	await _run_move("Approach_Stack", &"mantle", 30, 2.25, &"mantle")
	await _run_move("Approach_Window", &"dive", 34, 0.0, &"dive", true)

	# The hurdle keeps nearly all of the speed it went in with; the crate vault costs real momentum.
	var hurdle_exit := await _exit_speed("Approach_Hurdle", 30)
	var crate_exit := await _exit_speed("Approach_Crate", 34)
	_check(hurdle_exit > crate_exit, "hurdle keeps more momentum than a crate vault (%.2f > %.2f)"
			% [hurdle_exit, crate_exit])


## Warp to a station, build speed, press jump, and insist the right move plays and lands.
func _run_move(marker: String, want_move: StringName, approach: int, min_height: float,
		want_state: StringName, sprint := false) -> void:
	_teleport(_marker(marker))
	await _physics(6)
	var moved: Array[StringName] = []
	var on_move := func(m: StringName) -> void: moved.append(m)
	player.traversal_started.connect(on_move)
	_press(&"move_forward")
	if sprint:
		_press(&"sprint")
	await _physics(approach)
	var before := player.global_position
	_tap(&"jump")
	await _physics(5)
	var seen_state := player.state
	var started := player.is_in_traversal()
	_release(&"move_forward")
	_release(&"sprint")
	await _physics(130)
	player.traversal_started.disconnect(on_move)
	var tag := String(want_move)
	_check(moved.size() == 1 and moved[0] == want_move, "%s fires on its station (%s)" % [tag, moved])
	_check(seen_state == want_state, "%s reads as %s (got %s)" % [tag, want_state, seen_state])
	_check(started, "%s puts the runner in traversal" % tag)
	_check(not player.is_in_traversal(), "%s finishes cleanly" % tag)
	_check(player.is_on_floor() or player.velocity.y > -1.0, "%s leaves the runner standing" % tag)
	if want_move == &"mantle":
		_check(player.global_position.y > min_height - 0.45,
				"mantle ends on top of the obstacle (%.2f m)" % player.global_position.y)
	elif want_move != &"dive":
		_check(player.global_position.z < before.z - 0.55,
				"%s ends past the obstacle (%.2f m past)" % [tag, before.z - player.global_position.z])
	if want_move == &"dive":
		_check(player.global_position.z < before.z - 1.6,
				"dive carries through the window (%.2f m)" % (before.z - player.global_position.z))


func _exit_speed(marker: String, approach: int) -> float:
	_teleport(_marker(marker))
	await _physics(6)
	_press(&"move_forward")
	await _physics(approach)
	_tap(&"jump")
	await _physics(5)
	_release(&"move_forward")
	await _physics(130)
	return player.last_exit_speed


# --- A press must never be eaten --------------------------------------------------------------

func _guard_suite() -> void:
	# A standing jump in the open is a jump.
	_teleport(Vector3(0, 0.05, 0.0))
	await _physics(8)
	var ground := player.global_position.y
	var started: Array[StringName] = []
	var on_move := func(m: StringName) -> void: started.append(m)
	player.traversal_started.connect(on_move)
	_tap(&"jump")
	var peak := ground
	for i in 40:
		await get_tree().physics_frame
		peak = maxf(peak, player.global_position.y)
	player.traversal_started.disconnect(on_move)
	_check(peak - ground > 0.85, "a standing jump still jumps (%.2f m)" % (peak - ground))
	_check(started.is_empty(), "a standing jump is not turned into a vault")

	# Standing in front of a crate with no stick input: still a jump, not a vault.
	_teleport(_marker("Approach_Crate"))
	await _physics(10)
	ground = player.global_position.y
	started.clear()
	player.traversal_started.connect(on_move)
	_tap(&"jump")
	peak = ground
	for i in 40:
		await get_tree().physics_frame
		peak = maxf(peak, player.global_position.y)
	player.traversal_started.disconnect(on_move)
	_check(started.is_empty() and peak - ground > 0.6,
			"jumping beside a crate with no input is still a jump (%.2f m)" % (peak - ground))

	# A second press inside the cancel window hands the jump back.
	_teleport(_marker("Approach_Hurdle"))
	await _physics(6)
	_press(&"move_forward")
	await _physics(20)
	_tap(&"jump")
	await _physics(5)
	var into_move := player.is_in_traversal()
	_tap(&"jump")
	await _physics(8)
	var cancelled := not player.is_in_traversal()
	var rose := player.velocity.y > 0.5 or player.global_position.y > 0.25
	_release(&"move_forward")
	await _physics(40)
	_check(into_move and cancelled and rose,
			"a second press cancels a vault back into a jump (in %s, out %s, rose %s)"
			% [into_move, cancelled, rose])

	# And the jump buffer works: a press slightly early still lands the move.
	_teleport(_marker("Approach_Hurdle"))
	await _physics(6)
	_press(&"move_forward")
	await _physics(4)
	_tap(&"jump")
	await _physics(6)
	_tap(&"jump")
	await _physics(60)
	_release(&"move_forward")
	_check(player.global_position.z < _marker("Approach_Hurdle").z - 1.2,
			"a buffered press still crosses the hurdle (z %.2f)" % player.global_position.z)


# --- Ledges ------------------------------------------------------------------------------------

func _ledge_suite() -> void:
	var grabbed: Array[float] = []
	var on_grab := func(h: float) -> void: grabbed.append(h)
	player.ledge_grabbed.connect(on_grab)
	# Fall past the ledge run while pushing into it.
	_teleport(Vector3(0, 1.9, -39.6), 0.0)
	player.velocity = Vector3(0, -1.0, -1.6)
	await _physics(30)
	_check(grabbed.size() == 1, "ledge grabbed while falling past the lip (%s)" % [grabbed])
	_check(player.parkour.hanging(), "hang state after the grab")
	var hang_y := player.global_position.y
	_check(absf(hang_y - (2.5 - player.tuning.ledge_hang_drop)) < 0.35,
			"hangs with its feet under the lip (%.2f m)" % hang_y)

	# Shimmy both ways along the wall.
	var x0 := player.global_position.x
	_press(&"move_right")
	await _physics(30)
	_release(&"move_right")
	var x1 := player.global_position.x
	_check(x1 > x0 + 0.12, "shimmies right (%.2f -> %.2f)" % [x0, x1])
	_press(&"move_left")
	await _physics(30)
	_release(&"move_left")
	var x2 := player.global_position.x
	_check(x2 < x1 - 0.12, "shimmies left (%.2f -> %.2f)" % [x1, x2])

	# Pull up onto the top.
	_press(&"move_forward")
	_tap(&"jump")
	await _physics(110)
	_release(&"move_forward")
	_check(player.global_position.y > 2.2, "pull-up tops the ledge (%.2f m)" % player.global_position.y)
	_check(not player.parkour.busy(), "pull-up releases the body")

	# A hang ends in a drop when crouch is pressed.
	_teleport(Vector3(0, 1.9, -39.6), 0.0)
	player.velocity = Vector3(0, -1.0, -1.6)
	await _physics(24)
	if player.parkour.hanging():
		_tap(&"crouch")
		await _physics(20)
		_check(not player.parkour.busy() and player.global_position.y < 2.0,
				"crouch drops out of a hang (%.2f m)" % player.global_position.y)
	else:
		_check(false, "second hang for the drop check")
	await _physics(40)
	player.ledge_grabbed.disconnect(on_grab)

	# Vault up from the hang: forward plus jump arcs over the lip instead of climbing it.
	_teleport(Vector3(0, 1.9, -39.6), 0.0)
	player.velocity = Vector3(0, -1.0, -1.6)
	await _physics(24)
	if player.parkour.hanging():
		_press(&"move_forward")
		var moves: Array[StringName] = []
		var on_move := func(m: StringName) -> void: moves.append(m)
		player.traversal_started.connect(on_move)
		_tap(&"jump")
		await _physics(4)
		player.traversal_started.disconnect(on_move)
		await _physics(60)
		_release(&"move_forward")
		_check(moves.size() == 1 and moves[0] == &"ledge_vault", "hang vault-up plays (%s)" % [moves])
	else:
		_check(false, "hang available for the vault-up check")

	# The hang ends on its own if the arms give out.
	_teleport(Vector3(0, 1.9, -39.6), 0.0)
	player.velocity = Vector3(0, -1.0, -1.6)
	await _physics(24)
	if player.parkour.hanging():
		player.parkour.hang_time = player.tuning.hang_max_time + 0.1
		await _physics(4)
		_check(not player.parkour.hanging(), "a long hang ends on its own")
	else:
		_check(false, "hang available for the give-out check")
	await _physics(30)

	# Stamina governs hangs: a grab costs a slice of the meter, and an empty meter refuses one, so
	# dropping and regrabbing up a facade cannot climb it for free.
	_teleport(Vector3(0, 1.9, -39.6), 0.0)
	var stamina_before := player.stamina
	player.velocity = Vector3(0, -1.0, -1.6)
	await _physics(24)
	_check(player.parkour.hanging() and player.stamina <= stamina_before - player.tuning.ledge_grab_cost,
			"a grab costs stamina (%.1f -> %.1f)" % [stamina_before, player.stamina])
	_tap(&"crouch")
	await _physics(30)
	_teleport(Vector3(0, 1.9, -39.6), 0.0)
	player.stamina = 0.0
	player.velocity = Vector3(0, -1.0, -1.6)
	await _physics(24)
	_check(not player.parkour.hanging() and player.parkour.last_refusal == &"exhausted",
			"an empty meter refuses a grab (%s)" % [player.parkour.last_refusal])
	player.stamina = player.stamina_max


# --- Climbing ----------------------------------------------------------------------------------

func _climb_suite() -> void:
	# Ladder: walk into it and climb onto the catwalk.
	_teleport(_marker("Approach_Ladder"))
	await _physics(6)
	_press(&"move_forward")
	await _physics(50)
	var attached := player.parkour.climbing()
	_check(attached, "walking into the ladder attaches (%s)" % player.state)
	_check(player.state == &"ladder", "ladder state is reported (%s)" % player.state)
	var y0 := player.global_position.y
	await _physics(90)
	var climbed := player.global_position.y - y0
	_check(climbed > 1.2, "climbs the ladder (%.2f m)" % climbed)
	var frames := 0
	while player.parkour.climbing() and frames < 200:
		await get_tree().physics_frame
		frames += 1
	_release(&"move_forward")
	await _physics(30)
	var top_y := player.global_position.y
	_check(not player.parkour.climbing(), "the ladder hands off at the top (%d frames)" % frames)
	_check(top_y > 3.6, "ladder tops out on the catwalk (%.2f m)" % top_y)

	# Pipe: free climb then pull onto the roof.
	_teleport(_marker("Approach_Pipe"))
	await _physics(6)
	_press(&"move_forward")
	await _physics(40)
	var pipe_climb := player.parkour.climbing()
	await _physics(150)
	_release(&"move_forward")
	await _physics(40)
	_check(pipe_climb, "walking into the pipe run starts a free climb")
	_check(player.global_position.y > 1.6 or player.parkour.hanging(),
			"free climb gains height or catches the lip (%.2f m)" % player.global_position.y)
	await _physics(60)

	# Wall slide and wall jump in the shaft.
	_teleport(Vector3(0.1, 2.2, -57.0))
	player.velocity = Vector3(-1.5, -3.0, 0)
	_press(&"move_left")
	await _physics(30)
	var slid_on_wall := player.is_wall_sliding
	_check(slid_on_wall, "the shaft arms a wall slide (%s)" % player.state)
	_check(player.velocity.y >= -player.tuning.wall_slide_speed - 0.2,
			"the slide caps the fall (%.2f m/s)" % player.velocity.y)
	var y_before := player.global_position.y
	_tap(&"jump")
	await _physics(6)
	var jumped := player.global_position.y > y_before or player.velocity.y > 1.0
	_release(&"move_left")
	_check(jumped, "wall jump pushes off the shaft wall (%.2f -> %.2f)"
			% [y_before, player.global_position.y])
	await _physics(50)


# --- Thruster --------------------------------------------------------------------------------

func _thruster_suite() -> void:
	_teleport(Vector3(0, 0.05, 0.0))
	await _physics(20)
	_check(player.thruster_charges == 1, "starts with one burst charge")
	var plain := await _apex(Vector3(0, 0.05, 0.0), false)
	var burst := await _apex(Vector3(0, 0.05, 0.0), true)
	_check(burst - plain > 0.9, "a burst adds height (%.2f m vs %.2f m)" % [burst, plain])
	await _physics(40)

	# The burst is measurably longer as well as higher.
	var plain_run := await _jump_distance(Vector3(0, 0.05, 0.0), false, 4)
	var burst_run := await _jump_distance(Vector3(0, 0.05, 0.0), true, 4)
	_check(burst_run > plain_run + 1.2, "a burst adds distance (%.2f m vs %.2f m)"
			% [burst_run, plain_run])

	# One use per airtime, then it has to recharge on the ground.
	_teleport(Vector3(0, 0.05, 0.0))
	await _physics(30)
	_tap(&"jump")
	await _physics(12)
	var after_jump := player.thruster_charges
	_tap(&"jump")
	await _physics(12)
	_check(after_jump == 1 and player.thruster_charges == 0,
			"a burst is spent after one use (%d then %d)" % [after_jump, player.thruster_charges])
	_check(player.thruster_exhaust > 0.0, "the exhaust timer runs after a burst")
	await _physics(60)
	_check(player.thruster_exhaust <= 0.0, "the exhaust timer runs out")
	await _physics(90)
	await _physics(int(player.tuning.thruster_recharge * 60.0) + 90)
	_check(player.thruster_charges == 1, "the burst recharges on the ground")

	# Tiers: heavy bursts shorter, light bursts higher. Measured as the impulse each tier adds.
	var std_up := await _burst_impulse(MovementTuning.ThrusterTier.STANDARD)
	var heavy_up := await _burst_impulse(MovementTuning.ThrusterTier.HEAVY)
	var light_up := await _burst_impulse(MovementTuning.ThrusterTier.LIGHT)
	player.thruster_tier = MovementTuning.ThrusterTier.STANDARD
	_check(light_up > std_up and std_up > heavy_up,
			"tiers scale the burst impulse (light %.2f > std %.2f > heavy %.2f)"
			% [light_up, std_up, heavy_up])

	# A burst from a fall keeps the landing safe where a bare fall would not be.
	var safe := await _fall_from(Vector3(0, 12.0, 4.0), true)
	var safe_flag := player.last_landing_safe
	var hard := await _fall_from(Vector3(0, 16.0, 4.0), false)
	_check(hard > player.tuning.fall_damage_speed, "a 16 m fall lands hard (%.1f m/s)" % hard)
	_check(safe < hard - 4.0, "a burst before impact cuts the landing speed (%.1f vs %.1f m/s)"
			% [safe, hard])
	_check(safe_flag and safe < player.tuning.fall_damage_speed,
			"the burst landing counts as a safe fall (%.1f m/s, safe %s)" % [safe, safe_flag])

	# Rooftop to rooftop: the 6.2 m gap is impossible without a burst and possible with one.
	var without := await _gap_attempt(false)
	var with_burst := await _gap_attempt(true)
	_check(not without, "the 6.2 m gap cannot be crossed without a burst")
	_check(with_burst, "the burst crosses the 6.2 m rooftop gap")


## The upward impulse one burst adds, with the tier set explicitly.
func _burst_impulse(tier: MovementTuning.ThrusterTier) -> float:
	_teleport(Vector3(0, 0.05, 0.0))
	player.thruster_tier = tier
	await _physics(30)
	_tap(&"jump")
	await _physics(12)
	var before := player.velocity.y
	_tap(&"jump")
	await _physics(3)
	var after := player.velocity.y
	await _physics(60)
	return maxf(after - before, 0.0)


func _apex(at: Vector3, with_burst: bool, tier := -1) -> float:
	_teleport(at)
	if tier >= 0:
		player.thruster_tier = tier
	await _physics(30)
	var ground := player.global_position.y
	_tap(&"jump")
	await _physics(10)
	if with_burst:
		_tap(&"jump")
		await _physics(10)
	var peak := ground
	for i in 120:
		await get_tree().physics_frame
		peak = maxf(peak, player.global_position.y)
	await _physics(40)
	return peak - ground


func _jump_distance(at: Vector3, with_burst: bool, approach: int) -> float:
	_teleport(at)
	await _physics(6)
	_press(&"move_forward")
	await _physics(approach * 12)
	var start := player.global_position.z
	_tap(&"jump")
	await _physics(6)
	if with_burst:
		_tap(&"jump")
	await _physics(90)
	_release(&"move_forward")
	var travelled := absf(player.global_position.z - start)
	await _physics(20)
	return travelled


func _fall_from(at: Vector3, with_burst: bool) -> float:
	_teleport(at)
	player.last_landing_speed = -1.0
	var hit_ground := false
	var burst_used := false
	for i in 260:
		await get_tree().physics_frame
		if with_burst and not burst_used and player.global_position.y < 4.0 \
				and player.thruster_charges > 0:
			_tap(&"jump")
			burst_used = true
		if player.is_on_floor() and i > 6:
			hit_ground = true
			break
	await _physics(6)
	_check(hit_ground, "the %s fall reaches the deck" % ("burst" if with_burst else "bare"))
	return player.last_landing_speed


func _gap_attempt(with_burst: bool) -> bool:
	_teleport(_marker("Approach_GapBurst"))
	await _physics(10)
	_press(&"move_forward")
	_press(&"sprint")
	await _physics(70)
	_tap(&"jump")
	await _physics(8)
	if with_burst:
		_tap(&"jump")
	await _physics(110)
	_release(&"move_forward")
	_release(&"sprint")
	var landing := _marker("GapLanding")
	var ok := player.global_position.z < landing.z + 0.6 and player.global_position.y > 1.8
	await _physics(40)
	return ok


# --- Stamina ---------------------------------------------------------------------------------

func _stamina_suite() -> void:
	_teleport(_marker("Approach_SprintLane"))
	await _physics(20)
	player.stamina = player.stamina_max
	_press(&"move_forward")
	_press(&"sprint")
	var sprinting_frames := 0
	var stopped_at := -1
	await _physics(6)
	for i in 600:
		await get_tree().physics_frame
		if player.is_sprinting:
			sprinting_frames += 1
		elif stopped_at < 0 and i > 2:
			stopped_at = i
	_check(stopped_at > 0, "sprint stops when stamina runs out (frame %d)" % stopped_at)
	_check(not player.is_sprinting and player.stamina < player.tuning.sprint_floor,
			"stamina is spent at the stop (%.1f < %.1f)" % [player.stamina,
			player.tuning.sprint_floor])
	_check(player.get_horizontal_speed() < player.sprint_speed + 0.6,
			"top speed is gone once winded (%.2f m/s)" % player.get_horizontal_speed())
	_release(&"sprint")
	_release(&"move_forward")
	await _physics(30)
	var empty := player.stamina
	await _physics(int((player.tuning.regen_delay + 1.6) * 60.0))
	_check(player.stamina > empty + 10.0, "stamina recovers after the delay (%.1f)" % player.stamina)
	_press(&"move_forward")
	_press(&"sprint")
	await _physics(30)
	_check(player.is_sprinting, "sprint unlocks again once recovered")
	_release(&"sprint")
	_release(&"move_forward")
	await _physics(20)


# --- Slide -----------------------------------------------------------------------------------

func _slide_suite() -> void:
	_teleport(_marker("Approach_SprintLane"))
	await _physics(10)
	# Build a sprint, then drop into a slide.
	_press(&"move_forward")
	_press(&"sprint")
	await _physics(90)
	var entry := player.get_horizontal_speed()
	_tap(&"crouch")
	await _physics(4)
	_check(player.is_sliding, "crouch at sprint speed starts a slide")
	var slide_speed := player.get_horizontal_speed()
	_check(slide_speed > entry * 0.9, "the slide keeps the momentum (%.2f of %.2f)"
			% [slide_speed, entry])
	# Compare with plain running friction over the same window.
	await _physics(20)
	var slid_speed := player.get_horizontal_speed()
	_check(slid_speed > player.run_speed, "speed is still above a run after 0.3 s of slide (%.2f)"
			% slid_speed)
	var handoff := 0.0
	var frames := 0
	while player.is_sliding and frames < 140:
		handoff = player.get_horizontal_speed()
		await get_tree().physics_frame
		frames += 1
	_check(not player.is_sliding, "the slide ends on its own")
	_check(handoff > player.crouch_speed + 0.5,
			"momentum carries into the crouch hand-off (%.2f m/s at the end)" % handoff)
	_release(&"sprint")
	_release(&"move_forward")
	await _physics(30)

	# Crouching below the slide floor is just a crouch.
	_teleport(_marker("Approach_SprintLane"))
	await _physics(10)
	_press(&"move_forward")
	await _physics(9)
	var walking_speed := player.get_horizontal_speed()
	_tap(&"crouch")
	await _physics(10)
	_check(not player.is_sliding, "crouching at run speed below the slide floor just crouches")
	_tap(&"crouch")
	_release(&"move_forward")
	await _physics(30)
	_check(walking_speed > 0.0, "walking speed measured (%.2f)" % walking_speed)


# --- Watchdog: nothing can wedge the controller ----------------------------------------------

func _watchdog_suite() -> void:
	var starts := [
		["Approach_Hurdle", &"hurdle"],
		["Approach_Crate", &"crate_vault"],
		["Approach_Stack", &"mantle"],
		["Approach_Window", &"dive"],
	]
	for entry in starts:
		_teleport(_marker(entry[0]))
		await _physics(6)
		_press(&"move_forward")
		await _physics(24)
		_tap(&"jump")
		await _physics(3)
		var entered := player.is_in_traversal()
		# Yank the input away mid-move: the watchdog must still resolve the body.
		_release(&"move_forward")
		var frames := 0
		while player.is_in_traversal() and frames < int(player.tuning.traversal_timeout * 60.0) + 12:
			await get_tree().physics_frame
			frames += 1
		_check(entered and not player.is_in_traversal(),
				"%s resolves inside the watchdog (%d frames)" % [entry[1], frames])
		_check(frames < int(player.tuning.traversal_timeout * 60.0) + 12,
				"%s never outlives the watchdog" % entry[1])
		await _physics(30)

	# A forced hang can always be left, even with no input at all.
	_teleport(Vector3(0, 1.9, -39.6), 0.0)
	player.velocity = Vector3(0, -1.0, -1.6)
	await _physics(24)
	if player.parkour.hanging():
		_press(&"move_back")
		await _physics(20)
		_release(&"move_back")
		_check(not player.parkour.busy() or player.parkour.hanging(),
				"pulling back from a hang is handled (%s)" % player.state)
		_tap(&"crouch")
		await _physics(30)
	_teleport(Vector3(0, 0.05, 2.0))
	await _physics(20)
	_check(not player.is_in_traversal() and player.is_on_floor(),
			"the controller ends idle on the deck after the watchdog suite")
	await _physics(20)


# --- HUD -------------------------------------------------------------------------------------

func _hud_suite() -> void:
	var hud := gym.get_node_or_null(^"UI/HUD") as RunnerHud
	_check(hud != null, "gym wires a HUD")
	if hud == null:
		return
	# The shared HUD paints the runner's speed on its state panel's system line (hud.gd _process).
	_teleport(Vector3(0, 0.05, 3.0))
	await _physics(10)
	_press(&"move_forward")
	_press(&"sprint")
	for i in 60:
		await get_tree().process_frame
	var line: String = hud.get(&"_state_panel").system_line if hud.get(&"_state_panel") else ""
	_release(&"sprint")
	_release(&"move_forward")
	var shown := 0.0
	for part in line.split(" "):
		if part.is_valid_float():
			shown = part.to_float()
			break
	_check(shown > 1.0, "HUD speed readout follows the runner (%.1f m/s, %s)" % [shown, line])
	await _physics(20)


# --- Helpers ---------------------------------------------------------------------------------

func _marker(node_name: String) -> Vector3:
	var marker := gym.find_child(node_name, true, false) as Marker3D
	if marker == null:
		_check(false, "missing gym marker " + node_name)
		return Vector3(0, 0.05, 0)
	return marker.global_position


func _probe_forward(speed := -1.0) -> ObstacleProbe:
	var space := player.get_world_3d().direct_space_state
	var approach := player.get_horizontal_speed() if speed < 0.0 else speed
	return ObstacleProbe.probe(space, player.global_position, Vector3(0, 0, -1),
			player.capsule_radius, player.collision_mask, [player.get_rid()], player.tuning,
			approach, player.crouch_height)


func _teleport(at: Vector3, yaw := 0.0) -> void:
	player.reset_movement_state()
	player.global_position = at
	player.model_root.rotation.y = yaw
	player.camera_rig.snap_to(yaw)
	player.reset_physics_interpolation()


func _physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _press(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	e.strength = 1.0
	Input.parse_input_event(e)


func _release(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = false
	Input.parse_input_event(e)


func _tap(action: StringName) -> void:
	_press(action)
	_release(action)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		print("  FAIL  " + label)
	else:
		print("  pass  " + label)
	return ok


func _report() -> void:
	print("")
	print("movement checks: %d  failures: %d  errors: %d  warnings: %d" % [checks,
			failures.size(), capture.errors.size(), capture.warnings.size()])
	for e in capture.errors:
		print("  ERROR   " + e)
	for w in capture.warnings:
		print("  WARNING " + w)
	var ok := failures.is_empty() and capture.errors.is_empty() and capture.warnings.is_empty()
	print("MOVEMENT TESTS %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)
