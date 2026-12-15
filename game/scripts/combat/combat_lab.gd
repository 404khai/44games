## Combat lab: one interior room with the runner, a cover kit and a WARDEN encounter, plus keys to
## force every state so each system can be watched and recorded. Everything is built here, so the
## room, cover and spawns stay readable as data.
##
##   1..4  spawn a scout / gunner / marksman / ID officer at the far spawn point
##   F3    cycle every WARDEN's stealth state (contained -> suspicion -> unleashed)
##   F4    put 30 damage into every WARDEN (watch plates break)
##   F5    god mode for the runner
##   F6    switch the encounter mix (standard / hard)
##   F7    restart the encounter
##   H     heal the runner, T force a takedown on the nearest unaware WARDEN
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const FEEDBACK_SCENE := preload("res://scenes/combat/combat_feedback.tscn")
const PRESET := preload("res://environments/preset_interior_facility.tscn")
const ENCOUNTER := preload("res://combat/encounters/lab_room.tres")
const ARCHETYPES := [
	preload("res://combat/archetypes/scout.tres"),
	preload("res://combat/archetypes/gunner.tres"),
	preload("res://combat/archetypes/marksman.tres"),
	preload("res://combat/archetypes/id_officer.tres"),
]
const COVER_PROPS := [
	"res://assets/props/crate_cover/crate_cover.glb",
	"res://assets/props/crate_tall/crate_tall.glb",
	"res://assets/props/crate_std/crate_std.glb",
]

const SPAWN_POINTS := [
	Vector3(-8.0, 0.05, -7.0),
	Vector3(8.0, 0.05, -7.5),
	Vector3(-10.0, 0.05, -1.0),
	Vector3(10.0, 0.05, 0.5),
	Vector3(0.0, 0.05, -9.0),
	Vector3(6.0, 0.05, 4.0),
]

var player: ThirdPersonCharacter
var director: SpawnDirector
var feedback: CombatFeedback
var hud: RunnerHud
var god_mode := false
var stealth_cycle := 0
var mix := 0

var _spawn_marks: Array[Marker3D] = []
var demo := ""
var _demo_time := 0.0
var _demo_done := {}
var _debug_label: Label
var _banner: Label
var _banner_left := 0.0
var _respawn_left := -1.0

@onready var _spawn_point: Marker3D = $SpawnPoint


func _ready() -> void:
	add_child(PRESET.instantiate())
	_build_room()
	_build_player()
	_build_director()
	_build_ui()
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		if parts.size() == 2 and parts[0] == "demo":
			demo = parts[1]
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			_spawn_archetype_in_front(ARCHETYPES[key.keycode - KEY_1])
		KEY_F3:
			_cycle_stealth()
		KEY_F4:
			_damage_all()
		KEY_F5:
			_toggle_god()
		KEY_F6:
			_switch_mix()
		KEY_F7:
			_restart_encounter()
		KEY_H:
			_heal()
		KEY_T:
			_force_takedown()


func _physics_process(delta: float) -> void:
	_demo_tick(delta)
	if player and player.global_position.y < -20.0:
		_respawn_player()
	if _respawn_left > 0.0:
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			_respawn_player()
	if _banner_left > 0.0:
		_banner_left -= delta
		if _banner_left <= 0.0 and _banner:
			_banner.visible = false
	_update_debug_label()


# --- Build ----------------------------------------------------------------------------------

func _build_room() -> void:
	var geometry := Node3D.new()
	geometry.name = "Geometry"
	add_child(geometry)
	_solid(geometry, "Floor", Vector3(26.0, 0.3, 24.0), Vector3(0.0, -0.15, 0.0), "res://materials/gb_concrete.tres")
	_solid(geometry, "Ceiling", Vector3(26.0, 0.3, 24.0), Vector3(0.0, 6.0, 0.0), "res://materials/gb_graphite.tres")
	_solid(geometry, "WallNorth", Vector3(26.0, 6.0, 0.4), Vector3(0.0, 3.0, -12.0), "res://materials/gb_hull_white.tres")
	_solid(geometry, "WallSouth", Vector3(26.0, 6.0, 0.4), Vector3(0.0, 3.0, 12.0), "res://materials/gb_hull_white.tres")
	_solid(geometry, "WallWest", Vector3(0.4, 6.0, 24.0), Vector3(-13.0, 3.0, 0.0), "res://materials/gb_hull_white.tres")
	_solid(geometry, "WallEast", Vector3(0.4, 6.0, 24.0), Vector3(13.0, 3.0, 0.0), "res://materials/gb_cobalt.tres")
	# Cover lanes: low crates to shoot over, tall blocks to hide behind, two pillars for ankles.
	var layout := [
		[0, Vector3(-6.0, 0.0, -4.0), 0.0],
		[1, Vector3(6.5, 0.0, -5.0), 15.0],
		[2, Vector3(-1.5, 0.0, -6.0), 0.0],
		[0, Vector3(2.5, 0.0, -2.0), 90.0],
		[1, Vector3(-8.5, 0.0, 1.5), 0.0],
		[2, Vector3(8.0, 0.0, 1.0), 30.0],
		[0, Vector3(-3.0, 0.0, 3.5), 0.0],
		[1, Vector3(4.0, 0.0, 5.0), 0.0],
		[2, Vector3(-9.5, 0.0, -8.0), 45.0],
		[1, Vector3(10.0, 0.0, -8.0), 0.0],
	]
	for entry in layout:
		_cover(geometry, COVER_PROPS[entry[0]], entry[1], entry[2])
	for x in [-5.0, 5.0]:
		_solid(geometry, "Pillar", Vector3(0.9, 6.0, 0.9), Vector3(x, 3.0, 0.0), "res://materials/gb_graphite.tres")
	_build_lights(geometry)


func _build_lights(parent: Node3D) -> void:
	var lamp_positions := [Vector3(-7.0, 5.4, -6.0), Vector3(7.0, 5.4, -6.0), Vector3(0.0, 5.4, 4.0)]
	for at: Vector3 in lamp_positions:
		var light := OmniLight3D.new()
		light.light_color = Color("#e6e8e3")
		light.light_energy = 2.6
		light.omni_range = 14.0
		light.light_volumetric_fog_energy = 2.0
		light.position = at
		parent.add_child(light)
	var strip := OmniLight3D.new()
	strip.light_color = Color("#c8ff1e")
	strip.light_energy = 1.6
	strip.omni_range = 9.0
	strip.position = Vector3(10.5, 3.0, -9.0)
	parent.add_child(strip)


func _solid(parent: Node3D, label: String, size: Vector3, at: Vector3, material_path: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = CombatTeam.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = load(material_path) as Material
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	parent.add_child(body)
	return body


func _cover(parent: Node3D, scene_path: String, at: Vector3, yaw_degrees: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CombatTeam.LAYER_WORLD
	body.collision_mask = 0
	body.rotation.y = deg_to_rad(yaw_degrees)
	var model := (load(scene_path) as PackedScene).instantiate() as Node3D
	body.add_child(model)
	add_child(body)
	var aabb := _model_aabb(model)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = aabb.size
	shape.shape = box
	shape.position = aabb.get_center()
	body.add_child(shape)
	body.global_position = at + Vector3(0.0, -aabb.position.y, 0.0)
	return body


func _model_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var relative := Transform3D.IDENTITY
		var cursor: Node = mesh
		while cursor != null and cursor != root:
			if cursor is Node3D:
				relative = (cursor as Node3D).transform * relative
			cursor = cursor.get_parent()
		var box: AABB = relative * mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false
	if first:
		return AABB(Vector3(-0.6, 0.0, -0.6), Vector3(1.2, 1.2, 1.2))
	return out


func _build_player() -> void:
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.definition = Game.selected
	add_child(player)
	player.global_position = _spawn_point.global_position
	player.model_root.rotation.y = _spawn_point.global_rotation.y
	player.camera_rig.snap_to(_spawn_point.global_rotation.y)
	var combat := player.get_node_or_null(^"Combat") as PlayerCombat
	if combat:
		combat.died.connect(_on_player_died)
		combat.id_chip_collected.connect(_on_chip_collected)
		combat.takedown_performed.connect(func(_t: Node) -> void: _show_banner("TAKEDOWN CONFIRMED", Color("#c8ff1e")))


func _build_director() -> void:
	var spawns := Node3D.new()
	spawns.name = "SpawnPoints"
	add_child(spawns)
	for at: Vector3 in SPAWN_POINTS:
		var marker := Marker3D.new()
		marker.position = at
		spawns.add_child(marker)
		_spawn_marks.append(marker)
	director = SpawnDirector.new()
	director.name = "SpawnDirector"
	director.encounter = ENCOUNTER
	director.spawn_all_at_start = true

	add_child(director)
	director.spawn_points_parent = ^"../SpawnPoints"
	director.encounter_started.connect(func() -> void: _show_banner("ENCOUNTER // %s" % director.encounter.label_for(mix), Color("#ff2a3d")))
	director.encounter_cleared.connect(func() -> void: _show_banner("SECTOR CLEAR", Color("#c8ff1e")))
	director.reinforcement_called.connect(func(_p: Vector3) -> void: _show_banner("RELIEF INBOUND", Color("#eddd5c")))
	director.agent_spawned.connect(_on_agent_spawned)
	director.start_encounter()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)
	var hud_node := HUD_SCENE.instantiate()
	layer.add_child(hud_node)
	hud = hud_node as RunnerHud
	if hud:
		hud.bind_player(player)
		var zone := hud.find_child("Zone", true, false) as Label
		if zone:
			zone.text = "// COMBAT LAB   WARDEN SECTOR"
	var fx := CanvasLayer.new()
	fx.name = "Feedback"
	fx.layer = 6
	add_child(fx)
	feedback = FEEDBACK_SCENE.instantiate() as CombatFeedback
	fx.add_child(feedback)
	_debug_label = Label.new()
	_debug_label.position = Vector2(1180, 150)
	_debug_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_debug_label.add_theme_font_override("font", load("res://assets/ui/fonts/SpaceMono-Bold.ttf") as Font)
	_debug_label.add_theme_font_size_override("font_size", 13)
	_debug_label.add_theme_color_override("font_color", Color("#8e9499"))
	layer.add_child(_debug_label)
	_banner = Label.new()
	_banner.position = Vector2(640, 240)
	_banner.add_theme_font_override("font", load("res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf") as Font)
	_banner.add_theme_font_size_override("font_size", 44)
	_banner.add_theme_color_override("font_color", Color("#c8ff1e"))
	_banner.visible = false
	layer.add_child(_banner)


# --- Debug actions ----------------------------------------------------------------------------

func _spawn_archetype_in_front(archetype: EnemyArchetype) -> void:
	var at: Vector3 = _spawn_marks[randi() % _spawn_marks.size()].global_position
	var agent := director.spawn_agent(archetype, at)
	if agent:
		agent.receive_squad_alert(player.global_position)
		_show_banner("+ %s" % archetype.display_name, archetype.accent_color)


func _cycle_stealth() -> void:
	stealth_cycle = (stealth_cycle + 1) % 3
	var states: Array[int] = [StealthState.State.UNAWARE, StealthState.State.SUSPICIOUS, StealthState.State.ALERTED]
	var target_state: int = states[stealth_cycle]
	for agent in director.active:
		if is_instance_valid(agent) and agent.is_alive():
			agent.perception.force_state(target_state)
	_show_banner("STEALTH // %s" % StealthState.label(target_state), StealthState.color(target_state))


func _damage_all() -> void:
	for agent in director.active:
		if not is_instance_valid(agent) or not agent.is_alive():
			continue
		for box in agent.hitboxes.hitboxes:
			var info := DamageInfo.make(30.0, box.zone, DamageInfo.Kind.BALLISTIC,
				CombatTeam.Team.RUNNER, player, (box.global_position - player.global_position).normalized(),
				box.global_position, &"debug")
			box.take_hit(info)
			break
	_show_banner("TEST DAMAGE // PLATES", Color("#eddd5c"))


func _toggle_god() -> void:
	god_mode = not god_mode
	var combat := player.get_node_or_null(^"Combat") as PlayerCombat
	if combat == null or combat.health == null:
		return
	if god_mode:
		combat.health.damage_filter = func(info: DamageInfo) -> DamageInfo:
			info.amount = 0.0
			return info
	else:
		combat.health.damage_filter = Callable()
	_show_banner("GOD MODE // %s" % ("ON" if god_mode else "OFF"), Color("#22e0d6"))


func _switch_mix() -> void:
	mix = 0 if mix > 0 else 1
	director.set_mix(mix)
	_show_banner("MIX // %s" % director.encounter.label_for(mix), Color("#ff6a1a"))


func _restart_encounter() -> void:
	for agent in director.active.duplicate():
		if is_instance_valid(agent):
			agent.queue_free()
	director.active.clear()
	director.started = false
	director.start_encounter()
	_show_banner("ENCOUNTER RESTART", Color("#ff6a1a"))


func _heal() -> void:
	var combat := player.get_node_or_null(^"Combat") as PlayerCombat
	if combat and combat.health:
		combat.health.heal(100.0)
		combat.revive()


func _force_takedown() -> void:
	var combat := player.get_node_or_null(^"Combat") as PlayerCombat
	if combat == null or combat.takedown == null:
		return
	var nearest: EnemyAgent = null
	var best := INF
	for agent in director.active:
		if not is_instance_valid(agent) or not agent.is_alive():
			continue
		var distance := agent.global_position.distance_to(player.global_position)
		if distance < best:
			best = distance
			nearest = agent
	if nearest == null:
		return
	player.global_position = nearest.global_position - nearest.get_facing() * 1.6
	nearest.perception.force_state(StealthState.State.UNAWARE)
	nearest.begin_takedown(player)
	combat.takedown.target = nearest
	combat.takedown.active = false
	combat.takedown._behind = true
	combat.takedown.try_takedown()


# --- Callbacks --------------------------------------------------------------------------------

func _on_agent_spawned(agent: EnemyAgent) -> void:
	if feedback:
		feedback.show_callout("%s // %s" % [agent.archetype.callsign, agent.archetype.display_name], agent.archetype.accent_color)
	agent.callout.connect(_on_agent_callout)
	agent.brain_state_changed.connect(func(_a: EnemyAgent, _state: StringName) -> void: pass)


func _on_agent_callout(agent: EnemyAgent, line: String) -> void:
	if feedback:
		feedback.show_callout("%s // %s" % [agent.archetype.callsign, line], StealthState.color(agent.perception.state))


func _on_player_died() -> void:
	if _respawn_left < 0.0:
		_respawn_left = 2.5
		_show_banner("RUNNER DOWN // REBOOTING", Color("#ff2a3d"))


func _respawn_player() -> void:
	_respawn_left = -1.0
	var combat := player.get_node_or_null(^"Combat") as PlayerCombat
	if combat:
		combat.revive()
	player.global_position = _spawn_point.global_position
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(_spawn_point.global_rotation.y)


func _on_chip_collected(chip_id: StringName) -> void:
	_show_banner("ID CHIP // %s SECURED" % String(chip_id).to_upper(), Color("#e64367"))
	if feedback:
		feedback.show_callout("CLEARANCE // %s" % String(chip_id).to_upper(), Color("#e64367"))


func _show_banner(text: String, color: Color) -> void:
	if _banner == null:
		return
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.visible = true
	_banner_left = 2.2


# --- Scripted demos (used by tools/capture.gd recordings) -------------------------------------

func _demo_tick(delta: float) -> void:
	if demo == "":
		return
	_demo_time += delta
	match demo:
		"firing":
			if _demo_once("aim", 0.6):
				_aim_at_nearest()
				Input.action_press(&"aim")
			if _demo_time > 1.1:
				if fmod(_demo_time, 0.32) < 0.12:
					Input.action_press(&"fire")
				else:
					Input.action_release(&"fire")
			if _demo_once("swap", 4.6):
				Input.action_release(&"fire")
				Input.action_press(&"weapon_swap")
			if _demo_once("release_swap", 4.8):
				Input.action_release(&"weapon_swap")
		"stealth":
			if _demo_once("suspect", 1.0):
				_cycle_stealth()
			if _demo_once("alert", 4.0):
				_cycle_stealth()
			if _demo_once("aim", 4.4):
				_aim_at_nearest()
		"takedown":
			if _demo_once("setup", 0.7):
				_force_takedown()
			if _demo_once("chip", 3.2):
				var combat := player.get_node_or_null(^"Combat") as PlayerCombat
				if combat and combat.takedown:
					combat.takedown.try_collect_chip()
		"brawl":
			if _demo_once("aim", 1.0):
				_aim_at_nearest()
				Input.action_press(&"aim")
			if _demo_time > 1.6:
				if fmod(_demo_time, 0.5) < 0.2:
					Input.action_press(&"fire")
				elif fmod(_demo_time, 0.5) > 0.35:
					Input.action_release(&"fire")
				if fmod(_demo_time, 2.7) < 0.1:
					_aim_at_nearest()


func _demo_once(key: String, at: float) -> bool:
	if _demo_done.has(key) or _demo_time < at:
		return false
	_demo_done[key] = true
	return true


func _aim_at_nearest() -> void:
	var best: Node3D = null
	var distance := INF
	for agent in director.active:
		if not is_instance_valid(agent) or not agent.is_alive():
			continue
		var d := agent.global_position.distance_to(player.global_position)
		if d < distance:
			distance = d
			best = agent
	if best == null:
		return
	var camera := player.camera_rig.camera
	var to := best.global_position + Vector3.UP * 1.25 - camera.global_position
	player.camera_rig.snap_to(atan2(-to.x, -to.z), atan2(to.y, maxf(Vector2(to.x, to.z).length(), 0.01)))
	player.model_root.rotation.y = player.camera_rig.get_yaw()


func _update_debug_label() -> void:
	if _debug_label == null or director == null:
		return
	var lines := PackedStringArray()
	lines.append("COMBAT LAB   MIX %s   WMEN %d" % ["HARD" if mix > 0 else "STD", director.alive_count()])
	for agent in director.active:
		if not is_instance_valid(agent) or not agent.is_alive():
			continue
		lines.append("%s  %s  %s  hp %3d  %s" % [
			agent.archetype.callsign,
			String(agent.brain_state).to_upper(),
			StealthState.label(agent.perception.state),
			int(agent.health.health),
			"COVER" if agent.has_cover() else "-",
		])
	_debug_label.text = "\n".join(lines)
