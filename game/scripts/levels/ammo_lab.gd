## The ammunition economy, staged: one gunshot kill at range drops a magazine, the runner takes it and
## the HUD reserve moves, then the dry gunner puts a WARDEN down with the rifle butt. The F3 panel
## shows the whole economy at the end. Built for the capture tool:
##
##   godot --path game res://tools/capture.tscn -- scene=res://scenes/levels/ammo_lab.tscn demo=1 \
##         record=/tmp/ammo every=2 length=480
##
## With no `demo=1` the lab is a static room (the smoke suite loads every scene), so nothing here can
## fire a shot in a suite run.
extends Node3D

const PRESET := preload("res://environments/preset_interior_facility.tscn")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const ENEMY := preload("res://scenes/combat/enemy.tscn")
const CRATE := preload("res://assets/props/crate_std/crate_std.glb")
const MAGAZINE := preload("res://scenes/mission/pickup_magazine.tscn")
const HUD := preload("res://scenes/ui/hud.tscn")
const PANEL := preload("res://scenes/mission/debug_panel.tscn")
const SCOUT := preload("res://combat/archetypes/scout.tres")
const HULL := preload("res://materials/gb_hull_white.tres")
const CONCRETE := preload("res://materials/gb_concrete.tres")
const GRAPHITE := preload("res://materials/gb_graphite.tres")
const HAZARD := preload("res://materials/gb_hazard.tres")
const ACID := preload("res://materials/gb_signal_acid.tres")

const ROOM := Vector3(22.0, 3.8, 18.0)

var player: ThirdPersonCharacter
var combat: PlayerCombat
var director: MissionDirector
var hud: RunnerHud
var panel: MissionDebugPanel
var far_target: EnemyAgent
var near_target: EnemyAgent
var placed_mag: MagazinePickup

var _banner: Label
var _note: Label
var _demo := false
## `fast=1` tightens the stage waits for a recording, where every frame costs seconds on a software
## rasteriser. The sequence is identical; only the pauses between beats are shorter.
var _time_scale := 1.0


func _ready() -> void:
	_build_room()
	_build_props()
	_spawn_actors()
	_build_ui()
	_demo = _wants_demo()
	if _demo:
		call_deferred(&"_run_demo")


# --- Room ---------------------------------------------------------------------

func _build_room() -> void:
	add_child(PRESET.instantiate())
	var half := ROOM * 0.5
	_box(Vector3(ROOM.x, 0.4, ROOM.z), Vector3(0.0, -0.2, 0.0), CONCRETE)
	_box(Vector3(ROOM.x, 0.2, ROOM.z), Vector3(0.0, ROOM.y, 0.0), GRAPHITE)
	_box(Vector3(ROOM.x, ROOM.y, 0.4), Vector3(0.0, ROOM.y * 0.5, -half.z), HULL)
	_box(Vector3(ROOM.x, ROOM.y, 0.4), Vector3(0.0, ROOM.y * 0.5, half.z), HULL)
	_box(Vector3(0.4, ROOM.y, ROOM.z), Vector3(-half.x, ROOM.y * 0.5, 0.0), HULL)
	_box(Vector3(0.4, ROOM.y, ROOM.z), Vector3(half.x, ROOM.y * 0.5, 0.0), HULL)
	# hazard edging along the walls and one acid band that steers the eye to the drop end
	_box(Vector3(ROOM.x - 0.8, 0.06, 0.24), Vector3(0.0, 0.03, -half.z + 0.36), HAZARD)
	_box(Vector3(0.24, 0.06, ROOM.z - 0.8), Vector3(-half.x + 0.36, 0.03, 0.0), HAZARD)
	_box(Vector3(6.0, 0.10, 0.10), Vector3(0.0, 2.55, -half.z + 0.26), ACID)
	# A working bay: hard practicals over the deck, a cold wash on the far wall for separation, and
	# enough fill that the runner reads against it.
	var fixtures := [
		[Vector3(-6.5, ROOM.y - 0.3, -4.5), Color("#eaf2ff"), 9.0, true],
		[Vector3(0.0, ROOM.y - 0.3, -1.0), Color("#fff2de"), 9.0, true],
		[Vector3(6.5, ROOM.y - 0.3, -3.0), Color("#eaf2ff"), 8.0, false],
		[Vector3(0.0, ROOM.y - 0.3, 5.5), Color("#dfe8f2"), 7.0, false],
	]
	for entry in fixtures:
		var light := SpotLight3D.new()
		light.position = entry[0] as Vector3
		light.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		light.light_energy = float(entry[2])
		light.spot_range = 14.0
		light.spot_angle = 58.0
		light.light_color = entry[1] as Color
		light.shadow_enabled = bool(entry[3])
		add_child(light)
	for x in [-9.0, 9.0]:
		var wash := OmniLight3D.new()
		wash.position = Vector3(x, 2.0, 0.0)
		wash.light_energy = 2.4
		wash.omni_range = 12.0
		wash.light_color = Color("#8fb4d8")
		add_child(wash)


func _box(size: Vector3, at: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CombatTeam.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var mesh_box := BoxMesh.new()
	mesh_box.size = size
	mesh.mesh = mesh_box
	mesh.material_override = material
	body.add_child(mesh)
	add_child(body)
	return body


func _build_props() -> void:
	for entry in [[Vector3(8.0, 0.0, 5.2), 0.0], [Vector3(8.0, 1.2, 5.2), 0.4],
			[Vector3(-8.2, 0.0, -5.6), 0.8]]:
		var crate := (CRATE as PackedScene).instantiate() as Node3D
		crate.position = entry[0] as Vector3
		crate.rotation.y = float(entry[1])
		add_child(crate)


func _spawn_actors() -> void:
	Game.select_character(&"killshot")
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	add_child(player)
	player.global_position = Vector3(0.0, 0.1, 2.6)
	# The controller faces -Z at yaw 0: down the hall at the far WARDEN.
	player.camera_rig.snap_to(0.0, deg_to_rad(-6.0))
	player.model_root.rotation.y = 0.0
	player.reset_physics_interpolation()
	combat = player.get_node(^"Combat") as PlayerCombat

	director = MissionDirector.new()
	add_child(director)

	# The lab rigs the drop roll so the stage is repeatable: a live SCOUT drops four times in ten.
	var lab_scout := SCOUT.duplicate() as EnemyArchetype
	lab_scout.ammo_drop_chance = 1.0
	far_target = _enemy(lab_scout, Vector3(0.4, 0.05, -6.2), 0.0)
	near_target = _enemy(SCOUT, Vector3(-3.4, 0.05, 1.4), 0.7)
	# The near WARDEN is alert: inside this range an unaware one is a takedown, and the stage is
	# about the butt-stroke, not the takedown.
	near_target.perception.state = StealthState.State.ALERTED

	placed_mag = MAGAZINE.instantiate() as MagazinePickup
	placed_mag.ammo_type = &"heavy"
	placed_mag.count = 30
	placed_mag.source = &"placed"
	add_child(placed_mag)
	placed_mag.global_position = Vector3(3.4, 0.25, 1.6)


func _enemy(archetype: EnemyArchetype, at: Vector3, yaw: float) -> EnemyAgent:
	var agent := ENEMY.instantiate() as EnemyAgent
	agent.archetype = archetype
	add_child(agent)
	agent.global_position = at
	agent.rotation.y = yaw
	agent.reset_physics_interpolation()
	# Standing targets: the lab is about the economy, not a firefight in a corridor.
	agent.set_physics_process(false)
	return agent


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	hud = HUD.instantiate() as RunnerHud
	layer.add_child(hud)
	hud.bind_player(player)
	hud.bind_ammo(combat)
	var panel_layer := CanvasLayer.new()
	panel_layer.layer = 3
	add_child(panel_layer)
	panel = PANEL.instantiate() as MissionDebugPanel
	panel_layer.add_child(panel)
	panel.director = director

	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(overlay)
	_banner = DropUi.display("", 52, DropUi.BONE)
	_banner.position = Vector2(96.0, 76.0)
	overlay.add_child(_banner)
	_note = DropUi.mono("", 15, DropUi.ACID)
	_note.position = Vector2(98.0, 142.0)
	overlay.add_child(_note)
	hud.set_zone("// 44  //  AMMO LAB", "SECTOR 44")


func _stage(title: String, note: String) -> void:
	_banner.text = title
	_note.text = note
	print("STAGE %s  %s" % [title, note])


# --- The demo -----------------------------------------------------------------

func _wants_demo() -> bool:
	var demo := false
	for arg in OS.get_cmdline_user_args():
		if arg == "demo=1":
			demo = true
		elif arg == "fast=1":
			_time_scale = 0.6
	return demo


func _run_demo() -> void:
	# The longarm is the weapon this stage is about: start the demo with it in hand.
	combat.inventory.equip(1)
	await _wait(1.0)
	_stage("01 // THE POUCH", "RIFLE 30 LOADED  +  60 CARRIED  /  CAP 120")
	await _wait(1.4)

	# A magazine on the deck: the prop reads, and the prompt names the calibre and the round count.
	_stage("02 // MAGAZINE ON THE DECK", "TAKE  //  QDC MAG 30  -  30 RDS")
	player.global_position = placed_mag.global_position + Vector3(0.0, 0.0, 2.0)
	player.reset_physics_interpolation()
	_aim_at(placed_mag.global_position + Vector3(0.0, 0.15, 0.0))
	await _wait(1.8)

	# A gunshot kill at range: the WARDEN falls and sheds a magazine.
	_stage("03 // GUNSHOT KILL", "WARDEN DOWN  -  MAGAZINE ON THE FLOOR")
	player.global_position = Vector3(0.0, 0.1, 2.6)
	player.reset_physics_interpolation()
	await _shoot_down(far_target)
	var drop := _latest_drop()
	print("LAB far-target alive=%s  drops=%d  drop-at=%s" % [far_target.get_health().alive,
			get_tree().get_nodes_in_group(&"ammo_drop").size(),
			drop.global_position if drop else Vector3.ZERO])
	await _wait(1.6)

	# Take it: the reserve and the HUD move on the same frame.
	_stage("04 // TAKE THE MAGAZINE", "")
	if drop and is_instance_valid(drop):
		player.global_position = drop.global_position + Vector3(0.0, 0.0, 2.0)
		player.reset_physics_interpolation()
		_aim_at(drop.global_position + Vector3(0.0, 0.15, 0.0))
		await _wait(0.8)
		var before := combat.inventory.reserve_for(&"heavy")
		var took := drop.interact(player)
		await _wait(0.4)
		_note.text = "RIFLE RESERVE %d  ->  %d" % [before, combat.inventory.reserve_for(&"heavy")]
		print("LAB pickup took=%s  rifle reserve %d -> %d" % [took, before,
				combat.inventory.reserve_for(&"heavy")])
	await _wait(1.6)

	# Dry, close, and out of rounds: the butt-stroke is the answer.
	# The whole economy on the F3 panel while the pouch is still full.
	_stage("05 // F3  -  AMMO ECONOMY", "LOADED + POUCH / CAP  -  DROPS, PLACED MAGAZINES, DROP TABLE")
	panel.open()
	await _wait(2.4)
	panel.close()

	_stage("06 // DRY  -  BUTT-STROKE", "MAGAZINE EMPTY  -  RESERVE EMPTY  -  NO ROUND SPENT")
	for instance in combat.inventory.weapons:
		instance.mag_ammo = 0
	combat.inventory.reserve.clear()
	combat.gun.stop()
	hud.refresh_ammo()
	player.global_position = near_target.global_position + Vector3(0.0, 0.0, 1.25)
	player.reset_physics_interpolation()
	_face(near_target.global_position + Vector3.UP * 1.1)
	await _wait(0.6)
	var posture_before := near_target.get_health().posture
	var hp_before := near_target.get_health().health
	var plate_before := _plate_health(near_target)
	print("LAB melee setup facing=%s to-target=%s can=%s" % [player.get_facing(),
			(near_target.global_position - player.global_position).normalized(),
			combat.butt.can_attack()])
	_tap(&"melee")
	await _wait(0.1)
	print("LAB after tap swinging=%s action=%s" % [combat.butt.swinging,
			combat.animator.current_action()])
	await _wait(0.55)
	_note.text = "ARMOUR SOAKS %0.0f   //   POSTURE %0.0f -> %0.0f   //   STAGGERED" % [plate_before - _plate_health(near_target),
			posture_before, near_target.get_health().posture]
	print("LAB butt-stroke hp %0.1f -> %0.1f  posture %0.1f -> %0.1f" % [hp_before,
			near_target.get_health().health, posture_before, near_target.get_health().posture])
	await _wait(1.8)

	await _wait(1.4)
	get_tree().quit()


func _shoot_down(target: EnemyAgent) -> void:
	if target == null:
		return
	Input.action_press(&"aim")
	await _wait(0.25)
	var guard := 0
	while target.get_health().alive and guard < 220:
		_aim_at(target.global_position + Vector3.UP * 1.25)
		Input.action_press(&"fire")
		await get_tree().physics_frame
		guard += 1
	Input.action_release(&"fire")
	await _wait(0.3)
	Input.action_release(&"aim")
	print("LAB shots=%d  gun=%s  blocked=%s  enabled=%s" % [combat.gun.shots_fired,
			combat.gun.definition.id if combat.gun.definition else "none", combat.gun.blocked,
			player.input_enabled])


func _plate_health(target: EnemyAgent) -> float:
	var total := 0.0
	for plate in target.get_health().plates:
		total += float(plate[&"hp"])
	return total


func _latest_drop() -> MagazinePickup:
	var latest: MagazinePickup = null
	for node in get_tree().get_nodes_in_group(&"ammo_drop"):
		latest = node as MagazinePickup
	return latest


## Solves the shoulder camera onto a point: the camera sits a shoulder's width off the rig pivot, so
## the yaw/pitch are corrected against where the camera actually looks. Four passes converge.
func _aim_at(point: Vector3) -> void:
	var rig := player.camera_rig
	for i in 4:
		var camera := rig.camera
		var to := point - camera.global_position
		var flat := Vector2(to.x, to.z).length()
		var error_yaw := wrapf(atan2(-to.x, -to.z) - rig.get_yaw(), -PI, PI)
		var error_pitch := wrapf(atan2(to.y, maxf(flat, 0.01)) - rig.get_pitch(), -PI, PI)
		if absf(error_yaw) < 0.0005 and absf(error_pitch) < 0.0005:
			break
		rig.snap_to(rig.get_yaw() + error_yaw, rig.get_pitch() + error_pitch)
	player.model_root.rotation.y = rig.get_yaw()


func _face(point: Vector3) -> void:
	var rig := player.camera_rig
	var from := player.global_position
	var to := point - from
	rig.snap_to(atan2(-to.x, -to.z), deg_to_rad(-6.0))
	player.model_root.rotation.y = atan2(-to.x, -to.z)


func _tap(action: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds * _time_scale).timeout
