## The visor suite: thermal, night vision and the scan pulse, checked without a renderer.
##
##   godot --headless --path game res://tests/vision_test.tscn
##
## What it proves, in the order docs/vision-modes.md states the contract:
##   * the band model — a runner's body reads HOT, masonry at ambient reads COLD, and a corpse walks
##     down through WARM to COLD as it cools;
##   * the heat pass is a second camera on its own layer — its cull mask is that layer alone, a body's
##     meshes ride the heat overlay with the body's own temperature, a body behind a wall is pulled
##     off the layer, and disabling the mode leaves the scene exactly as it was;
##   * the intensifier's automatic brightness control lifts a dark corridor by several stops and does
##     not clip a lit room;
##   * the pulse resolves contacts inside its radius through a wall, refuses contacts outside it,
##     dims a concealed one, and is gated by both the cooldown and the cell;
##   * a pulse is an emission the WARDENs inside it hear;
##   * the HUD receives all of it.
##
## The pulse section drives stub WARDENs that implement exactly the contract in
## docs/hacking-contracts.md §3.1 (dead / is_alive / has_cover / receive_sound /
## stealth_concealment), because what is under test is that the layer only needs the contract.
##
## Fails (exit 1) on any failed check, and `ErrorCapture` turns any engine error or warning into a
## failure, the same gate as the rest of the suite.
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const SCOUT := preload("res://combat/archetypes/scout.tres")
const GUNNER := preload("res://combat/archetypes/gunner.tres")
const NEUROMANCER := preload("res://characters/neuromancer.tres")
const KILLSHOT := preload("res://characters/killshot.tres")


## A WARDEN as the vision layer sees one: the documented duck-typed contract, nothing else.
class StubWarden:
	extends Node3D

	var archetype: EnemyArchetype
	var model: Node3D
	var dead := false
	var sounds_heard := 0
	var concealment := 0.0
	var covering := false

	func is_alive() -> bool:
		return not dead

	func has_cover() -> bool:
		return covering

	func is_crouching() -> bool:
		return false

	func receive_sound(_at: Vector3) -> void:
		sounds_heard += 1

	func stealth_concealment() -> float:
		return concealment


var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0
var arena: Node3D
var player: ThirdPersonCharacter
var rig: VisionRig
var hud: RunnerHud


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	_input_actions()
	await _band_model()
	await _heat_pass()
	_intensifier()
	await _pulse()
	await _hud_binding()
	arena.queue_free()
	await get_tree().process_frame


# --- 1. the input map and the band model ---------------------------------------

func _input_actions() -> void:
	VisionInput.ensure()
	_check(InputMap.has_action(&"vision_thermal"), "thermal binds at runtime")
	_check(InputMap.has_action(&"vision_night"), "night vision binds at runtime")
	_check(InputMap.has_action(&"scan_pulse"), "the pulse binds at runtime")
	_check(InputMap.action_get_events(&"vision_thermal").size() > 0, "the thermal action has a key")
	_check(VisionInput.keycap(&"vision_thermal") == "4", "the visor block prints the bound key")


func _band_model() -> void:
	_check(VisionTypes.band(VisionTypes.BODY_C) == &"hot", "a runner's body temperature is in the hot band")
	_check(VisionTypes.band(VisionTypes.AMBIENT_C) == &"cold", "masonry at ambient is in the cold band")
	_check(VisionTypes.band(VisionTypes.MACHINE_C) == &"hot", "a warm machine housing is in the hot band")
	_check(VisionTypes.normalised(VisionTypes.AMBIENT_C) <= 0.001, "ambient normalises to 0")
	_check(absf(VisionTypes.normalised(VisionTypes.HOT_C) - 1.0) <= 0.001,
			"the top of the band normalises to 1")
	var body := VisionTypes.normalised(VisionTypes.BODY_C)
	_check(body > 0.3 and body < 0.7, "a body sits in the upper half of the band (%.2f)" % body)

	await _arena()
	var holder := Node3D.new()
	arena.add_child(holder)
	var body_node := _box("Body", Vector3(0.5, 0.5, 0.5), Vector3(2, 1, 0), Color("#b3121f"), holder)
	var body_source := ThermalSource.new()
	arena.add_child(body_source)
	body_source.bind_host(holder)
	_check(body_source.band() == &"hot", "a live source reads hot")
	_check(body_source.meshes.size() > 0, "the source finds the body's meshes")

	var wall_node := _box("WarmWall", Vector3(1, 3, 0.2), Vector3(4, 1.5, -6), Color("#d9dcd6"))
	var wall_source := ThermalSource.new()
	wall_source.kind = VisionTypes.Source.STRUCTURE
	wall_source.temperature_c = VisionTypes.AMBIENT_C
	wall_source.cools_on_death = false
	arena.add_child(wall_source)
	wall_source.bind_host(wall_node)
	_check(wall_source.band() == &"cold", "a wall at ambient reads cold")

	# A corpse cools: hot -> warm -> cold, monotonically.
	var now := 10.0
	body_source.temperature_c = VisionTypes.BODY_C
	body_source.note_death(now)
	var at_death := body_source.temperature_at(now)
	var after_minute := body_source.temperature_at(now + 60.0)
	var after_five := body_source.temperature_at(now + 300.0)
	_check(at_death > VisionTypes.WARM_LIMIT_C, "a corpse starts hot")
	_check(after_minute < at_death and after_five < after_minute, "a corpse cools monotonically")
	_check(VisionTypes.band(after_minute) != &"hot",
			"a corpse is out of the hot band after a minute (%.1f C)" % after_minute)
	_check(VisionTypes.band(after_five) == &"cold",
			"a corpse reads cold after five minutes (%.1f C)" % after_five)
	body_source.queue_free()
	wall_source.queue_free()
	body_node.queue_free()
	wall_node.queue_free()


# --- 2. the heat pass ----------------------------------------------------------

func _heat_pass() -> void:
	var agent := await _spawn_agent(SCOUT, Vector3(0.0, 0.0, -3.0))
	var hidden := await _spawn_agent(GUNNER, Vector3(0.0, 0.0, -12.0))
	# A wall between the runner at z = 0 and the far WARDEN at z = -12, with real collision.
	_wall(Vector3(0.0, 1.6, -7.5), Vector3(8.0, 3.2, 0.3))
	await _frames(3)

	rig = VisionRig.new()
	rig.name = "VisionRig"
	player.add_child(rig)
	await _frames(4)
	_check(rig.thermal != null and rig.night != null and rig.pulse != null,
			"the rig brings the thermal rig, the light tube and the pulse")

	rig.set_mode(VisionTypes.Mode.THERMAL)
	await _frames(4)
	_check(rig.thermal.active, "thermal enables")
	_check(rig.thermal.heat_camera.cull_mask == 1 << ThermalView.HEAT_LAYER,
			"the heat camera renders one dedicated layer only")
	_check(rig.thermal.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
			"the heat pass runs while the mode is on")
	_check(rig.thermal.layer.visible, "the thermal composite is on screen")

	var open_source := _source_for(rig, agent)
	var hidden_source := _source_for(rig, hidden)
	_check(open_source != null, "the near WARDEN has a thermal source")
	_check(hidden_source != null, "the far WARDEN has a thermal source")
	if open_source == null or hidden_source == null:
		return
	_check(open_source.overlay != null, "the source rides a heat overlay")
	_check(absf(float(open_source.overlay.get_shader_parameter("temperature_c")) - VisionTypes.BODY_C)
			<= 0.5, "the overlay carries the body's own temperature")
	_check(open_source.meshes.size() > 0 and _has_heat_layer(open_source.meshes[0]),
			"the body's meshes are on the heat layer")

	rig.thermal._update_occlusion()
	_check(_has_heat_layer(open_source.meshes[0]), "an exposed body stays in the heat pass")
	_check(not _has_heat_layer(hidden_source.meshes[0]),
			"a WARDEN behind a wall is pulled out of the heat pass")
	_check(rig.thermal.occluded_meshes > 0, "the occlusion pass reported the blocked body")

	# A corpse stops reading hot: the overlay follows the source down the cooling curve.
	open_source.temperature_c = VisionTypes.BODY_C
	open_source.note_death(Time.get_ticks_msec() / 1000.0 - 240.0)
	open_source.update_heat(0.0)
	var cooled := float(open_source.overlay.get_shader_parameter("temperature_c"))
	_check(cooled < VisionTypes.WARM_LIMIT_C, "a corpse cools inside the heat pass (%.1f C)" % cooled)

	# A gun firing across a rebuild must not leave a stale connection on the gun: the sources are
	# rebuilt on every enable, and a lambda left pointing at a freed source errors on the next shot.
	for _cycle in 2:
		rig.set_mode(VisionTypes.Mode.NONE)
		await _frames(2)
		rig.set_mode(VisionTypes.Mode.THERMAL)
		await _frames(2)
		agent.gun.fired.emit({})
		await _frames(2)
	_check(true, "toggling the visor between shots leaves no stale gun connection")
	var barrel: ThermalSource = null
	for source in rig.thermal.sources:
		if source.kind == VisionTypes.Source.WEAPON:
			barrel = source
			break
	_check(barrel != null and barrel.temperature() > VisionTypes.AMBIENT_C + 10.0,
			"a fired weapon carries its own heat")

	# Another layer may own the overlay slot: the heat pass has to hand it back untouched.
	var coat := _box("Coated", Vector3(0.4, 0.4, 0.4), Vector3(6, 1, 0), Color("#22e0d6"))
	var original := StandardMaterial3D.new()
	original.resource_name = "cloak_shell"
	coat.material_overlay = original
	var coated := ThermalSource.new()
	arena.add_child(coated)
	coated.bind_host(coat)
	coated.attach_heat(ThermalView.HEAT_SHADER, ThermalView.HEAT_LAYER, 0.0)
	_check(coat.material_overlay != original, "the heat pass takes the overlay while it is on")
	coated.detach_heat()
	_check(coat.material_overlay == original, "disabling gives another layer's overlay back")
	coated.queue_free()
	coat.queue_free()

	rig.set_mode(VisionTypes.Mode.NONE)
	await _frames(3)
	_check(not rig.thermal.active, "thermal disables")
	_check(rig.thermal.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"the heat pass stops when the mode does")
	# The toggles above rebuilt the source list, so the source is fetched again: re-enabling is what
	# picks up a WARDEN who walked into the room, and the old sources are gone.
	open_source = _source_for(rig, agent)
	_check(open_source != null, "the runner is a thermal source after a rebuild")
	if open_source != null:
		_check(not _has_heat_layer(open_source.meshes[0]), "disabling clears the heat layer bit")
		_check(open_source.meshes[0].material_overlay == null, "disabling clears the heat overlay")

	agent.queue_free()
	hidden.queue_free()
	await _frames(2)


# --- 3. the intensifier --------------------------------------------------------

func _intensifier() -> void:
	var dark_gain := NightView.gain_for_luma(0.035)
	var lit_gain := NightView.gain_for_luma(0.45)
	_check(dark_gain > 6.0, "a dark corridor asks for a high gain (%.1fx)" % dark_gain)
	_check(absf(lit_gain - 1.0) < 0.001, "a lit room drives the gain to its floor (%.2fx)" % lit_gain)

	var dark_in := 0.035
	var dark_out := NightView.intensify(dark_in, dark_gain)
	_check(dark_out > dark_in * 4.0,
			"night vision lifts a dark room (%.3f -> %.3f)" % [dark_in, dark_out])
	_check(dark_out > 0.10, "a dark corridor becomes readable")
	_check(NightView.intensify(0.55, dark_gain) < 0.999,
			"the brightest surface in a dark room does not clip")
	_check(NightView.intensify(0.98, lit_gain) < 0.95, "a lit room is not blown out")
	_check(NightView.output_luma(0.04) > 0.12, "the tube's average lands in a readable band")

	rig.night.enable()
	_check(rig.night.layer.visible, "the intensifier pass goes on screen")
	rig.night.disable()
	_check(not rig.night.layer.visible, "the intensifier pass comes off screen")


# --- 4. the pulse --------------------------------------------------------------

func _pulse() -> void:
	# The heat pass left real WARDENs in the arena; the pulse section counts contacts, so they go.
	for node in arena.get_children():
		if node is EnemyAgent:
			node.queue_free()
	await _frames(2)
	rig.power.charge = rig.power.capacity
	rig.pulse.cooldown_left = 0.0
	var near := _spawn_stub(SCOUT, Vector3(3.0, 0.0, -2.0))
	var through := _spawn_stub(GUNNER, Vector3(0.0, 0.0, -12.0))
	var far := _spawn_stub(GUNNER, Vector3(30.0, 0.0, -3.0))
	await _frames(2)

	var result := rig.pulse.try_pulse()
	_check(result["ok"], "the pulse fires with a full cell and no cooldown")
	var contacts: Array = result["contacts"]
	_check(contacts.size() == 2, "the pulse resolves the two contacts inside its radius (%d)" % contacts.size())
	var found_near := _contact_for(contacts, near)
	var found_through := _contact_for(contacts, through)
	_check(found_near != null, "a WARDEN in the open inside the radius is resolved")
	_check(found_through != null, "a WARDEN behind the wall inside the radius is resolved")
	_check(_contact_for(contacts, far).is_empty(), "a WARDEN outside the radius is not resolved")
	if found_through != null:
		_check(bool(found_through["through_wall"]), "the wall contact is flagged as through geometry")
		_check(String(found_through["archetype"]) == "GUNNER",
				"the contact carries its archetype (%s)" % found_through["archetype"])
		_check(int(round(found_through["distance"])) == 12,
				"the contact carries its range (%.1f m)" % found_through["distance"])
	if found_near != null and found_through != null:
		_check(contacts[0]["distance"] <= contacts[1]["distance"], "contacts arrive nearest first")
		_check(found_near["confidence"] > found_through["confidence"],
				"a near contact resolves firmer than a far one")
		_check(VisionTypes.contact_band(1.0) == &"firm" and VisionTypes.contact_band(0.1) == &"faint",
				"confidence maps to the panel's bands")

	# The trade: the pulse is an emission and the WARDENs inside it hear it.
	_check(near.sounds_heard > 0, "a WARDEN inside the pulse heard it")
	_check(through.sounds_heard > 0, "a WARDEN behind the wall heard it too")
	_check(far.sounds_heard == 0, "a WARDEN outside the emission did not")

	# Gates: cooldown, then the cell.
	var again := rig.pulse.try_pulse()
	_check(not again["ok"] and again["reason"] == &"cooling", "the cooldown refuses a second pulse")
	rig.pulse.cooldown_left = 0.0
	rig.power.charge = rig.pulse.cost - 1.0
	var broke := rig.pulse.try_pulse()
	_check(not broke["ok"] and broke["reason"] == &"no_power", "a flat cell refuses the pulse")
	rig.power.charge = rig.power.capacity
	var paid := rig.pulse.try_pulse()
	_check(paid["ok"], "the pulse fires again once the cell can pay")
	_check(absf(rig.power.charge - (rig.power.capacity - rig.pulse.cost)) < 0.01,
			"the pulse spends its cost (%.0f left)" % rig.power.charge)

	# Concealment dims a contact, read from the model the AI's own perception uses.
	var concealed := _spawn_stub(SCOUT, Vector3(-3.0, 0.0, -2.0))
	concealed.concealment = 0.9
	var covered := _spawn_stub(GUNNER, Vector3(-6.0, 0.0, -2.0))
	covered.covering = true
	rig.pulse.cooldown_left = 0.0
	rig.power.charge = rig.power.capacity
	var shaded: Array = rig.pulse.try_pulse()["contacts"]
	var open_contact := _contact_for(shaded, near)
	var shaded_contact := _contact_for(shaded, concealed)
	var covered_contact := _contact_for(shaded, covered)
	if open_contact != null and shaded_contact != null:
		_check(shaded_contact["confidence"] < open_contact["confidence"],
				"a WARDEN in vegetation resolves dimmer")
		_check(bool(shaded_contact["concealed"]), "the contact is flagged as concealed")
	if open_contact != null and covered_contact != null:
		_check(covered_contact["confidence"] < open_contact["confidence"],
				"a WARDEN in cover resolves dimmer")
		_check(bool(covered_contact["in_cover"]), "the contact is flagged as in cover")

	# The Neuromancer's deck runs the same suit hardware stronger.
	var theirs := ScanPulse.new()
	add_child(theirs)
	theirs.configure_for(NEUROMANCER)
	_check(theirs.radius > rig.pulse.radius, "the Neuromancer's pulse reaches further")
	_check(theirs.cooldown < rig.pulse.cooldown, "the Neuromancer's pulse cools faster")
	_check(theirs.cost < rig.pulse.cost, "the Neuromancer's pulse costs less of the cell")
	theirs.configure_for(KILLSHOT)
	_check(absf(theirs.radius - 18.0) < 0.01, "the other runners carry the standard pulse")
	theirs.queue_free()

	# The cell drains while a mode runs, and the visor shuts itself off when it is empty.
	rig.set_mode(VisionTypes.Mode.NIGHT)
	var before := rig.power.charge
	for _step in 20:
		await get_tree().physics_frame
	_check(rig.power.charge < before, "night vision draws on the cell while it runs")
	rig.power.charge = 0.0
	await _frames(3)
	_check(rig.mode == VisionTypes.Mode.NONE, "an empty cell shuts the visor down")

	near.queue_free()
	through.queue_free()
	far.queue_free()
	concealed.queue_free()
	covered.queue_free()
	await _frames(2)


# --- 5. the HUD ----------------------------------------------------------------

func _hud_binding() -> void:
	_check(hud != null, "the HUD is up")
	if hud == null:
		return
	var panel := hud.find_child("ScanOverlay", true, false) as HudScan
	_check(panel != null, "the HUD carries the visor block and the scan panel")
	if panel == null:
		return
	rig.power.charge = rig.power.capacity
	rig.pulse.cooldown_left = 0.0
	rig.set_mode(VisionTypes.Mode.THERMAL)
	await _frames(2)
	_check(panel.mode == &"thermal", "the HUD shows thermal on (%s)" % panel.mode)
	_check(absf(panel.charge - rig.power.charge) < 8.0, "the HUD shows the cell")
	rig.set_mode(VisionTypes.Mode.NONE)
	await _frames(2)
	_check(panel.mode == &"none", "the HUD shows the visor off")

	var witness := _spawn_stub(SCOUT, Vector3(4.0, 0.0, -4.0))
	await _frames(2)
	var fired := rig.scan()
	_check(fired["ok"], "the HUD-bound rig fires a pulse")
	await _frames(3)
	_check(panel.contacts.size() == fired["contacts"].size(),
			"the HUD received the scan contacts (%d)" % panel.contacts.size())
	if not panel.contacts.is_empty():
		var first: Dictionary = panel.contacts[0]
		_check(first.has("archetype") and first.has("distance"),
				"the panel has an archetype and a range for each contact")
	_check(absf(panel.radius - rig.pulse.radius) < 0.01, "the panel shows the stated radius")
	_check(not panel.scan_ready, "the panel shows the pulse cooling")
	_check(absf(panel.pulse_cost - rig.pulse.cost) < 0.01, "the panel shows the pulse's cost")
	witness.queue_free()


# --- fixtures ------------------------------------------------------------------

func _arena() -> Node3D:
	if arena != null:
		return arena
	arena = Node3D.new()
	arena.name = "Arena"
	add_child(arena)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 0.4, 80)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.2, 0)
	floor_body.collision_layer = CombatTeam.LAYER_WORLD
	arena.add_child(floor_body)
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	arena.add_child(player)
	player.global_position = Vector3(0, 0.05, 0)
	player.reset_physics_interpolation()
	hud = HUD_SCENE.instantiate() as RunnerHud
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	await _frames(3)
	return arena


func _box(name: String, size: Vector3, at: Vector3, colour: Color, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	node.material_override = material
	node.position = at
	(parent if parent else arena).add_child(node)
	return node


## A wall with collision: the heat pass and the pulse both have to respect real geometry.
func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "WallBody"
	body.collision_layer = CombatTeam.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	arena.add_child(body)
	_box("WallMesh", size, at, Color("#d9dcd6"))
	return body


func _spawn_agent(archetype: EnemyArchetype, at: Vector3) -> EnemyAgent:
	var agent := EnemyAgent.new()
	agent.archetype = archetype
	arena.add_child(agent)
	agent.global_position = at
	agent.reset_physics_interpolation()
	await _frames(3)
	return agent


func _spawn_stub(archetype: EnemyArchetype, at: Vector3) -> StubWarden:
	var stub := StubWarden.new()
	stub.archetype = archetype
	stub.name = "Warden_%s" % archetype.callsign
	var model := Node3D.new()
	model.name = "model"
	var mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.85
	mesh.mesh = capsule
	model.add_child(mesh)
	stub.model = model
	stub.add_child(model)
	arena.add_child(stub)
	stub.add_to_group(&"enemies")
	stub.global_position = at
	return stub


func _source_for(source_rig: VisionRig, agent: EnemyAgent) -> ThermalSource:
	for source in source_rig.thermal.sources:
		if source.host == agent.get(&"model") or source.host == agent:
			return source
	return null


func _has_heat_layer(mesh: GeometryInstance3D) -> bool:
	return (mesh.layers & (1 << ThermalView.HEAT_LAYER)) != 0


func _contact_for(contacts: Array, node: Node) -> Dictionary:
	for contact in contacts:
		if contact["node"] == node:
			return contact
	return {}


func _frames(count: int) -> void:
	for _frame in count:
		await get_tree().process_frame


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
	print("  %s  %s" % ["ok  " if ok else "FAIL", label])
	return ok


func _report() -> void:
	if failures.is_empty():
		print("VISION: %d checks, 0 failures" % checks)
		await get_tree().process_frame
		get_tree().quit(0)
		return
	print("VISION: %d checks, %d FAILURES" % [checks, failures.size()])
	for failure in failures:
		print("  FAIL  %s" % failure)
	await get_tree().process_frame
	get_tree().quit(1)
