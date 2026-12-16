## The opening: the bay, the player's own jump, and the dive.
##
## Three beats, in the order the player experiences them:
##
## 1. **Bay.** The camera starts where the runner's eyes are, inside the drop bay with the ramp open
##    ahead, and pulls back to the shoulder rig over a few seconds. It ends with control handed to
##    the player standing at the ramp — not at the landing. The runner walks the last stride on
##    their own, or gets shoved up to the lip by the squad.
## 2. **Dive.** Jumping at the lip turns the runner over into a head-down dive. The camera swings
##    above and behind the body, so the player is looking at the runner's back with the island
##    dropping away below. After one second of framing the player steers: the fall's heading and
##    its steepness, tracking the marked landing zone.
## 3. **Landing.** The flare is the player's to spend, and the impact is whatever speed they
##    arrive at. Then control hands over for good at the drop zone.
##
## The sequence runs off `advance(delta)` rather than `_process`, so the smoke suite can step it
## deterministically, and it builds the level's own world (`LevelParts`) rather than a stand-in, so
## the island below is the island the mission plays on.
class_name IntroCinematic
extends Node3D

signal beat_changed(beat: int)
signal finished(skipped: bool)
signal jumped()
signal flared(speed_before: float)
signal touched_down(impact_speed: float)

enum Beat { BAY, EDGE, DIVE, FLARE, LANDED }

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const MODELS := {
	&"killshot": "res://scenes/cinematic/runner_killshot.tscn",
	&"sentinel": "res://scenes/cinematic/runner_sentinel.tscn",
	&"neuromancer": "res://scenes/cinematic/runner_neuromancer.tscn",
}
## What each runner brings through the door. The netrunner's deck is part of his body, so he has no
## prop: he carries it on his forearm like he does everywhere else.
## The idle each runner's own clip set stands in, for reading the hold the mission starts from.
const IDLE_CLIPS := {
	&"killshot": &"KS_Loco_Idle",
	&"sentinel": &"Sentinel_Idle",
	&"neuromancer": &"Neuromancer_Idle",
}
const WEAPONS := {
	&"killshot": &"rifle",
	&"sentinel": &"sword",
	&"neuromancer": &"",
}
const PRESETS: Array[Dictionary] = [
	{"name": "Exterior Haze", "scene": "res://environments/preset_exterior_haze.tscn"},
	{"name": "Drop Storm", "scene": "res://environments/preset_drop_storm.tscn"},
	{"name": "Interior Facility", "scene": "res://environments/preset_interior_facility.tscn"},
]

@export_group("Timing")
## The short camera move inside the bay, from the runner's eyes back to the shoulder rig.
@export var bay_intro_seconds := 6.5
## Framing the dive before the player's stick starts steering it.
@export var dive_framing_seconds := 1.0
## How long the runner stands in control on the drop zone before the level takes over.
@export var link_seconds := 1.4
## The squad shoves an idle runner toward the ramp after this long in the bay.
@export var nudge_after := 9.0
@export var nudge_repeat := 6.5
@export_group("Drop")
## Altitude of the bay above the landing zone.
@export var drop_height := 440.0
## How far upwind of the landing zone the bay sits, so the dive carries onto the marker.
@export var approach_distance := 240.0
## Below this height the flare is offered; below `flare_prompt_height` the visor insists.
@export var flare_min_height := 110.0
@export var flare_prompt_height := 80.0
@export var landing_hold := 0.55
@export_group("Setup")
@export var preset_index := 0
@export var forced_runner: StringName = &""
## Showcase scenes replay from the top even when the game has already played the intro. The game
## flow leaves it false so a quit mid-sequence resumes at the beat it stopped on.
@export var replay := false
## Showcase: hold a slow orbit on the runner after touchdown instead of leaving the scene.
@export var hold_after_landing := false

var beat: Beat = Beat.BAY
var handed_off := false
var clock := 0.0
var beat_time := 0.0
var player: ThirdPersonCharacter
var bay: DropBay
var terrain: IslandTerrain
var hud: VisorHud
var cam: Camera3D
var wind: WindFx
var pose: ProceduralPose
var carry: CarryPose
## The touchdown itself: solved on the rig from the impact speed, not posed from a table.
var landing: LandingStance
## The arm rotations the idle clip holds, sampled once when the landing is set up.
var _ready_arms_cache := {}
var definition: CharacterDefinition
var dive := FallSim.new()
var zone: LandingZone
## Where the marker stands: the fall's target, not a magnet.
var zone_point := Vector3.ZERO
## Where the runner actually touched down.
var landing_point := Vector3.ZERO
var impact_speed := 0.0
var flared_at := -1.0

var _world: Node3D
var _model: Node3D
var _hooks: Dictionary = {}
var _squad: Array[Node3D] = []
var _squad_poses: Array[ProceduralPose] = []
var _squad_carries: Array[CarryPose] = []
var _squad_mate_ids: Array[StringName] = []
var _squad_phase := 0.0
var _door_dir := Vector3.FORWARD
var _door_yaw := 0.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _mouse_steer := Vector2.ZERO
var _steer := Vector2.ZERO
var _jump_requested := false
var _flare_requested := false
var _nudged_at := -1.0
var _nudge_cool := 0.0
var _nudging := false
var _nudge_from := Vector3.ZERO
var _nudge_target := Vector3.ZERO
var _nudge_clock := 0.0
var _landing_clock := 0.0
var _impact_pose := RunnerPoses.dive()
var _impact_flash := 0.0
var _prompt_restore := 0.0
var _jump_fov := 70.0
var _handoff_done := false
var _finished_emitted := false
var _departed := false
var _link_left := 0.0
var _preset: Node3D
var _env: Environment
## The preset's fog as authored; `_update_fog` never writes a value this node does not derive from it.
var _fog_base: Environment
var _puff: GPUParticles3D
var _shake := FastNoiseLite.new()
var _shake_clock := 0.0
var _flare_boost := 0.0
var _fall_offset := Vector3.ZERO
var _altitude := 0.0
var _zone_screen := Vector2.ZERO
var _zone_on_screen := false


func _ready() -> void:
	_shake.seed = 4471
	_shake.frequency = 0.6
	_build_world()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var resume := 0 if replay else int(Game.intro_progress)
	if resume >= int(Beat.DIVE):
		resume = int(Beat.LANDED)
	_enter_beat(resume as Beat, true)


func _process(delta: float) -> void:
	advance(delta)


func _unhandled_input(event: InputEvent) -> void:
	if handed_off or _finished_emitted:
		return
	if event.is_action_pressed(&"ui_cancel"):
		skip()
		return
	if event.is_action_pressed(&"debug_cycle_environment"):
		apply_preset((preset_index + 1) % PRESETS.size())
		return
	if beat == Beat.BAY:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var motion := (event as InputEventMouseMotion).screen_relative
			_look_yaw = clampf(_look_yaw - motion.x * 0.0016, deg_to_rad(-52.0), deg_to_rad(52.0))
			_look_pitch = clampf(_look_pitch + motion.y * 0.0016, deg_to_rad(-22.0), deg_to_rad(46.0))
		return
	if beat == Beat.EDGE:
		if event.is_action_pressed(&"jump"):
			_jump_requested = true
		elif event.is_action_pressed(&"crouch"):
			# Crouch at the lip is "get down", not "leap": it just walks the runner back a step.
			player.velocity += _door_dir * -1.2
		return
	if beat == Beat.DIVE:
		if event.is_action_pressed(&"jump") or event.is_action_pressed(&"crouch"):
			_flare_requested = true
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var motion := (event as InputEventMouseMotion).screen_relative
			_mouse_steer += Vector2(motion.x, motion.y) * 0.006
			_mouse_steer = _mouse_steer.clamp(Vector2(-1.0, -1.0), Vector2(1.0, 1.0))


# --- Public API -------------------------------------------------------------

func skip() -> void:
	if handed_off:
		return
	_land(true)


## Steps the sequence by one frame. Exposed so tests and capture tools can drive it headlessly.
func advance(delta: float) -> void:
	if not is_inside_tree():
		return
	clock += delta
	beat_time += delta
	if hold_after_landing and beat == Beat.LANDED:
		# A held landing still has to play its own recovery: the frame the showcase holds on is the
		# ready stance, not the absorb caught mid-fall.
		_step_landed(delta)
		_showcase_orbit(delta)
		return
	match beat:
		Beat.BAY:
			_step_bay(delta)
		Beat.EDGE:
			_step_edge(delta)
		Beat.DIVE:
			_step_dive(delta)
		Beat.FLARE:
			_step_dive(delta)
		Beat.LANDED:
			_step_landed(delta)
	if _departed:
		return
	_update_ambience(delta)


func total_seconds() -> float:
	return bay_intro_seconds + 2.0 + 12.0


func state() -> StringName:
	return [&"bay", &"edge", &"dive", &"flare", &"landed"][int(beat)]


## What the smoke suite and the capture rig drive instead of a keyboard.
func trigger_jump() -> void:
	_jump_requested = true


func trigger_flare() -> void:
	_flare_requested = true


## Speed the fall would land at from here, with or without a flare. The suite uses this to prove
## the flare is what changes the landing.
func impact_estimate(with_flare: bool) -> float:
	return dive.predict_impact(_surface_height(dive.position.x, dive.position.z), with_flare)


func dive_altitude() -> float:
	return _ground_altitude(dive.position)


func is_at_bay_edge() -> bool:
	return bay != null and bay.is_at_edge(player.global_position)


func landing_transform() -> Transform3D:
	var yaw := _facility_yaw()
	return Transform3D(Basis(Vector3.UP, yaw), landing_point)


# --- World ------------------------------------------------------------------

func _build_world() -> void:
	_set_preset(preset_index)
	_world = Node3D.new()
	_world.name = "World"
	add_child(_world)
	# The intro plays on the level's own island: same terrain, same exterior dressing, same
	# planting and the same facility shell the mission uses, so the fall is a view of the real map
	# and the landing is a real place rather than a set the level then contradicts.
	terrain = LevelParts.make_terrain(_world)
	_merge(LevelParts.make_exterior(_world, terrain))
	_merge(LevelParts.make_facility(_world))
	LevelParts.make_vegetation(_world, terrain)
	LevelParts.tune_environment(_world)
	_update_fog()

	zone_point = _choose_landing_point()
	landing_point = zone_point
	zone = LandingZone.new()
	zone.name = "LandingZone"
	zone.caption = "LZ 07"
	zone.add_to_group(&"objective_marker")
	add_child(zone)
	# The marker stands on the plate's top face, not on the terrain under the platform.
	zone.place(zone_point, zone_point.y)

	_build_bay()
	_build_runner()
	_build_camera()
	_build_hud()
	_build_squad()


func _merge(part: Dictionary) -> void:
	for key in part:
		_hooks[key] = part[key]


## The landing zone: the mission's own drop plate. The marker stands on the poured slab the hazard
## ring is painted on, which is also the anchor the campaign spawns the runner at, so the fall, the
## handoff and the first step of the mission happen on one lit square of ground. (An earlier version
## pushed the point eleven metres toward the facility "so the runner comes down on the lip of the
## apron": with the insertion apron outside the north fence that walk carried the touchdown off the
## slab and onto the fence footing, four metres below the plate, with no light in frame at all.)
func _choose_landing_point() -> Vector3:
	var drop: Variant = _hooks.get("drop")
	if drop is Vector3:
		# The compound authors its drop anchor on the poured plate, which stands 4.5 m above the
		# island terrain on its footings. Taking the terrain height here put the touchdown *under*
		# the slab, inside the platform, which is one of the ways the frame went black.
		return drop
	var base := Vector3(-96.0, 50.0, -208.0)
	base.y = _surface_height(base.x, base.z)
	return base


## The cinematic runner scenes bake the exporter's half turn into the rig (their toes lead +Z), so
## the model's front is +Z while the shoulder rig looks along its own -Z. One direction therefore
## needs two yaws, and the body one is the opposite of the camera one.
func _model_yaw(dir: Vector3) -> float:
	return atan2(dir.x, dir.z)


func _view_yaw(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


func _build_bay() -> void:
	bay = DropBay.new()
	bay.name = "Bay"
	# Upwind of the drop, so the dive runs down the island toward the facility and the player's
	# heading and the landing zone agree from the first frame of the fall.
	var back := Vector3(sin(_facility_yaw() + PI), 0.0, cos(_facility_yaw() + PI))
	bay.position = zone_point + back * approach_distance + Vector3.UP * drop_height
	var bay_yaw := Basis(Vector3.UP, _facility_yaw())
	var bay_tilt := Basis(Vector3.RIGHT, deg_to_rad(19.0)) * Basis(Vector3.BACK, deg_to_rad(3.0))
	bay.basis = bay_yaw * bay_tilt
	add_child(bay)
	_door_dir = (bay.to_global(Vector3(0.0, 0.0, 1.0)) - bay.global_position).normalized()
	_door_yaw = _model_yaw(_door_dir)


func _build_runner() -> void:
	var runner_id: StringName = forced_runner
	definition = Game.selected
	if runner_id != &"":
		var custom_definition := load("res://characters/%s.tres" % runner_id) as CharacterDefinition
		if custom_definition:
			definition = custom_definition
	else:
		runner_id = definition.id if definition != null else &"killshot"
	# A runner without a cinematic model keeps the null scene so the player falls back to the
	# placeholder, the same way character select does; falling back to Killshot's body put another
	# runner inside Killshot's rig whenever a third runner was selected.
	var model_scene: PackedScene = null
	if MODELS.has(runner_id):
		model_scene = load(MODELS[runner_id])
	var custom := definition.duplicate() as CharacterDefinition
	custom.model_scene = model_scene
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.name = "Runner"
	player.definition = custom
	add_child(player)
	player.global_position = bay.edge_mark()
	player.model_root.transform.basis = Basis(Vector3.UP, _door_yaw)
	player.reset_physics_interpolation()
	player.input_enabled = false
	_model = player.model
	if _model:
		var skeleton := _model.find_child("Skeleton3D", true, false) as Skeleton3D
		if skeleton:
			pose = ProceduralPose.new(skeleton)
	_update_pose(RunnerPoses.braced(), 1.0)
	_bind_carry()


## What the runner is holding, every frame of the intro. The player's runner drops with the weapon the
## level will hand him (so nothing pops at the handoff), and the squad carries its own.
func _bind_carry() -> void:
	var runner := definition.id if definition != null else &"killshot"
	var combat := player.get_node_or_null("Combat") as PlayerCombat
	var weapon: Node3D = null
	if combat:
		var wanted: StringName = WEAPONS.get(runner, &"")
		if wanted != &"":
			combat.equip_named(wanted)
		if combat.holder:
			weapon = combat.holder.current_model
	carry = CarryPose.adopt(_model, weapon) if weapon else \
			CarryPose.attach(_model, _weapon_scene(runner))
	if pose != null:
		landing = LandingStance.new(pose, carry)
		var hold := _ready_hold(runner)
		if hold != Transform3D.IDENTITY:
			landing.ready_frame = hold
			landing.has_ready_frame = true
			landing.ready_pose = _ready_arms(runner)


## The weapon frame the runner's own idle clip holds, read off that clip: the landing recovers into
## it, so the last frame of the sequence is the first frame of the locomotion that follows.
func _ready_hold(runner: StringName) -> Transform3D:
	if carry == null or not carry.ready() or _model == null:
		return Transform3D.IDENTITY
	var clip: StringName = IDLE_CLIPS.get(runner, &"")
	if clip == &"":
		return Transform3D.IDENTITY
	var found := _model.find_children("*", "AnimationPlayer", true, false)
	var player: AnimationPlayer = found[0] as AnimationPlayer if not found.is_empty() else null
	if player == null or not player.has_animation(clip):
		return Transform3D.IDENTITY
	var skeletons := _model.find_children("*", "Skeleton3D", true, false)
	var skeleton: Skeleton3D = skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
	if skeleton == null:
		return Transform3D.IDENTITY
	player.play(clip)
	player.seek(0.0, true)
	skeleton.force_update_all_bone_transforms()
	var right := skeleton.find_bone("RightHand")
	var frame := Transform3D.IDENTITY
	if right >= 0:
		frame = carry.frame_from_hand(skeleton.get_bone_global_pose(right))
	_ready_arms_cache = _sample_arms(skeleton)
	# The clip has done its job: leaving it playing would drive the same skeleton after this node
	# updates, and the procedural landing would be painted over by an idle every frame.
	player.stop()
	return frame


## The arms the idle clip holds, sampled off the same clip so the recovery's last frame *is* the
## idle's frame: the weapon's frame alone is not enough, the off hand rests on the weapon where the
## idle puts it, not where the landing's own seat puts it.
func _ready_arms(_runner: StringName) -> Dictionary:
	return _ready_arms_cache


## Every bone the idle turns: the landing hands the whole body over to it, because matching only the
## arms leaves the hands out by however far the spine differs, and the cape is the clip's own business.
func _sample_arms(skeleton: Skeleton3D) -> Dictionary:
	var out := {}
	for index in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(index)
		if bone.begins_with("Cape"):
			continue
		out[bone] = skeleton.get_bone_pose_rotation(index)
	return out


func _weapon_scene(runner: StringName) -> PackedScene:
	var wanted: StringName = WEAPONS.get(runner, &"")
	if wanted == &"":
		return null
	var path := "res://assets/weapons/%s/%s.glb" % [wanted, wanted]
	if not ResourceLoader.exists(path):
		return null
	return load(path) as PackedScene


## Solve the arms onto the weapon for the state the runner is in, or let them hang if he has none.
func _update_carry(state: StringName) -> void:
	if carry == null:
		return
	if carry.ready():
		carry.hold(RunnerPoses.carry_frame(state) if _carries_rifle() else RunnerPoses.blade_frame(), 1.0)
	else:
		carry.hang()


func _carries_rifle() -> bool:
	return definition != null and definition.id == &"killshot"


## Whether squad mate `i` is the gunner (the rifle carry) or the blade.
func _carries_rifle_mate(i: int) -> bool:
	return i < _squad_mate_ids.size() and _squad_mate_ids[i] == &"killshot"


func _build_camera() -> void:
	player.camera_rig.snap_to(_view_yaw(_door_dir), deg_to_rad(-7.0))
	player.camera_rig.snap_follow()
	cam = Camera3D.new()
	cam.name = "CinematicCamera"
	cam.fov = 56.0
	cam.near = 0.05
	cam.far = 2400.0
	cam.attributes = CameraAttributesPractical.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	cam.current = true
	player.camera_rig.camera.current = false
	wind = WindFx.new()
	wind.name = "Wind"
	cam.add_child(wind)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)
	hud = VisorHud.new()
	hud.name = "VisorHud"
	layer.add_child(hud)
	hud.setup(definition)
	hud.set_glass(1.0)


## Two squad mates on the benches: the bay reads as a full stick, and one of them is the runner who
## shoves a dawdling player up to the ramp.
func _build_squad() -> void:
	var others: Array[StringName] = []
	for id in MODELS:
		if definition == null or id != definition.id:
			others.append(id)
	for i in mini(others.size(), 2):
		var scene: PackedScene = load(MODELS[others[i]])
		if scene == null:
			continue
		var mate := scene.instantiate() as Node3D
		mate.name = "Squad%d" % i
		add_child(mate)
		mate.global_position = bay.squad_mark(-1.0 if i == 0 else 1.0)
		mate.global_basis = Basis(Vector3.UP, _door_yaw)
		var skel := mate.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel:
			var squad_pose := ProceduralPose.new(skel)
			squad_pose.apply(RunnerPoses.braced(), 1.0)
			_squad_poses.append(squad_pose)
		var mate_id: StringName = others[i]
		_squad_mate_ids.append(mate_id)
		_squad_carries.append(CarryPose.attach(mate, _weapon_scene(mate_id)))
		_squad.append(mate)


func _set_preset(index: int) -> void:
	preset_index = clampi(index, 0, PRESETS.size() - 1)
	if _preset:
		remove_child(_preset)
		_preset.queue_free()
	_preset = (load(PRESETS[preset_index].scene) as PackedScene).instantiate() as Node3D
	_preset.name = "Lighting"
	add_child(_preset)
	move_child(_preset, 0)
	var world_env := _preset.find_child("WorldEnvironment", true, false) as WorldEnvironment
	_env = world_env.environment.duplicate() as Environment if world_env and world_env.environment else null
	if _env:
		world_env.environment = _env
		# The preset's own fog, kept aside: `_update_fog` expresses the air over the island as a
		# multiple of these numbers, so the last frame of the fall and the first frame of the mission
		# are the same air.
		_fog_base = _env.duplicate()


## Swap the lighting preset at runtime (captures pass one in; F2 cycles it live).
func apply_preset(index: int) -> void:
	_set_preset(index)
	_update_fog()


# --- Beats ------------------------------------------------------------------

func _enter_beat(next: Beat, restoring := false) -> void:
	beat = next
	beat_time = 0.0
	hud.set_phase(state())
	Game.intro_progress = int(next)
	match next:
		Beat.BAY:
			_place_runner_at_ramp()
			_model.visible = false
			hud.set_glass(1.0)
			_look_yaw = 0.0
			_look_pitch = deg_to_rad(10.0)
			cam.current = true
			player.camera_rig.camera.current = false
			wind.set_speed(11.0)
			bay.set_wind(11.0)
			_update_pose(RunnerPoses.braced(), 1.0)
			_update_carry(&"bay")
		Beat.EDGE:
			_hand_over_at_ramp()
		Beat.DIVE, Beat.FLARE:
			_begin_dive()
		Beat.LANDED:
			if restoring:
				_land(true)
			else:
				_touch_down()
	beat_changed.emit(int(next))
	if restoring and next != Beat.LANDED:
		_look_yaw = 0.0


func _place_runner_at_ramp() -> void:
	player.set_physics_process(true)
	player.velocity = Vector3.ZERO
	player.input_enabled = false
	player.global_position = bay.edge_mark()
	player.model_root.transform.basis = Basis(Vector3.UP, _door_yaw)
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(_view_yaw(_door_dir), deg_to_rad(-7.0))
	player.camera_rig.snap_follow()


func _step_bay(delta: float) -> void:
	var t := clampf(beat_time / maxf(bay_intro_seconds, 0.1), 0.0, 1.0)
	_place_bay_camera(t)
	_model.visible = cam.global_position.distance_to(player.global_position) > 0.62
	hud.set_glass(1.0 - smoothstep(0.18, 0.78, t) * 0.34)
	hud.set_readout(bay.global_position.y - IslandTerrain.SEA_LEVEL, 11.0, "JUMPMASTER  HOLD")
	_update_pose(RunnerPoses.braced(), 1.0)
	_update_carry(&"bay")
	bay.set_wind(11.0)
	wind.set_speed(11.0)
	if t >= 1.0:
		_enter_beat(Beat.EDGE)


## Hand control over standing at the ramp, on the shoulder rig, with the bay still open in front.
func _hand_over_at_ramp() -> void:
	_model.visible = true
	player.input_enabled = true
	player.set_physics_process(true)
	player.camera_rig.input_enabled = true
	cam.current = false
	player.camera_rig.camera.current = true
	player.camera_rig.snap_to(_view_yaw(_door_dir), deg_to_rad(-8.0))
	player.camera_rig.snap_follow()
	player.camera_rig.reset_physics_interpolation()
	player.camera_rig.global_position = player.global_position + Vector3.UP * player.camera_rig.pivot_height
	hud.set_glass(0.5)
	hud.set_phase(&"edge")
	hud.set_prompt("WALK TO THE RAMP  //  JUMP TO DEPLOY")
	wind.set_speed(13.0)
	bay.set_wind(13.0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _step_edge(delta: float) -> void:
	var at_edge := is_at_bay_edge()
	bay.jumpmaster_clear = at_edge
	if at_edge and not _jump_requested:
		hud.set_prompt("JUMP  //  GO")
	hud.set_readout(0.0, player.get_horizontal_speed(), "SEAL  02  OPEN")
	_update_carry(&"edge")
	_squad_step(delta)
	if _jump_requested:
		_jump_requested = false
		if at_edge or bay.lip_distance(player.global_position) < 3.2:
			_begin_dive()
			return
	if bay.is_past_lip(player.global_position):
		# Stepped out of the ship without jumping: the fall starts from there.
		_begin_dive()
		return
	# A runner who idles in the bay gets moved along by the stick behind them.
	_nudge_cool = maxf(_nudge_cool - delta, 0.0)
	if beat_time > nudge_after and _nudge_cool <= 0.0 and not at_edge:
		_start_nudge()


func _begin_dive() -> void:
	if beat == Beat.DIVE or beat == Beat.FLARE:
		return
	beat = Beat.DIVE
	beat_time = 0.0
	Game.intro_progress = int(Beat.DIVE)
	hud.set_phase(&"dive")
	# The visor readouts stay, the lens stays clear: the glass tint at this strength would eat the
	# contrast the fall is supposed to have.
	hud.set_glass(0.3)
	cam.fov = _jump_fov
	player.set_physics_process(false)
	player.input_enabled = false
	player.camera_rig.input_enabled = false
	cam.current = true
	player.camera_rig.camera.current = false
	player.velocity = Vector3.ZERO
	dive.reset(player.global_position, _door_yaw_as_heading(), 62.0)
	# The leap carries the runner clear of the ramp before the dive takes over.
	dive.speed = 9.0
	_model.visible = true
	player.model_root.transform.basis = _dive_basis()
	_update_pose(RunnerPoses.leap(), 1.0)
	_update_carry(&"leap")
	# Start the dive camera where the shoulder rig was, so the jump swings the view instead of
	# cutting to it, and carry the rig's fov into the dive curve.
	_fall_offset = player.camera_rig.camera.global_position - player.global_position
	_jump_fov = player.camera_rig.camera.fov
	_place_dive_camera(1.0, true)
	wind.set_speed(12.0)
	bay.jumpmaster_clear = false
	jumped.emit()
	beat_changed.emit(int(Beat.DIVE))


## The fall's heading in FallSim's convention: +Z at yaw 0, so it is the negated door yaw.
func _door_yaw_as_heading() -> float:
	return atan2(_door_dir.x, _door_dir.z)


func _step_dive(delta: float) -> void:
	var steer := Vector2.ZERO
	if beat_time > dive_framing_seconds:
		steer = _steer_intent()
	dive.step(delta, steer)
	player.global_position = dive.position
	player.model_root.transform.basis = _dive_basis()
	player.reset_physics_interpolation()
	_altitude = dive_altitude()
	_update_fall_pose()
	_place_dive_camera(delta, false)
	wind.set_speed(dive.speed)
	_zone_tick(delta)
	if _prompt_restore > 0.0:
		_prompt_restore -= delta
		if _prompt_restore <= 0.0:
			hud.set_phase(&"dive")
	if _flare_requested:
		_flare_requested = false
		if _try_flare():
			return
	if _altitude <= 0.35:
		_touch_down()


func _try_flare() -> bool:
	if beat == Beat.FLARE:
		return false
	if _altitude > flare_min_height:
		hud.set_prompt("AIR BRAKE  //  TOO  HIGH")
		_prompt_restore = 1.2
		return false
	var before := dive.speed
	if not dive.flare():
		return false
	flared_at = _altitude
	beat = Beat.FLARE
	beat_time = 0.0
	Game.intro_progress = int(Beat.FLARE)
	_flare_boost = 1.0
	hud.set_phase(&"flare")
	hud.set_flare(false, true)
	wind.set_speed(before)
	flared.emit(before)
	return true


func _steer_intent() -> Vector2:
	var axis := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var look := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	var intent := Vector2(axis.x, -axis.y) + Vector2(look.x, -look.y) * 0.85 + _mouse_steer
	_mouse_steer = _mouse_steer * exp(-6.0 * maxf(get_process_delta_time(), 1.0 / 240.0))
	_steer = intent.clamp(Vector2(-1.0, -1.0), Vector2(1.0, 1.0))
	return _steer


# --- Landing ----------------------------------------------------------------

func _touch_down() -> void:
	if beat == Beat.LANDED:
		return
	impact_speed = maxf(dive.fall_speed(), 0.0)
	beat = Beat.LANDED
	beat_time = 0.0
	Game.intro_progress = int(Beat.LANDED)
	# The runner lands where they steered to, not on the marker: that is what makes the steering
	# and the flare mean something. A straight dive from the bay lands inside the plate.
	landing_point = Vector3(dive.position.x, _surface_height(dive.position.x, dive.position.z), dive.position.z)
	_place_runner_on_ground()
	var heavy := clampf((impact_speed - 12.0) / 48.0, 0.0, 1.0)
	_impact_pose = RunnerPoses.land_absorb() if heavy < 0.45 else RunnerPoses.kneel()
	# The landing is solved from the speed the runner arrived at: the pelvis drops by how hard they
	# hit, both boots are planted, and the weapon comes in against the chest with both hands on it.
	if landing != null:
		landing.begin(impact_speed)
		landing.apply(1.0)
	else:
		_update_pose(_impact_pose, 1.0)
		_update_carry(&"land")
	hud.set_phase(&"landed")
	_impact_flash = 0.35 + 0.65 * heavy
	hud.set_impact(_impact_flash)
	hud.set_glass(0.0)
	wind.set_speed(0.0)
	_set_suit_lamp(true)
	_puff_impact(heavy)
	_place_landed_camera(heavy)
	touched_down.emit(impact_speed)
	_landing_clock = 0.0
	if hold_after_landing:
		# The showcase holds on the body: nothing will step this sequence again, so the runner
		# has to be in control from the landing frame.
		_handoff(false)


func _step_landed(delta: float) -> void:
	_landing_clock += delta
	# The visor shakes off the impact, then the player owns the runner.
	hud.set_impact(_impact_flash * maxf(0.0, 1.0 - _landing_clock * 1.6))
	if not _handoff_done:
		var hold := landing_hold * (1.0 + clampf((impact_speed - 12.0) / 48.0, 0.0, 1.0) * 1.4)
		if _landing_clock >= hold:
			_handoff()
	if _handoff_done and not hold_after_landing and not _departed:
		_link_left -= delta
		if _link_left <= 0.0:
			_depart()
			return
	if not _handoff_done:
		return
	if landing != null:
		# The absorb is held for a beat, then the runner rises out of it into the ready stance and
		# stays there: the last frame of the sequence is the pose locomotion continues from.
		if _landing_clock <= LandingStance.ABSORB_SECONDS + LandingStance.RECOVER_SECONDS:
			landing.step(delta)
		elif landing.absorb > 0.0:
			landing.apply(0.0)


func _place_runner_on_ground() -> void:
	var at := landing_point
	at.y = _surface_height(at.x, at.z)
	landing_point = at
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.model_root.transform.basis = Basis(Vector3.UP, _model_yaw(_facility_dir()))
	player.reset_physics_interpolation()
	bay.visible = false


func _place_landed_camera(heavy: float) -> void:
	# Behind and above the runner, with the facility in front of them: the shot the handoff then
	# continues from, and far enough out that the marker's own geometry is not in the lens.
	var back := -_facility_dir()
	cam.global_position = landing_point + back * 4.6 + Vector3(0.0, 2.4, 0.0)
	_look_at(landing_point + Vector3(0.0, 1.0, 0.0) - back * 2.0, 0.0)
	cam.fov = 58.0 + 6.0 * heavy
	_apply_shake(0.2 + 0.8 * heavy)
	# The marker has done its job: it is standing where the camera lands, and a 4.8 m acid ring a
	# metre from the lens is the frame. From here the visor carries the LZ readout and the ground
	# carries its own light.
	if zone:
		zone.settle()
		zone.visible = false


## The handoff: the player owns the runner at the drop zone, on the shoulder rig, looking at the
## facility.
func _handoff(skipped := false) -> void:
	if _handoff_done:
		return
	# The landing marker comes down only when the mission takes over (the handoff without `skipped`
	# is the level loading behind `_depart`): until then it is the objective, and the chevron has
	# nothing else to point at. A showcase hold keeps it up.
	if zone and not skipped and not hold_after_landing:
		zone.visible = false
	_handoff_done = true
	handed_off = true
	player.input_enabled = true
	player.set_physics_process(true)
	player.camera_rig.input_enabled = true
	player.camera_rig.snap_to(_view_yaw(_facility_dir()), deg_to_rad(-8.0))
	player.camera_rig.snap_follow()
	player.camera_rig.reset_physics_interpolation()
	player.camera_rig.global_position = player.global_position + Vector3.UP * player.camera_rig.pivot_height
	player.camera_rig.camera.current = true
	cam.current = false
	player.camera_rig.impact(clampf((impact_speed - 10.0) / 55.0, 0.0, 1.0))
	hud.set_glass(0.0)
	hud.set_impact(0.0)
	hud.set_flare(false, false)
	hud.bind_player(player)
	hud.set_prompt("SIGNAL  LOCKED  //  LINKING TO GROUND TEAM")
	Game.set_spawn(landing_transform())
	Game.intro_progress = int(Beat.LANDED)
	_link_left = link_seconds
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not _finished_emitted:
		_finished_emitted = true
		finished.emit(skipped)


## The drop is done: the campaign level owns the run from here, with the same runner and the
## mission live from the landing frame.
func _depart() -> void:
	if _departed:
		return
	_departed = true
	Game.enter_level()


func _land(skipped: bool) -> void:
	# A skip is the same landing the player would have made with a flare at the last moment.
	if beat == Beat.LANDED and _handoff_done:
		return
	beat = Beat.LANDED
	beat_time = 0.0
	Game.intro_progress = int(Beat.LANDED)
	impact_speed = 14.0
	_place_runner_on_ground()
	_impact_pose = RunnerPoses.land_absorb()
	if landing != null:
		# A skipped opening is still a landing: solved at a walking-in speed, so the boots are planted
		# and the pose is the same class as a played one rather than the old rotated-arm table.
		landing.begin(14.0)
		landing.apply(1.0)
	else:
		_update_pose(_impact_pose, 1.0)
	_update_carry(&"land")
	hud.set_phase(&"landed")
	hud.set_glass(0.0)
	hud.set_impact(0.0)
	wind.set_speed(0.0)
	_handoff(true)


# --- Squad ------------------------------------------------------------------

func _squad_step(delta: float) -> void:
	_squad_phase += delta
	for i in _squad_poses.size():
		_squad_poses[i].tick(delta, 9.0, 0.6, 0.4)
	for i in _squad_carries.size():
		var squad_carry: CarryPose = _squad_carries[i]
		if squad_carry.ready():
			squad_carry.hold(RunnerPoses.carry_frame(&"squad") if _carries_rifle_mate(i)
					else RunnerPoses.blade_frame(), 1.0)
		else:
			squad_carry.hang()
	if not _nudging:
		return
	_nudge_clock += delta
	var t := clampf(_nudge_clock / 1.1, 0.0, 1.0)
	var mate := _squad[0]
	mate.global_position = _nudge_from.lerp(_nudge_target, smoothstep(0.0, 1.0, t))
	var to_player := (player.global_position - mate.global_position)
	to_player.y = 0.0
	if to_player.length() > 0.05:
		mate.global_basis = Basis(Vector3.UP, _model_yaw(to_player))
	if t >= 1.0:
		_nudging = false
		_nudge_cool = nudge_repeat
		# The shove itself: enough to put the runner a step closer to the ramp.
		player.velocity += _door_dir * 2.6
		hud.set_prompt("SQUAD  //  MOVE UP")
		mate.global_position = _nudge_from


func _start_nudge() -> void:
	if _squad.is_empty():
		return
	_nudging = true
	_nudge_clock = 0.0
	var mate := _squad[0]
	_nudge_from = mate.global_position
	var behind := player.global_position - _door_dir * 1.4
	behind.y = bay.to_global(Vector3(0.0, 0.02, 0.0)).y
	_nudge_target = behind
	hud.set_prompt("SQUAD  //  GO,  WE'RE  CLEARED")


# --- Camera -----------------------------------------------------------------

## The bay's opening move: start where the runner's eyes are, with the visor glass reading, then
## ease back to exactly where the shoulder rig sits so the handoff is a continuation, not a cut.
func _place_bay_camera(t: float) -> void:
	var visor := _visor_transform()
	var rig := player.camera_rig.camera.global_transform
	var eased := smoothstep(0.0, 1.0, t)
	# Look out of the ramp through the first third, then find the runner's back.
	var blended := Transform3D(visor.basis.slerp(rig.basis, eased).orthonormalized(),
			visor.origin.lerp(rig.origin, eased))
	cam.global_transform = blended
	cam.fov = lerpf(56.0, player.camera_rig.fov, eased) + 2.0 * sin(t * PI)


## The runner's own eyes, inside the helmet, looking out through the ramp.
func _visor_transform() -> Transform3D:
	var basis := bay.global_transform.basis
	var eye := bay.eye_point() + basis * Vector3(0.0, 0.04, -0.9)
	# The bay's local +Z is the open ramp, so the visor looks along it.
	var forward := (basis * Basis.from_euler(Vector3(_look_pitch, _look_yaw, 0.0)) * Vector3(0.0, 0.0, 1.0)).normalized()
	var yaw := atan2(-forward.x, -forward.z)
	var pitch := asin(clampf(forward.y, -1.0, 1.0))
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), eye)


func _place_dive_camera(delta: float, snap: bool) -> void:
	var fwd := dive.direction().normalized()
	var basis := player.model_root.transform.basis
	var back := -basis.z.normalized()
	var side := basis.x.normalized()
	# Above and behind the back, swung a quarter on: dead astern of a head-down body is a
	# silhouette with no read, so the camera sits off the shoulder and the dive pose is legible
	# while the runner's back still fills the lower third.
	var wanted := dive.position - fwd * 2.05 + back * 3.0 + side * 1.15 + Vector3(0.0, 0.3, 0.0)
	var focus := dive.position + fwd * 8.0 + back * 0.5 - side * 0.55
	# Damp the *offset*, never the world position: at 68 m/s a damped world position leaves the
	# camera metres behind the runner and turns the shot into a distant top-down.
	if snap:
		_fall_offset = wanted - dive.position
	else:
		_fall_offset = _fall_offset.lerp(wanted - dive.position, 1.0 - exp(-9.0 * delta))
	cam.global_position = dive.position + _fall_offset
	if cam.global_position.distance_to(focus) > 0.4:
		_look_at(focus, 0.35 * clampf(dive.speed / 40.0, 0.0, 1.0))
	var ratio := clampf(dive.speed / FallSim.TERMINAL_STEEP, 0.0, 1.0)
	_flare_boost = maxf(_flare_boost - delta * 1.4, 0.0)
	var dive_fov := 62.0 + 18.0 * ratio * ratio + 5.0 * _flare_boost
	cam.fov = lerpf(_jump_fov, dive_fov, clampf(beat_time / 0.9, 0.0, 1.0))
	_apply_shake((0.35 + 0.65 * ratio) * ratio + 0.5 * _flare_boost, delta)
	if _env:
		_update_fog()


func _apply_shake(amount: float, delta := 1.0 / 60.0) -> void:
	_shake_clock += delta * 34.0 + amount * 0.01
	var amp := amount * deg_to_rad(0.9)
	var yaw := cam.global_rotation.y + _shake.get_noise_2d(_shake_clock * 34.0, 0.0) * amp
	var pitch := cam.global_rotation.x + _shake.get_noise_2d(_shake_clock * 34.0, 91.0) * amp
	cam.global_rotation = Vector3(pitch, yaw, 0.0)


func _look_at(target: Vector3, drift: float) -> void:
	var position := cam.global_position
	var direction := (target - position).normalized()
	if direction.length() < 0.001:
		return
	var yaw := atan2(-direction.x, -direction.z)
	var pitch := asin(clampf(direction.y, -1.0, 1.0))
	if drift > 0.0:
		var time := clock * 0.9
		yaw += _shake.get_noise_2d(time, 11.0) * deg_to_rad(0.35) * drift
		pitch += _shake.get_noise_2d(time, 41.0) * deg_to_rad(0.3) * drift
	cam.global_rotation = Vector3(pitch, yaw, 0.0)


func _showcase_orbit(delta: float) -> void:
	var focus := player.global_position + Vector3(0.0, 1.15, 0.0)
	var angle := clock * 0.22
	var offset := Vector3(cos(angle) * 4.2, 1.75, sin(angle) * 4.2)
	player.camera_rig.camera.current = false
	cam.global_position = focus + offset
	cam.current = true
	_look_at(focus, 0.3)
	cam.fov = 44.0


# --- Pose -------------------------------------------------------------------

func _update_pose(target: Array, weight: float) -> void:
	if pose == null:
		return
	pose.apply(target, clampf(weight, 0.0, 1.0))
	var flow := 9.0 if beat == Beat.BAY or beat == Beat.EDGE else dive.speed
	pose.tick(get_process_delta_time() if is_processing() else 1.0 / 60.0, flow, 1.4, 0.6)


## Head-down freefall: the back arched, the arms swept back along the body, the legs trailing.
## The faster the fall, the more the suit buffets, and the flare opens the body into a brake.
func _update_fall_pose() -> void:
	if pose == null:
		return
	var speed_ratio := clampf(dive.speed / FallSim.TERMINAL_STEEP, 0.0, 1.0)
	var buffet := 1.2 + 3.2 * speed_ratio
	if beat == Beat.FLARE:
		pose.apply_blend(RunnerPoses.dive(0.0, buffet * 0.4), RunnerPoses.flare_brake(),
				clampf(beat_time / 0.35, 0.0, 1.0))
		_update_carry(&"flare")
	else:
		pose.apply(RunnerPoses.dive(clock, buffet), 1.0)
		_update_carry(&"dive")
	pose.tick(get_process_delta_time() if is_processing() else 1.0 / 60.0, dive.speed, 2.2, 0.8)


## The body's orientation in the dive: head along the fall, back to the sky, so the camera behind
## and above is looking at the runner's back and, past them, at the island.
func _dive_basis() -> Basis:
	var fwd := dive.direction().normalized()
	# The chest faces the ground the runner is coming down onto; the back faces the sky, which is
	# where the camera is.
	var belly := Vector3.DOWN - fwd * fwd.dot(Vector3.DOWN)
	if belly.length() < 0.2:
		# A near-vertical dive flattens the projection. Its limit is the negated travel direction,
		# not the travel direction: the other sign rolls the body and the camera over 180 degrees.
		belly = Vector3(-sin(dive.yaw), 0.0, -cos(dive.yaw))
		belly = belly - fwd * fwd.dot(belly)
	belly = belly.normalized()
	# The model's +Z is its chest, so the basis carries the belly directly: the back is -Z, and the
	# dive camera sits off that side.
	var z_axis := belly
	var x_axis := fwd.cross(z_axis).normalized()
	return Basis(x_axis, fwd, z_axis).orthonormalized()


# --- Landing zone marker and visor ------------------------------------------

func _zone_tick(delta: float) -> void:
	if zone == null:
		return
	var distance := Vector2(dive.position.x - landing_point.x, dive.position.z - landing_point.z).length()
	zone.tick(delta, 1.0)
	_zone_screen = cam.unproject_position(zone.global_position + Vector3.UP * 1.5)
	_zone_on_screen = not cam.is_position_behind(zone.global_position + Vector3.UP * 1.5)
	hud.set_zone(distance, _zone_screen, _zone_on_screen)
	hud.set_fall(dive.speed, dive.target_speed(), _altitude)
	hud.set_flare(_altitude <= flare_min_height, beat == Beat.FLARE)


# --- Ambience ---------------------------------------------------------------

func _update_ambience(delta: float) -> void:
	if bay and bay.visible:
		bay.update_lights(clock, 1.0 if beat in [Beat.BAY, Beat.EDGE] else 0.35)
		bay.tick(delta)


func _update_fog() -> void:
	if _env == null or _fog_base == null:
		return
	var height := _altitude
	if bay != null and (beat == Beat.BAY or beat == Beat.EDGE):
		height = bay.global_position.y - IslandTerrain.SEA_LEVEL
	var profile := fog_profile(height, cloud_band(height), _fog_base)
	for key in profile:
		_env.set(key, profile[key])


## The cloud deck the fall punches through: empty above the weather, full between 88 and 112 m.
static func cloud_band(height: float) -> float:
	return smoothstep(30.0, 88.0, height) * (1.0 - smoothstep(112.0, 168.0, height))


## The air over the island, derived entirely from the preset's own fog: the marsh haze at ground
## level, thinner air above 260 m, and the cloud deck loaded on top between. At zero altitude every
## value is the preset's, so the last frame of the fall and the first frame of the mission are the
## same air and the handoff cannot change what the ground looks like. Sky affect is never written:
## §3.2 of the style guide is that fog is for geometry, and washing the sky with the fog colour is
## what made the old exterior frames a flat panel.
static func fog_profile(height: float, band: float, base: Environment) -> Dictionary:
	if base == null:
		return {}
	var climb := smoothstep(20.0, 260.0, height)
	return {
		"fog_density": lerpf(base.fog_density, base.fog_density * 0.6, climb) + band * 0.02,
		"volumetric_fog_density": lerpf(base.volumetric_fog_density,
				base.volumetric_fog_density * 0.35, climb) + band * 0.04,
		"fog_height": lerpf(base.fog_height, 1.4, smoothstep(0.0, 260.0, height)),
		"fog_aerial_perspective": lerpf(base.fog_aerial_perspective, 0.34, climb),
		"fog_sky_affect": base.fog_sky_affect,
		"volumetric_fog_sky_affect": base.volumetric_fog_sky_affect,
	}


## The surface the runner's feet will meet: the heightfield, or whatever the world has standing on
## it. The insertion apron is a poured plate four and a half metres above the marsh on its footings,
## so the heightfield alone put the touchdown *inside the platform* — the runner landed under the
## slab, the camera followed them in, and the frame was foundation concrete with no light on it.
## One ray, cast from well above the island down through the drop column, answers it for any level.
## The runner's own light comes on at the flare: in the bay and through the dive there is nothing it
## can reach, and a lamp burning from 440 m up is a lantern under a blanket.
func _set_suit_lamp(on: bool) -> void:
	if player == null:
		return
	var lamp := player.get_node_or_null(^"ModelRoot/SuitLamp") as SuitLamp
	if lamp:
		lamp.set_on(on)


func _surface_height(x: float, z: float) -> float:
	if terrain == null:
		return 0.0
	var height := terrain.height_at(x, z)
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space == null:
		return height
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, height + 150.0, z),
			Vector3(x, height - 12.0, z), 1)
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return height
	return float((hit["position"] as Vector3).y)


func _ground_altitude(at: Vector3) -> float:
	return maxf(at.y - _surface_height(at.x, at.z), 0.0)


func _facility_dir() -> Vector3:
	return Vector3(LevelParts.FACILITY_ORIGIN.x - landing_point.x, 0.0,
			LevelParts.FACILITY_ORIGIN.z - landing_point.z).normalized()


## Yaw that faces the runner's model at the facility (controller convention: forward is -Z).
func _facility_yaw() -> float:
	return _model_yaw(_facility_dir())


func _puff_impact(heavy: float) -> void:
	if _puff == null:
		_puff = GPUParticles3D.new()
		_puff.name = "ImpactPuff"
		# The impact puff is a read, not a curtain: at 64 half-metre quads and 55% alpha it covered
		# the ground the runner had just landed on, which is the ground the player is trying to see.
		# Fewer, smaller, thinner: the touchdown frame has to show the slab under the boots.
		_puff.amount = 48
		_puff.lifetime = 0.9
		_puff.one_shot = true
		_puff.explosiveness = 0.95
		_puff.local_coords = false
		_puff.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 8, 16))
		_puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var quad := QuadMesh.new()
		quad.size = Vector2(0.38, 0.38)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.42, 0.40, 0.33, 0.34)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		quad.material = mat
		_puff.draw_pass_1 = quad
		var process := ParticleProcessMaterial.new()
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		process.emission_ring_axis = Vector3.UP
		process.emission_ring_radius = 0.8
		process.emission_ring_inner_radius = 0.2
		process.emission_ring_height = 0.1
		process.direction = Vector3.UP
		process.spread = 82.0
		process.initial_velocity_min = 1.6
		process.initial_velocity_max = 4.6
		process.gravity = Vector3(0.0, -3.2, 0.0)
		process.scale_min = 0.5
		process.scale_max = 1.6
		_puff.process_material = process
		add_child(_puff)
	_puff.global_position = landing_point + Vector3.UP * 0.25
	_puff.amount_ratio = clampf(0.35 + heavy, 0.0, 1.0)
	_puff.rotation.y = _facility_yaw()
	_puff.emitting = true


func smootherstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.00001), 0.0, 1.0)
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
