## The runner's hacking rig: owns the cyber sight, the cyberdeck and the tablet, holds their
## placeholder devices in the runner's hands, routes its input, and keeps the runner honest — while
## the deck is up the runner walks, cannot shoot and can be interrupted.
##
## Drop it under the player (or set player_path) in any level with a HackNetwork and the whole
## hacking layer works: no level code, no autoload, no project.godot edit.
class_name HackerRig
extends Node3D

signal stance_changed(decked: bool)

## The documented HUD bus (game/scripts/ui/hud.gd): the game's own HUD binds these by name, so the
## runner gets one quickhack overlay showing the layer's real pool, list, trace and target.
signal bandwidth_changed(used: int, capacity: int)
signal quickhacks_changed(hacks: Array)
signal trace_changed(value: float, state: StringName)
signal target_changed(data: Dictionary)
signal prompts_changed(prompts: Array)
signal cloak_changed(exposure: float, cloaked_in: bool, marked: bool)
signal network_changed(data: Dictionary)

const DECK_MODEL_PATHS := [
	"res://assets/props/cyberdeck/cyberdeck.glb",
	"res://assets/props/cyberdeck/cyberdeck.tscn",
]
const TABLET_MODEL_PATHS := [
	"res://assets/props/tablet/tablet.glb",
	"res://assets/props/tablet/tablet.tscn",
]

@export var player_path: NodePath
@export var auto_run := true
## Clamp the runner's speed while the deck is out (metres per second).
@export var decked_speed := 1.1

var player: Node3D
var sight: CyberSight
var deck: CyberDeck
var cloak: Cloak
var dagger: Dagger
var tendril: TendrilLash
var hud: HackHud
var debug_overlay: HackDebugOverlay
var deck_device: Node3D
var tablet_device: Node3D

var _deck_model: Node3D
var _tablet_model: Node3D
var _was_decked := false
var _feed_camera_index := 0
var runner_hud: Node
var _last_health := -1.0
var _cap_segments := 12
var _last_bus := {}
var _sight_key := false
var _deck_key := false
var _tablet_key := false


func _ready() -> void:
	HackInput.ensure()
	player = _resolve_player()
	Hacknet.attach(self)
	sight = CyberSight.new()
	sight.name = "CyberSight"
	add_child(sight)
	sight.bind_player(player)
	deck = CyberDeck.new()
	deck.name = "CyberDeck"
	add_child(deck)
	deck.bind_player(player)
	deck.bind_pool(sight)
	cloak = Cloak.new()
	cloak.name = "Cloak"
	add_child(cloak)
	cloak.bind(player, sight)
	dagger = Dagger.new()
	dagger.name = "Dagger"
	add_child(dagger)
	dagger.bind(player)
	tendril = TendrilLash.new()
	tendril.name = "TendrilLash"
	add_child(tendril)
	tendril.bind(player, sight)
	hud = HackHud.new()
	hud.name = "HackHud"
	add_child(hud)
	hud.bind(self)
	_bind_game_hud()
	debug_overlay = HackDebugOverlay.new()
	debug_overlay.name = "Debug"
	add_child(debug_overlay)
	_build_devices()
	_connect_interrupts()


func _resolve_player() -> Node3D:
	if not player_path.is_empty():
		return get_node_or_null(player_path) as Node3D
	var node := get_parent()
	while node:
		if node.is_in_group(&"player"):
			return node as Node3D
		node = node.get_parent()
	if is_inside_tree():
		var found := get_tree().get_first_node_in_group(&"player")
		if found:
			return found as Node3D
	return null


## Anything that can hurt the runner drops the deck's session: the vulnerability is real. Actors
## publish damage either as a signal or as a health property (docs/hacking-contracts.md §3.2); this
## binds to whichever the actor has, and notify_damage() covers everything else.
func _connect_interrupts() -> void:
	if player == null:
		return
	for signal_name in [&"damaged", &"hurt", &"health_changed"]:
		if player.has_signal(signal_name):
			player.connect(signal_name, func(_a = null, _b = null, _c = null): notify_damage(0.0))
			break
	if player.has_signal(&"action_triggered"):
		player.connect(&"action_triggered", _on_player_action)
	_last_health = _health_of()


## A hit taken while the deck or the feed is up ends the session; the cloak tears as well.
func notify_damage(_amount := 0.0) -> void:
	if cloak:
		cloak.break_cloak(&"damaged")
	if deck:
		deck.interrupt()
	# The tendril lash is the layer's most committed action: being hit mid-wind-up breaks it.
	if tendril and tendril.busy():
		tendril.interrupt()


## The runner's health, when the actor publishes it as a property or a health component.
func _health_of() -> float:
	if player == null:
		return -1.0
	for key in [&"health", &"hp", &"hit_points", &"current_health"]:
		if key in player:
			var value = player.get(key)
			if value is float or value is int:
				return float(value)
	var component := player.find_child("*Health*", true, false)
	if component and "current" in component:
		var current = component.get("current")
		if current is float or current is int:
			return float(current)
	return -1.0


## Actors without a damage signal still show damage in their health property; watch it.
func _poll_damage() -> void:
	var health := _health_of()
	if health < 0.0:
		return
	if _last_health >= 0.0 and health < _last_health - 0.001:
		notify_damage(_last_health - health)
	_last_health = health


## The runner's hands are on the deck, the feed or the optics: the trigger belongs to the layer, so
## a fire press is one action, never a hack and a shot at the same time.
func weapons_down() -> bool:
	return (deck != null and (deck.deployed or deck.deploying)) \
			or (hud != null and hud.is_feed_open()) \
			or (sight != null and sight.active)


## A heavy attack is the one thing that stays live with the optics up, so the lash only waits for
## the deck or a camera feed to be out of the hands.
func _hands_full() -> bool:
	return (deck != null and (deck.deployed or deck.deploying)) \
			or (hud != null and hud.is_feed_open())


## The game's own HUD owns the quickhack overlay when the level has one: the hacking HUD feeds it
## real values instead of drawing a second copy over the top.
func _bind_game_hud() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().root.find_children("*", "", true, false):
		if node == self or node == hud or node is HackHud:
			continue
		if node.has_method(&"set_quickhacks") and node.has_method(&"cyber_active"):
			runner_hud = node
			break
	if runner_hud == null:
		return
	if runner_hud.has_method(&"bind"):
		runner_hud.call(&"bind", self)
	if hud:
		hud.bind_game_hud(runner_hud)


# --- device models ------------------------------------------------------------------------------

func _build_devices() -> void:
	var root := _hands_root()
	if root == null:
		return
	deck_device = Node3D.new()
	deck_device.name = "CyberdeckDevice"
	deck_device.position = Vector3(0.06, 0.42, -0.34)
	deck_device.rotation = Vector3(deg_to_rad(-16.0), deg_to_rad(6.0), 0)
	deck_device.visible = false
	root.add_child(deck_device)
	_deck_model = _load_prop(DECK_MODEL_PATHS)
	if _deck_model:
		deck_device.add_child(_deck_model)
	else:
		_build_deck_placeholder(deck_device)

	tablet_device = Node3D.new()
	tablet_device.name = "TabletDevice"
	tablet_device.position = Vector3(0.22, 0.3, -0.42)
	tablet_device.rotation = Vector3(deg_to_rad(-28.0), deg_to_rad(-22.0), 0)
	tablet_device.visible = false
	root.add_child(tablet_device)
	_tablet_model = _load_prop(TABLET_MODEL_PATHS)
	if _tablet_model:
		tablet_device.add_child(_tablet_model)
	else:
		_build_tablet_placeholder(tablet_device)


func _hands_root() -> Node3D:
	if player == null:
		return null
	var skeleton := player.find_child("*Skeleton*", true, false) as Skeleton3D
	if skeleton == null:
		skeleton = player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton:
		for bone_index in skeleton.get_bone_count():
			var bone_name := String(skeleton.get_bone_name(bone_index))
			if bone_name in ["RightHand", "Hand.R", "mixamorig:RightHand"]:
				var attachment := BoneAttachment3D.new()
				attachment.name = "HackRightHand"
				attachment.bone_idx = bone_index
				skeleton.add_child(attachment)
				return attachment
	return player.get("model_root") as Node3D if "model_root" in player else player


func _load_prop(paths: Array) -> Node3D:
	for path in paths:
		if ResourceLoader.exists(path):
			var packed := load(path)
			if packed is PackedScene:
				return packed.instantiate() as Node3D
			if packed is Mesh:
				var instance := MeshInstance3D.new()
				instance.mesh = packed
				return instance
	return null


## Placeholder deck until the modelled one lands: a slab with a live screen, thumb keys and a stub
## antenna, built from the palette so it reads as the real prop.
func _build_deck_placeholder(host: Node3D) -> void:
	var shell := HackKit.paint(HackKit.GUNMETAL, 0.38)
	var trim := HackKit.paint(HackKit.SAFETY_ORANGE, 0.5)
	HackKit.box(host, Vector3(0.42, 0.06, 0.3), Vector3.ZERO, shell, "Case")
	HackKit.box(host, Vector3(0.34, 0.01, 0.2), Vector3(0, 0.036, -0.02), trim, "Bezel")
	var screen := HackKit.box(host, Vector3(0.3, 0.004, 0.17), Vector3(0, 0.042, -0.025),
			HackKit.screen(HackKit.CYAN, 0.8), "DeckScreen")
	if hud and hud.deck_screen_view:
		var material := StandardMaterial3D.new()
		material.albedo_texture = hud.deck_screen_view.get_texture()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.emission_enabled = true
		material.emission = Color("#C8FF1E")
		material.emission_energy_multiplier = 0.35
		material.emission_texture = hud.deck_screen_view.get_texture()
		screen.material_override = material
	for i in 6:
		HackKit.box(host, Vector3(0.03, 0.012, 0.02), Vector3(-0.12 + i * 0.05, 0.036, 0.11),
				HackKit.paint(HackKit.BONE, 0.5), "Key%d" % i)
	HackKit.cylinder(host, 0.008, 0.22, Vector3(-0.18, 0.12, 0.12), HackKit.metal(HackKit.STEEL), "Antenna")
	HackKit.label(host, "NK-7", Vector3(0, 0.03, 0.14), PI, 40, HackKit.SAFETY_ORANGE)


func _build_tablet_placeholder(host: Node3D) -> void:
	var shell := HackKit.paint(HackKit.GRAPHITE, 0.35)
	HackKit.box(host, Vector3(0.28, 0.006, 0.2), Vector3.ZERO, shell, "Slab")
	HackKit.box(host, Vector3(0.25, 0.002, 0.16), Vector3(0, 0.005, 0), HackKit.screen(HackKit.ACID, 0.4), "TabletScreen")
	HackKit.label(host, "\u25c6", Vector3(0.09, 0.01, 0.07), 0, 30, HackKit.ACID)


# --- input --------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	# Weapons down: the trigger never reaches the character while the deck is out, so a fire press
	# cannot both run a hack and shoot. The rig reads `fire` by polling, so its own hack still runs.
	if weapons_down() and event.is_action_pressed(&"fire"):
		get_viewport().set_input_as_handled()
		return
	if player == null:
		return
	if event is InputEventMouseMotion and hud and hud.is_feed_open():
		hud.feed.pan((event as InputEventMouseMotion).relative)
	if event is InputEventMouseButton and event.pressed:
		if hud and hud.is_feed_open():
			var button := event as InputEventMouseButton
			if button.button_index == MOUSE_BUTTON_WHEEL_UP:
				hud.feed.zoom(1.0)
			elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				hud.feed.zoom(-1.0)


func _process(_delta: float) -> void:
	if player == null:
		return
	_poll_damage()
	_drive_bus()
	if not auto_run:
		return
	var feed_open: bool = hud != null and hud.is_feed_open()
	# Inputs are edge-triggered and the rig only undoes what it started, so anything else (a level
	# script, a cutscene, a test) can drive the devices without the rig fighting it.
	var sight_key := Input.is_action_pressed(&"cyber_sight")
	if sight_key != _sight_key:
		_sight_key = sight_key
		sight.set_active(sight_key and not deck.deployed and not deck.deploying and not feed_open)
	if sight_key and (deck.deployed or feed_open):
		sight.set_active(false)
	# Deck: held.
	var deck_key := Input.is_action_pressed(&"cyberdeck")
	if deck_key and not _deck_key and not deck.deployed and not deck.deploying:
		deck.deploy()
	elif not deck_key and _deck_key:
		if feed_open:
			hud.close_feed()
		deck.holster()
	_deck_key = deck_key
	# Tablet: held, works while moving.
	var tablet_key := Input.is_action_pressed(&"tablet")
	if tablet_key and not _tablet_key and not hud.is_tablet_open():
		hud.open_tablet(player)
	elif not tablet_key and _tablet_key and hud.is_tablet_open():
		hud.close_tablet()
	_tablet_key = tablet_key
	if hud.is_tablet_open():
		if Input.is_action_just_pressed(&"hack_next"):
			hud.tablet.next_page(1)
		if Input.is_action_just_pressed(&"hack_prev"):
			hud.tablet.next_page(-1)
		if Input.is_action_just_pressed(&"interact"):
			hud.tablet.add_waypoint_here()
		if Input.is_action_just_pressed(&"reload"):
			hud.tablet.clear_waypoints()
	# Deck actions.
	if deck.deployed and not feed_open:
		if Input.is_action_just_pressed(&"hack_next"):
			deck.cycle(1)
		if Input.is_action_just_pressed(&"hack_prev"):
			deck.cycle(-1)
		for i in 5:
			if Input.is_action_just_pressed(StringName("hack_select_%d" % (i + 1))):
				deck.selected = mini(i, deck.entries.size() - 1)
		if Input.is_action_just_pressed(&"fire"):
			if deck.execute() > 0.0:
				cloak.notify_attack()
	if feed_open:
		if Input.is_action_just_pressed(&"interact"):
			hud.feed.tag()
		if Input.is_action_just_pressed(&"reload"):
			cycle_feed_camera()
	# Cyber sight actions.
	if sight.active and not deck.deployed:
		if Input.is_action_just_pressed(&"fire"):
			if sight.execute():
				cloak.notify_attack()
		if Input.is_action_just_pressed(&"interact"):
			sight.tag()
		for i in 5:
			if Input.is_action_just_pressed(StringName("hack_select_%d" % (i + 1))):
				sight.select_index(i)
		if Input.is_action_just_pressed(&"hack_next"):
			sight.cycle(1)
		if Input.is_action_just_pressed(&"hack_prev"):
			sight.cycle(-1)
		if Input.is_action_just_pressed(&"reload"):
			hud.toggle_help()
	# Tendril lash: the signature attack, on its own key. It spends bandwidth out of the sight's
	# pool even with the sight down, which is why it is not inside the sight's own input block.
	# Hands on the deck, or streaming a camera feed: the lash waits, exactly like the trigger does.
	# A raised sight does not block it — the wires are a physical attack, and the sight is the
	# mode that reads its telegraph.
	if Input.is_action_just_pressed(&"tendril_lash") and not _hands_full():
		if tendril and tendril.trigger():
			cloak.notify_attack()
	# Cloak: a toggle, not a hold, and it drops the moment the runner attacks.
	if Input.is_action_just_pressed(&"hack_cloak"):
		if cloak.active:
			cloak.lower(&"stowed")
		else:
			cloak.raise()
	if Input.is_action_just_pressed(&"hack_debug"):
		debug_overlay.toggle()
	_update_devices()


## Whatever the runner does that gives him away drops the cloak.
func _on_player_action(action: StringName) -> void:
	match action:
		&"fire":
			cloak.notify_attack()
		&"melee":
			var result := dagger.melee(player.get("is_aiming") if "is_aiming" in player else false)
			if result == &"slash" or result == &"stab" or result == &"takedown":
				cloak.notify_attack()
		&"weapon_swap":
			if dagger.is_drawn():
				dagger.stow()


## Feed the HUD bus with the layer's live values, only when they change.
func _drive_bus() -> void:
	if sight == null:
		return
	var used := clampi(roundi((1.0 - sight.bandwidth_fraction()) * float(_cap_segments)), 0, _cap_segments)
	if used != int(_last_bus.get("bw", -1)):
		_last_bus["bw"] = used
		bandwidth_changed.emit(used, _cap_segments)
	var rows := _bus_quickhacks()
	if rows != _last_bus.get("qh", []):
		_last_bus["qh"] = rows
		quickhacks_changed.emit(rows)
	var trace := clampf(Hacknet.trace(_sector()), 0.0, 1.3)
	if absf(trace - float(_last_bus.get("trace", -1.0))) > 0.005:
		_last_bus["trace"] = trace
		trace_changed.emit(trace / 1.3, &"tracing" if trace > 0.01 else &"clear")
	var target := _bus_target()
	if target != _last_bus.get("target", {}):
		_last_bus["target"] = target
		target_changed.emit(target)
	var prompts := _bus_prompts()
	if prompts != _last_bus.get("prompts", []):
		_last_bus["prompts"] = prompts
		prompts_changed.emit(prompts)
	var cloaked: bool = cloak != null and cloak.active
	if cloaked != bool(_last_bus.get("cloaked", false)):
		_last_bus["cloaked"] = cloaked
		cloak_changed.emit(0.18 if cloaked else 1.0, cloaked, false)
	var net := _bus_network()
	if net != _last_bus.get("net", {}):
		_last_bus["net"] = net
		network_changed.emit(net)


## The quickhack list in the HUD's own row shape: name, cost, glyph family and state chip.
func _bus_quickhacks() -> Array:
	var out: Array = []
	if sight == null:
		return out
	for hack in sight.library:
		var state := &"ready"
		match sight.status_of(hack):
			"TRACED":
				state = &"traced"
			"COOLING", "LOW BW":
				state = &"cooling"
		out.append({"name": hack.hack_name, "cost": roundi(hack.bandwidth),
				"icon": _bus_icon(hack.code), "state": state})
	return out


## Glyph families the HUD knows how to draw, keyed by the hack's stable code.
func _bus_icon(code: String) -> StringName:
	match code:
		"QH-02":
			return &"grid"
		"QH-03":
			return &"camera"
		"QH-05":
			return &"deck"
	return &"sight"


func _bus_target() -> Dictionary:
	if sight == null or sight.lock_target == null or not is_instance_valid(sight.lock_target):
		return {}
	if sight.lock_kind == &"enemy":
		var intel := QuickhackEffects.intel(sight.lock_target)
		var distance := sight.lock_target.global_position.distance_to(sight._eye())
		return {"name": String(intel.get("name", "UNKNOWN")), "archetype": String(intel.get("archetype", "-")),
				"affiliation": String(intel.get("affiliation", "FACTION // UNLISTED")),
				"range": "%03d M" % roundi(distance), "threat": int(intel.get("threat", 1)),
				"abilities": intel.get("abilities", []), "logged": Hacknet.intel().has(
						String(intel.get("id", intel.get("name", "contact"))))}
	var node := sight.lock_target as HackableNode
	if node:
		return {"name": node.display_name(), "archetype": HackTypes.category_name(node.category()),
				"affiliation": "SECTOR %s" % String(node.sector), "range": "DECK REQUIRED",
				"abilities": [node.def().detail.to_upper()], "logged": false}
	return {}


func _bus_prompts() -> Array:
	var prompts_first: Array = []
	if tendril:
		prompts_first.append({"key": HackInput.keycap(&"tendril_lash"),
				"label": tendril.hud_tag()})
	if deck and deck.deployed:
		return [{"key": "LMB", "label": "RUN HACK"}, {"key": "V", "label": "STOW"}]
	if sight and sight.active:
		return prompts_first + [{"key": "LMB", "label": "EXECUTE"}, {"key": "E", "label": "TAG"},
				{"key": "F5-F9", "label": "SELECT"}]
	return prompts_first


func _bus_network() -> Dictionary:
	var taken := 0
	var total := 0
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group(&"security_cameras"):
			var camera := node as SecurityCamera
			if camera:
				total += 1
				if camera.is_feed_ready():
					taken += 1
	return {"network": "SECTOR %s" % _sector(), "cameras": taken, "cameras_max": maxi(total, 1),
			"recording": sight != null and sight.active, "uplink": 0.0 if Hacknet.satellite_jammed() else 1.0}


func _sector() -> StringName:
	if player and is_inside_tree() and get_tree().current_scene \
			and get_tree().current_scene.has_method(&"sector_at"):
		return get_tree().current_scene.call(&"sector_at", player.global_position)
	return &"A"


## Cycle the feed through the cameras the deck has already taken.
func cycle_feed_camera() -> void:
	if not is_inside_tree():
		return
	var cameras: Array[SecurityCamera] = []
	for node in get_tree().get_nodes_in_group(&"security_cameras"):
		var camera := node as SecurityCamera
		if camera and camera.is_feed_ready():
			cameras.append(camera)
	if cameras.size() < 2:
		return
	_feed_camera_index = (_feed_camera_index + 1) % cameras.size()
	hud.open_feed(cameras[_feed_camera_index])


func _update_devices() -> void:
	var decked: bool = deck.deployed or deck.deploying
	if deck_device:
		deck_device.visible = deck.deploy_blend() > 0.02 or decked
		deck_device.scale = Vector3.ONE * lerpf(0.7, 1.0, deck.deploy_blend())
	if tablet_device:
		tablet_device.visible = hud != null and hud.is_tablet_open()
	if decked != _was_decked:
		_was_decked = decked
		stance_changed.emit(decked)


func _physics_process(_delta: float) -> void:
	if player == null:
		return
	if "velocity" in player and player.get("velocity") is Vector3:
		var velocity: Vector3 = player.get("velocity")
		var flat := Vector2(velocity.x, velocity.z)
		# The device is out: the runner commits to the shot and cannot keep his run speed.
		var cap := -1.0
		if deck.deployed or (hud and hud.is_feed_open()):
			cap = decked_speed
		elif tendril and tendril.busy():
			cap = tendril.strike_speed
		if cap >= 0.0 and flat.length() > cap:
			flat = flat.normalized() * cap
			player.set("velocity", Vector3(flat.x, velocity.y, flat.y))
