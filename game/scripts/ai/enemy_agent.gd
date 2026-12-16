## A WARDEN: shared skeleton, breakable plates, its archetype's weapon, perception, a per-archetype
## behaviour tree and a physics-driven death. It fights with the same ballistics the player uses, so
## a WARDEN shot can kill another WARDEN (which its squad reacts to rather than ignoring).
class_name EnemyAgent
extends CharacterBody3D

signal died(agent: EnemyAgent)
signal brain_state_changed(agent: EnemyAgent, state: StringName)
signal stealth_changed(agent: EnemyAgent, state: int)
signal callout(agent: EnemyAgent, line: String)
signal reinforcement_requested(agent: EnemyAgent, position: Vector3)

const PLATE_BONES := {
	&"head": ["Head"],
	&"chest": ["UpperChest"],
	&"pauldron_l": ["LeftUpperArm"],
	&"pauldron_r": ["RightUpperArm"],
}

@export var archetype: EnemyArchetype

var health: HealthComponent
var hitboxes: HitboxRig
var animator: CombatAnimation
var holder: WeaponHolder
var gun: GunController
var perception: EnemyPerception
var brain: EnemyBrain
var squad: EnemySquad
var model: Node3D
var post := Vector3.ZERO

var brain_state := &"idle"
var cover := {}
var cover_age := 0.0
var threat := Vector3.ZERO
var time := 0.0
var dead := false
var staggered := false
var takedown_locked := false
var rng := RandomNumberGenerator.new()
var last_damage_time := -99.0
var _freeze_shell_after := -1.0

var _stagger_left := 0.0
var _fire_request := false
var _aim_point := Vector3.ZERO
var _reaction_left := 0.0
var _bark_label: Label3D
var _bark_left := 0.0
var _indicator: Node3D
var _indicator_panel: MeshInstance3D
var _indicator_label: Label3D
var _indicator_material: StandardMaterial3D
var _crouching := false
var _capsule: CollisionShape3D
var _shell: RigidBody3D
var _last_say := 0.0


func _ready() -> void:
	add_to_group(&"enemies")
	collision_layer = CombatTeam.LAYER_ENEMIES
	collision_mask = CombatTeam.LAYER_WORLD
	floor_snap_length = 0.4
	rng.seed = hash(get_instance_id())
	if archetype == null:
		archetype = preload("res://combat/archetypes/scout.tres")
	_build_collision()
	_build_health()
	_build_model()
	_build_weapon()
	_build_perception()
	brain = EnemyBrain.new()
	brain.setup(self)
	_build_indicator()
	_build_bark()
	if post == Vector3.ZERO:
		post = global_position


# --- Construction ---------------------------------------------------------------------------

func _build_collision() -> void:
	_capsule = CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = archetype.stand_height if archetype else 1.9
	_capsule.shape = shape
	_capsule.position = Vector3.UP * shape.height * 0.5
	add_child(_capsule)


func _build_model() -> void:
	if archetype == null or archetype.model_scene == null:
		return
	model = archetype.model_scene.instantiate() as Node3D
	model.name = "Model"
	add_child(model)
	animator = CombatAnimation.new()
	animator.name = "CombatAnimation"
	add_child(animator)
	animator.attach(model)
	holder = WeaponHolder.new()
	holder.name = "WeaponHolder"
	add_child(holder)
	holder.bind(model)
	if model.has_method("configure_weapon_holder"):
		model.configure_weapon_holder(holder)
	if archetype.weapon and archetype.weapon.model_scene:
		holder.equip(archetype.weapon.model_scene, archetype.weapon.model_scale)
	hitboxes = HitboxRig.new()
	hitboxes.name = "HitboxRig"
	# WARDENs wear hard-shell plate: rounds spark off them rather than throwing fluid.
	hitboxes.armoured = true
	add_child(hitboxes)
	hitboxes.build(model, health, 1.0)


func _build_health() -> void:
	health = HealthComponent.new()
	health.name = "Health"
	health.max_health = archetype.max_health if archetype else 100.0
	health.team = CombatTeam.Team.WARDEN
	health.max_posture = 100.0
	add_child(health)
	for plate_id in (archetype.plate_bones if archetype else PackedStringArray()):
		var bones: Array = PLATE_BONES.get(plate_id, [])
		if bones.is_empty():
			continue
		health.add_plate(plate_id, PackedStringArray(bones), archetype.plate_health)
	health.died.connect(_on_died)
	health.damaged.connect(_on_damaged)
	health.posture_broken.connect(_on_posture_broken)


func _build_weapon() -> void:
	gun = GunController.new()
	gun.name = "Gun"
	add_child(gun)
	if archetype and archetype.weapon:
		gun.configure(archetype.weapon, holder, self, null, animator, rng.randi())
		gun.team = CombatTeam.Team.WARDEN
		gun.infinite_reserve = true
		# His own plating is between his carbine and the runner: his rounds must not stop on it.
		gun.shooter_rig = hitboxes


func _build_perception() -> void:
	perception = EnemyPerception.new()
	perception.name = "Perception"
	add_child(perception)
	perception.configure(archetype, (archetype.stand_height if archetype else 1.9) * 0.9)
	perception.state_changed.connect(_on_stealth_changed)


func _build_indicator() -> void:
	_indicator = Node3D.new()
	_indicator.name = "StealthIndicator"
	_indicator.position = Vector3.UP * ((archetype.stand_height if archetype else 1.9) + 0.42)
	add_child(_indicator)
	_indicator_panel = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.30, 0.30)
	_indicator_panel.mesh = quad
	_indicator_material = StandardMaterial3D.new()
	_indicator_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_indicator_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_indicator_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_indicator_material.albedo_color = Color(0.04, 0.04, 0.05, 0.85)
	_indicator_material.emission_enabled = true
	_indicator_material.emission = Color("#eddd5c")
	_indicator_material.emission_energy_multiplier = 1.2
	_indicator_panel.material_override = _indicator_material
	_indicator.add_child(_indicator_panel)
	_indicator_label = Label3D.new()
	_indicator_label.font = load("res://assets/ui/fonts/SpaceMono-Bold.ttf") as Font
	_indicator_label.font_size = 64
	_indicator_label.pixel_size = 0.0035
	_indicator_label.outline_size = 0
	_indicator_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_indicator_label.position = Vector3(0.0, 0.0, 0.02)
	_indicator_label.text = ""
	_indicator.add_child(_indicator_label)
	_indicator.visible = false


func _build_bark() -> void:
	_bark_label = Label3D.new()
	_bark_label.font = load("res://assets/ui/fonts/SpaceMono-Bold.ttf") as Font
	_bark_label.font_size = 40
	_bark_label.pixel_size = 0.0018
	_bark_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bark_label.modulate = Color("#e6e8e3")
	_bark_label.outline_size = 8
	_bark_label.outline_modulate = Color(0, 0, 0, 0.85)
	_bark_label.position = Vector3.UP * ((archetype.stand_height if archetype else 1.9) + 0.16)
	_bark_label.text = ""
	_bark_label.visible = false
	add_child(_bark_label)


# --- Loop -----------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	time += delta
	if dead:
		return
	_update_bark(delta)
	if takedown_locked:
		return
	_update_stagger(delta)
	perception.tick(delta, self, _candidates())
	if perception.is_aware() and perception.time_since_seen() < 0.5:
		threat = perception.last_seen
	brain.tick(delta)
	_update_aim(delta)
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	move_and_slide()
	_update_indicator()


func _candidates() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(&"player"):
		var player := node as Node3D
		if player and is_instance_valid(player):
			out.append(player)
	return out


func _update_aim(delta: float) -> void:
	if gun == null or gun.definition == null:
		return
	if perception.is_alerted():
		if _reaction_left > 0.0:
			_reaction_left -= delta
		var point := _target_point()
		_aim_point = point
		gun.set_aim_point(point)
		gun.aim_error_degrees = current_accuracy()
		gun.movement_ratio = clampf(get_horizontal_speed() / maxf(archetype.run_speed, 0.1), 0.0, 1.0)
		gun.set_trigger(_fire_request and _reaction_left <= 0.0)
		if _fire_request:
			_face_toward(point, delta, 10.0)
	else:
		gun.set_trigger(false)


func _target_point() -> Vector3:
	var target_node: Node3D = perception.target
	if target_node == null or not is_instance_valid(target_node):
		return perception.last_seen
	var point := target_node.global_position + Vector3.UP * 1.15
	if perception.can_see_target:
		return point
	return perception.last_seen


func current_accuracy() -> float:
	if archetype == null:
		return 4.0
	var base := archetype.accuracy_degrees
	base *= 1.0 + clampf(get_horizontal_speed() / maxf(archetype.run_speed, 0.1), 0.0, 1.5) * 1.1
	if not perception.can_see_target:
		base *= 1.8
	return base


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


# --- Movement helpers used by the brain -----------------------------------------------------

func move_to(point: Vector3, speed: float, delta: float, stop_distance := 0.7) -> bool:
	var flat := Vector3(point.x, global_position.y, point.z)
	var to := flat - global_position
	if to.length() <= stop_distance:
		velocity.x = 0.0
		velocity.z = 0.0
		return true
	var direction := _avoid(to.normalized())
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	_face_toward(global_position + direction, delta, 8.0)
	return false


func stop_moving() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _avoid(direction: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3.UP * 0.9
	var exclude: Array[RID] = [get_rid()]
	for angle in [0.0, 0.45, -0.45, 1.0, -1.0, 1.7, -1.7]:
		var probe := direction.rotated(Vector3.UP, angle)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			origin, origin + probe * 1.3, CombatTeam.SIGHT_MASK, exclude))
		if hit.is_empty():
			return probe
	return -direction


func _face_toward(point: Vector3, delta: float, sharpness := 8.0) -> void:
	var flat := Vector3(point.x, global_position.y, point.z) - global_position
	if flat.length() < 0.05:
		return
	var target_yaw := atan2(-flat.x, -flat.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-sharpness * delta))


func get_facing() -> Vector3:
	return -global_transform.basis.z


# --- Combat interface -----------------------------------------------------------------------

func aim_at(point: Vector3) -> void:
	_aim_point = point
	if gun:
		gun.set_aim_point(point)


func set_fire(enabled: bool) -> void:
	_fire_request = enabled


func can_see_target() -> bool:
	return perception.can_see_target


func target_position() -> Vector3:
	return _target_point()


func set_crouching(value: bool) -> void:
	if _crouching == value:
		return
	_crouching = value
	if animator:
		animator.crouching = value


func is_crouching() -> bool:
	return _crouching


# --- Cover ----------------------------------------------------------------------------------

func request_cover(wanted_range := 12.0) -> bool:
	var occupied: Array[Vector3] = []
	if squad:
		for member in squad.members:
			if member != self and is_instance_valid(member):
				occupied.append((member as Node3D).global_position)
	var found := CoverFinder.find_cover(self, threat, wanted_range, occupied)
	if found.is_empty():
		return false
	cover = found
	cover_age = 0.0
	return true


func has_cover() -> bool:
	return not cover.is_empty()


func clear_cover() -> void:
	cover = {}


func at_cover(margin := 0.9) -> bool:
	if cover.is_empty():
		return false
	return (cover[&"position"] as Vector3).distance_to(Vector3(global_position.x, cover[&"position"].y, global_position.z)) <= margin


func move_to_cover(delta: float, speed := -1.0) -> bool:
	if cover.is_empty():
		return false
	var run := speed if speed > 0.0 else (archetype.run_speed if archetype else 4.5)
	return move_to(cover[&"position"], run, delta, 0.6)



# --- Reactions ------------------------------------------------------------------------------

func _on_stealth_changed(state: int, previous: int) -> void:
	if previous == StealthState.State.UNAWARE and state != StealthState.State.UNAWARE:
		_reaction_left = archetype.reaction_time if archetype else 0.35
		if squad and state == StealthState.State.ALERTED:
			squad.broadcast_alert(perception.last_seen, self)
	stealth_changed.emit(self, state)
	if state == StealthState.State.ALERTED and time - _last_say > 2.0:
		say("CONTACT // %s" % _compass(perception.last_seen))
		_last_say = time


func receive_squad_alert(position: Vector3) -> void:
	if dead:
		return
	perception.receive_alert(position)
	threat = position


func receive_sound(position: Vector3) -> void:
	if dead:
		return
	perception.hear(position, 1.0)
	threat = position


func _on_damaged(info: DamageInfo, result: Dictionary) -> void:
	if bool(result.get(&"friendly", false)):
		if time - _last_say > 3.0:
			say("CHECK FIRE")
			_last_say = time
		return
	if dead:
		return
	last_damage_time = time
	if not is_takedown_locked():
		if animator and rng.randf() < 0.5:
			animator.play(&"hit_react")
	if perception.state != StealthState.State.ALERTED:
		perception.receive_alert(info.position - info.direction * 6.0)
	threat = info.position
	if squad:
		squad.broadcast_alert(info.position)
	if time - _last_say > 2.4 and float(result.get(&"dealt", 0.0)) > 0.0:
		say(archetype.bark_lines[rng.randi() % maxi(archetype.bark_lines.size(), 1)] if archetype and not archetype.bark_lines.is_empty() else "CONTACT")
		_last_say = time


func _on_posture_broken() -> void:
	if dead:
		return
	staggered = true
	_stagger_left = 1.5
	add_to_group(&"takedown_ready")
	if animator:
		animator.staggered = true
	set_fire(false)
	say("STAGGERED")


func _update_stagger(delta: float) -> void:
	if not staggered:
		return
	_stagger_left -= delta
	if _stagger_left <= 0.0:
		staggered = false
		remove_from_group(&"takedown_ready")
		if animator:
			animator.staggered = false


## A shock stun: the body and the trigger stop for `seconds`, on the same clock as the posture
## stagger, so a second hit never shortens the hold. This is what the tendril lash's stun lands on.
func stun(seconds: float) -> void:
	if dead or seconds <= 0.0:
		return
	staggered = true
	_stagger_left = maxf(_stagger_left, seconds)
	add_to_group(&"takedown_ready")
	if animator:
		animator.staggered = true
	set_fire(false)


## Seconds of stun left, for tests and for the HUD's readability of a hit.
func stun_left() -> float:
	return maxf(_stagger_left, 0.0) if staggered else 0.0


func is_staggered() -> bool:
	return staggered


## True for a few seconds after taking a hit, which is what pulls skirmishers into cover.
func under_fire() -> bool:
	return time - last_damage_time < 4.0


func is_alive() -> bool:
	return not dead


func is_takedown_locked() -> bool:
	return takedown_locked


func health_fraction() -> float:
	if health == null:
		return 1.0
	return health.health / maxf(health.max_health, 1.0)


# --- Takedown interface ---------------------------------------------------------------------

func takedown_state() -> StringName:
	if dead or takedown_locked:
		return &"none"
	if staggered:
		return &"staggered"
	if perception.state == StealthState.State.UNAWARE:
		return &"unaware"
	return &"none"


func begin_takedown(attacker: Node3D) -> void:
	takedown_locked = true
	set_fire(false)
	stop_moving()
	if gun:
		gun.stop()
	if attacker:
		_face_toward(attacker.global_position, 1.0, 30.0)
	if animator:
		animator.play(&"hit_react")


func receive_takedown(attacker: Node) -> void:
	var info := DamageInfo.make(9999.0, DamageInfo.Zone.HEAD, DamageInfo.Kind.BLADE,
		CombatTeam.Team.RUNNER, attacker, get_facing() * -1.0, global_position + Vector3.UP * 1.2, &"takedown")
	info.is_takedown = true
	health.apply_damage(info)


func end_takedown() -> void:
	takedown_locked = false


func has_id_chip() -> bool:
	return archetype != null and archetype.has_id_chip


func chip_id() -> StringName:
	return archetype.chip_id if archetype else &""


func display_name() -> String:
	return archetype.display_name if archetype else "WARDEN"


func get_health() -> HealthComponent:
	return health


func get_animator() -> CombatAnimation:
	return animator


# --- Death ----------------------------------------------------------------------------------

func _on_died(info: DamageInfo) -> void:
	if dead:
		return
	dead = true
	brain_state = &"dead"
	brain_state_changed.emit(self, brain_state)
	remove_from_group(&"enemies")
	remove_from_group(&"takedown_ready")
	add_to_group(&"enemy_shells")
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	if gun:
		gun.stop()
		gun.set_physics_process(false)
	if perception:
		perception.set_physics_process(false)
	if animator:
		animator.dead = true
	set_fire(false)
	VfxBridge.death_burst(global_position + Vector3.UP * 1.1,
		archetype.accent_color if archetype else Color("#ff2a3d"))
	say("SHELL DOWN")
	if squad:
		squad.notify_death(self)
	_drop_magazine(info)
	_collapse(info)
	died.emit(self)


## A gunshot kill can shake a magazine loose. Anything else — the blade cone, a takedown, a blast,
## a fall — leaves the pouch with the body, which is what keeps a melee run from farming ammunition.
func _drop_magazine(info: DamageInfo) -> void:
	if archetype == null or info == null:
		return
	if info.kind != DamageInfo.Kind.BALLISTIC:
		return
	if archetype.ammo_drop_type == &"" or archetype.ammo_drop_rounds <= 0:
		return
	if archetype.ammo_drop_chance <= 0.0 or rng.randf() > archetype.ammo_drop_chance:
		return
	var at := global_position + Vector3.UP * AmmoDrop.DROP_HEIGHT + get_facing() * 0.45
	AmmoDrop.spawn(get_parent(), at, archetype.ammo_drop_type, archetype.ammo_drop_rounds,
			archetype.id)


func _collapse(info: DamageInfo) -> void:
	var host := get_parent()
	if host == null or model == null:
		return
	_shell = RigidBody3D.new()
	_shell.name = "Shell"
	_shell.mass = 78.0
	_shell.collision_layer = 0
	_shell.collision_mask = CombatTeam.LAYER_WORLD | CombatTeam.LAYER_PLAYER
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.5
	shape.shape = capsule
	_shell.add_child(shape)
	host.add_child(_shell)
	_shell.global_position = global_position + Vector3.UP * 0.95
	if model.get_parent():
		model.get_parent().remove_child(model)
	_shell.add_child(model)
	model.transform = Transform3D(Basis.IDENTITY, Vector3.DOWN * 0.95)
	var push := info.direction if info else get_facing()
	_shell.apply_impulse(push.normalized() * 240.0 + Vector3.UP * 30.0)
	_shell.angular_velocity = Vector3(rng.randf_range(-2.0, 2.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-2.0, 2.0))
	_freeze_shell_after = 7.0


func _process(delta: float) -> void:
	if _freeze_shell_after > 0.0:
		_freeze_shell_after -= delta
		if _freeze_shell_after <= 0.0 and is_instance_valid(_shell):
			_shell.freeze = true


# --- Presentation ---------------------------------------------------------------------------

func say(line: String) -> void:
	if _bark_label == null:
		return
	_bark_label.text = line
	_bark_label.visible = true
	_bark_left = 2.4
	callout.emit(self, line)


func _update_bark(delta: float) -> void:
	if _bark_left > 0.0:
		_bark_left -= delta
		if _bark_left <= 0.0 and _bark_label:
			_bark_label.visible = false


func _update_indicator() -> void:
	if _indicator == null:
		return
	var state := perception.state
	var visible := state != StealthState.State.UNAWARE and not dead
	_indicator.visible = visible
	if not visible:
		return
	var color := StealthState.color(state)
	_indicator_material.albedo_color = Color(color.r, color.g, color.b, 0.16)
	_indicator_material.emission = color
	_indicator_material.emission_energy_multiplier = 1.8 if state == StealthState.State.ALERTED else 0.9
	_indicator_label.text = StealthState.glyph(state)
	_indicator_label.modulate = color


func _compass(at: Vector3) -> String:
	var to := at - global_position
	var angle := rad_to_deg(atan2(to.x, -to.z))
	if angle < 0.0:
		angle += 360.0
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	return names[int(round(angle / 45.0)) % 8]


func request_reinforcements() -> void:
	if squad:
		say("RELIEF // SECTOR %s" % _compass(post))
		squad.request_reinforcements(global_position)
	reinforcement_requested.emit(self, global_position)
