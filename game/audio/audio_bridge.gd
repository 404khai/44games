## Gameplay bridge (autoload "AudioBridge"): turns the game's existing signals into sound.
##
## It connects itself to whatever appears in the scene tree, so gameplay threads do not have to
## touch it and it never becomes a dependency of gameplay code:
##
##   ThirdPersonCharacter.action_triggered(action)   fire, reload, weapon_swap, melee, heal
##   ThirdPersonCharacter.landed(fall_speed)        landing weight, soft or hard
##   ThirdPersonCharacter.vaulted(height)            vault scuff plus a footfall
##   ThirdPersonCharacter.locomotion_state_changed   gait, for the footstep cadence
##   SliceDirector.objective_activated/completed     objective and checkpoint cues
##   SliceDirector.clearance_granted                 the clearance sting
##   SliceDirector.gate_opened                       a groan from the gate that moved
##   PauseMenu.resumed                               a UI back tick
##   every BaseButton (menu, pause, HUD)              ui.move on focus, ui.confirm on press
##
## Vegetation (docs/vegetation-interaction.md): the surface resolver asks the `Vegetation` autoload
## first, so a step in grass, leaf litter, gravel, a puddle or mud gets its own event; footsteps and
## landings inside a stand also add contact ambience (grass brush, bush, branch, twig) and are routed
## through a dulled bus, because the plants muffle the body that is hiding in them.
##
## Hooks the combat, AI, VFX and mission threads call directly (documented in docs/audio-guide.md):
##
##   Audio.play_weapon_fire(&"rifle", muzzle_position, true)     enemy or distant shooter
##   Audio.play_impact(&"metal", hit_position)                    bullet impact by surface
##   Audio.play_sword(&"parry", blade_position)                   sword contact
##   Audio.play_footstep(&"officer", &"metal", feet_position)     enemy footfalls
##   Audio.play(&"impact.whizzby", near_miss_position)            round passing the camera
##   Audio.play_ui(&"ui.damage") / Audio.set_low_health(true)     damage and low-health heartbeat
##   Audio.music.set_state(&"combat")                             combat music layer in/out
##   Audio.ambience.play_set(&"facility")                         entering the facility
##   Audio.duck("music", -8.0, 0.6)                               dialogue or cinematic
extends Node

const STRIDE := 1.05          # metres between footfalls at a run
const STRIDE_CROUCH := 0.72

var player: ThirdPersonCharacter
var director: SliceDirector

## Surfaces the sole lands *through* rather than on: they take contact ambience as well as a step.
const VEGETATION_SURFACES: Array[StringName] = [&"grass", &"leaf"]
const CONTACT_CHANCE_GRASS := 0.55          # a coat brushing grass every other step, not every step
const CONTACT_CHANCE_BUSH := 1.0
const TWIG_CHANCE := 0.16                   # one dead twig in six steps through leaf litter
const CONTACT_VOLUME_DB := -3.0

var _stride_accum := 0.0
var _state: StringName = &"idle"
var _weapon_index := 0
var _reload_token := 0
var _enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().node_added.connect(_on_node_added)
	_scan()


func _exit_tree() -> void:
	_enabled = false


func _scan() -> void:
	for node in get_tree().root.find_children("*", "", true, false):
		_on_node_added(node)


func _on_node_added(node: Node) -> void:
	if node is ThirdPersonCharacter and (player == null or not is_instance_valid(player)):
		_bind_player(node as ThirdPersonCharacter)
	elif node is SliceDirector and (director == null or not is_instance_valid(director)):
		_bind_director(node as SliceDirector)
	elif node is BaseButton:
		_bind_button(node as BaseButton)
	elif node is CanvasLayer and node.has_signal(&"resumed"):
		_bind_pause_menu(node)


## Menu and HUD buttons get audio without touching the UI scripts: focus and click are the two
## moments every BaseButton already reports.
func _bind_button(button: BaseButton) -> void:
	if button.has_meta(&"audio_hooked"):
		return
	button.set_meta(&"audio_hooked", true)
	button.focus_entered.connect(_on_button_focus)
	button.pressed.connect(_on_button_pressed)


func _on_button_focus() -> void:
	Audio.play_ui(&"ui.move")


func _on_button_pressed() -> void:
	Audio.play_ui(&"ui.confirm")


func _bind_pause_menu(menu: Node) -> void:
	if menu.has_meta(&"audio_hooked"):
		return
	menu.set_meta(&"audio_hooked", true)
	menu.connect(&"resumed", _on_paused_resumed)


func _on_paused_resumed() -> void:
	Audio.play_ui(&"ui.back")


func _bind_player(new_player: ThirdPersonCharacter) -> void:
	player = new_player
	player.add_to_group(&"player")
	player.action_triggered.connect(_on_action)
	player.locomotion_state_changed.connect(_on_state_changed)
	player.landed.connect(_on_landed)
	player.vaulted.connect(_on_vaulted)
	Audio.ambience.play_set(&"island")
	Audio.music.set_state(&"explore")


func _bind_director(new_director: SliceDirector) -> void:
	director = new_director
	director.objective_activated.connect(_on_objective_activated)
	director.objective_completed.connect(_on_objective_completed)
	director.clearance_granted.connect(_on_clearance_granted)
	director.gate_opened.connect(_on_gate_opened)


# ---------------------------------------------------------------------------------------------
# weapons
# ---------------------------------------------------------------------------------------------

func current_weapon() -> StringName:
	var definition: CharacterDefinition = Game.selected
	if definition == null:
		return &"pistol"
	if String(definition.id) == "sentinel":
		return &"sword"
	return &"rifle" if _weapon_index == 1 else &"pistol"


func _on_action(action: StringName) -> void:
	if not _enabled or player == null:
		return
	var weapon := current_weapon()
	var position := player.global_position + Vector3.UP * 1.2
	match action:
		&"fire":
			if weapon == &"sword":
				Audio.play_sword(&"swoosh", position)
			else:
				Audio.play_weapon_fire(weapon, position + player.get_facing() * 0.6)
		&"reload":
			if weapon != &"sword":
				_play_reload(weapon, position)
		&"weapon_swap":
			_play_swap(weapon, position)
		&"melee":
			if weapon == &"sword":
				Audio.play_sword(&"swoosh", position)
			else:
				Audio.play_weapon_foley(weapon, &"bolt", position)
		&"heal":
			Audio.play_ui(&"ui.pickup")
		&"interact":
			Audio.play_ui(&"ui.confirm")


func _play_reload(weapon: StringName, position: Vector3) -> void:
	_reload_token += 1
	var token := _reload_token
	Audio.play_weapon_foley(weapon, &"mag_out", position)
	await _after(0.42)
	if token != _reload_token or not is_inside_tree():
		return
	Audio.play_weapon_foley(weapon, &"mag_in", position)
	await _after(0.55)
	if token != _reload_token or not is_inside_tree():
		return
	Audio.play_weapon_foley(weapon, &"bolt", position)


func _after(seconds: float) -> void:
	var timer := get_tree().create_timer(seconds)
	timer.timeout.connect(func() -> void: pass)
	await timer.timeout


func _play_swap(previous: StringName, position: Vector3) -> void:
	if previous == &"sword":
		Audio.play_2d(&"weapon.sword.sheathe", {"bus": "sfx"})
	else:
		Audio.play_weapon_foley(previous, &"holster", position)
	_weapon_index = 0 if _weapon_index == 1 else 1
	var next := current_weapon()
	await _after(0.14)          # holster, reach, draw: two foley sounds, not one stack
	if not is_inside_tree():
		return
	if next == &"sword":
		Audio.play_2d(&"weapon.sword.draw", {"bus": "sfx"})
	else:
		Audio.play_weapon_foley(next, &"draw", position)


# ---------------------------------------------------------------------------------------------
# movement
# ---------------------------------------------------------------------------------------------

func _on_state_changed(state: StringName) -> void:
	_state = state
	if state == &"jump":
		# the controller emits jump at takeoff and fall at apex: only one of them is a launch
		_stride_accum = 0.0
		Audio.play(_jump_event(), player.global_position)
	elif state == &"fall" or state == &"vault" or state == &"mantle":
		_stride_accum = 0.0


func _on_landed(fall_speed: float) -> void:
	if player == null:
		return
	var position := player.global_position
	if fall_speed > 8.0:
		Audio.play(&"movement.player.land_hard", position)
	elif VEGETATION_SURFACES.has(_surface_under(position)):
		# landing in a stand is its own event: no sole transient, the plants take the mass
		Audio.play(&"movement.land_vegetation", position)
		if Vegetation.cover_mask(position) & Vegetation.Cover.SHRUB:
			Audio.play(&"contact.bush_heavy", position)
	else:
		Audio.play(StringName("movement.%s.land" % _runner_id()), position)
	_emit_footstep(-5.0, true)


func _on_vaulted(_height: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_emit_footstep(0.0, true)


func _runner_id() -> StringName:
	var definition: CharacterDefinition = Game.selected
	var id := String(definition.id) if definition != null else "killshot"
	return StringName(id if ["killshot", "sentinel"].has(id) else "killshot")


func _jump_event() -> StringName:
	return StringName("movement.%s.jump" % _runner_id())


func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or not _enabled:
		return
	if not player.is_on_floor():
		return
	var speed := player.get_horizontal_speed()
	if speed < 0.35:
		_stride_accum = 0.0
		return
	var stride := STRIDE_CROUCH if player.is_crouching else STRIDE
	if player.is_sprinting:
		stride *= 1.25
	_stride_accum += speed * delta
	if _stride_accum >= stride:
		_stride_accum -= stride
		_emit_footstep(0.0, false)


## One footfall: the surface, the muffling when it is vegetation, and the foliage contact that goes
## with it. `forced` skips the contact roll for landings, which already made their own noise.
func _emit_footstep(volume_db: float, forced: bool) -> void:
	if player == null or not is_instance_valid(player):
		return
	var position := player.global_position
	var surface := _surface_under(position)
	var options := {"volume_db": volume_db, "no_occlusion": true}
	if VEGETATION_SURFACES.has(surface):
		options["muffle"] = 0.7
		options["volume_db"] = volume_db - 1.5
	Audio.play_footstep(_runner_id(), surface, position, options)
	if not forced:
		contact_ambience(position, surface)


## What the stand itself does as the body goes through it: a coat brushing tall grass, a shoulder
## into a shrub, a low branch, the occasional dead twig. Driven by the same footfall cadence, so it
## never runs on its own clock. Public because the vegetation suite drives it directly.
func contact_ambience(position: Vector3, surface: StringName) -> void:
	var mask := Vegetation.cover_mask(position)
	if mask == 0:
		return
	var sprinting := player != null and player.is_sprinting
	if mask & Vegetation.Cover.SHRUB:
		if randf() <= CONTACT_CHANCE_BUSH:
			Audio.play(&"contact.bush_heavy" if sprinting else &"contact.bush_light", position,
				{"volume_db": CONTACT_VOLUME_DB})
		if randf() < 0.22:
			Audio.play(&"contact.branch", position, {"volume_db": CONTACT_VOLUME_DB - 2.0})
		return
	if surface == &"leaf":
		if randf() <= TWIG_CHANCE:
			Audio.play(&"contact.twig_snap", position, {"volume_db": CONTACT_VOLUME_DB - 3.0})
		return
	if surface == &"grass" and randf() <= CONTACT_CHANCE_GRASS:
		var trim := -2.0 if sprinting else 0.0
		Audio.play(&"contact.grass_brush", position,
			{"volume_db": CONTACT_VOLUME_DB + trim, "pitch": 0.94 if sprinting else 1.0})
		if _runner_id() == &"sentinel":
			# the cape trails a beat behind the boot
			Audio.play(&"contact.grass_brush", position + player.get_facing() * -0.4,
				{"volume_db": CONTACT_VOLUME_DB - 6.0, "pitch": 1.06})


## What the player is standing on, in priority order:
##
##   1. a collider that declares itself with `node.set_meta("surface", "metal")` — a level's own word
##      is final, so a facility floor never becomes gravel just because it stands on the pad;
##   2. the plants underfoot (`Vegetation.surface_at`), which are height-limited to the ground they
##      grow from and so cannot answer for a body three floors up;
##   3. the island's own loose ground (`Vegetation.ground_at`: gravel, water, mud) — but only when
##      the ray landed on the terrain, not on a deck or a floor above it;
##   4. the material the collider's name implies, then concrete.
func _surface_under(position: Vector3) -> StringName:
	var space := player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(position + Vector3.UP * 0.3,
		position + Vector3.DOWN * 0.7)
	query.exclude = [player.get_rid()]
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	var collider_node: Node = null
	if not hit.is_empty() and hit.get("collider") is Node:
		collider_node = hit["collider"] as Node
	if collider_node != null and collider_node.has_meta(&"surface"):
		return StringName(str(collider_node.get_meta(&"surface")))
	var vegetation := Vegetation.surface_at(position)
	if vegetation != &"":
		return vegetation
	if _is_terrain(collider_node):
		var ground := Vegetation.ground_at(position)
		if ground != &"":
			return ground
	var cursor := collider_node
	for _depth in 4:
		if cursor == null:
			break
		var label := String(cursor.name).to_lower()
		if label.contains("metal") or label.contains("steel") or label.contains("grate"):
			return &"metal"
		if label.contains("soil") or label.contains("terrain") or label.contains("grass") \
				or label.contains("island") or label.contains("dirt"):
			return &"soil"
		cursor = cursor.get_parent()
	return &"concrete"


## The island's own surface: no collider under the ray, or the collider is the terrain itself.
func _is_terrain(under: Node) -> bool:
	if under == null:
		return true
	var cursor := under
	for _depth in 3:
		if cursor == null:
			break
		var label := String(cursor.name).to_lower()
		if label.contains("terrain") or label.contains("island") or cursor is IslandTerrain:
			return true
		cursor = cursor.get_parent()
	return false


# ---------------------------------------------------------------------------------------------
# mission
# ---------------------------------------------------------------------------------------------

func _on_objective_activated(_objective: LevelObjective) -> void:
	Audio.play_ui(&"ui.objective")


func _on_objective_completed(_objective: LevelObjective) -> void:
	Audio.play_ui(&"ui.checkpoint")


func _on_clearance_granted(_clearance: StringName) -> void:
	Audio.play_ui(&"ui.clearance_granted")


func _on_gate_opened(gate_id: StringName) -> void:
	var gate: Variant = director.gates.get(gate_id) if director != null else null
	var at := Vector3.ZERO
	if gate is Node3D:
		at = (gate as Node3D).global_position
	elif player != null:
		at = player.global_position
	Audio.play(&"ambience.facility.moan_1", at)
