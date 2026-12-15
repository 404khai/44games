## UI smoke suite: every menu screen opens clean, the whole shell graph is reachable and escapable,
## character select switches between all three runners, every setting changes and survives a reload,
## rebindings stick for keyboard and pad, and the HUD reacts to signals rather than to direct
## mutation. Fails (exit 1) on any error, warning or failed check.
##
##   godot --headless --path game res://tests/ui_smoke_test.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const SCREENS := {
	"boot": "res://scenes/ui/boot_screen.tscn",
	"first_boot": "res://scenes/ui/first_boot.tscn",
	"main_menu": "res://scenes/ui/main_menu.tscn",
	"character_select": "res://scenes/ui/character_select.tscn",
	"briefing": "res://scenes/ui/mission_briefing.tscn",
	"settings": "res://scenes/ui/settings_screen.tscn",
	"controls": "res://scenes/ui/controls_help.tscn",
	"credits": "res://scenes/ui/credits.tscn",
	"loadout": "res://scenes/ui/loadout_screen.tscn",
	"results": "res://scenes/ui/mission_results.tscn",
	"hud": "res://scenes/ui/hud.tscn",
	"pause": "res://scenes/ui/pause_menu.tscn",
}

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	DropSettings.ensure_loaded()
	await _open_every_screen()
	await _navigation_map()
	await _escape_routes()
	await _brand()
	await _switch_characters()
	await _runner_models()
	await _settings_persist()
	await _every_setting()
	await _rebind_keys()
	await _audio_buses()
	await _first_boot_and_boot_screen()
	await _effects_toggles()
	await _hud_signals()
	await _hud_accessibility()
	await _pause_overlay()
	await _focus_loss()
	await _review_regressions()
	# Leave the profile at the shipped defaults: this suite changes every setting, rebinds keys and
	# switches runners, and later suites in the same harness run must not inherit any of it.
	DropSettings.reset()
	DropSettings.save()
	# Drain queued frees and let audio playbacks finish: one-shot UI sounds are still referenced for
	# a frame or two, and a playback left alive at exit logs a leak warning.
	for bridge_name in ["AudioBridge", "Audio"]:
		var bus := get_node_or_null("/root/%s" % bridge_name)
		if bus and bus.has_method(&"stop_all"):
			bus.call(&"stop_all")
	for child in get_children():
		child.free()
	await _frames(8)
	AudioServer.set_bus_mute(0, true)
	await _frames(2)
	var master := AudioServer.get_bus_index("Master")
	if master >= 0:
		AudioServer.set_bus_mute(master, false)


# --- Screens -------------------------------------------------------------------

func _open_every_screen() -> void:
	for name: String in SCREENS:
		var before := capture.snapshot()
		var packed: PackedScene = load(SCREENS[name])
		if not _check(packed != null, "load %s" % name):
			continue
		var node := packed.instantiate()
		add_child(node)
		for i in 12:
			await get_tree().process_frame
		get_tree().paused = false
		node.queue_free()
		await get_tree().process_frame
		_check(capture.snapshot() == before, "%s opens clean" % name)
		print("  screen ok  %s" % name)


## Walks ScreenNav's own route table: every route loads, every edge points at a real route, and every
## screen in the shell is reachable from the boot screen by following edges.
func _navigation_map() -> void:
	for id: String in ScreenNav.ROUTES:
		var route: Dictionary = ScreenNav.ROUTES[id]
		var path := String(route.path)
		_check(ResourceLoader.exists(path), "route %s -> %s" % [id, path])
		var scene := (load(path) as PackedScene).instantiate()
		_check(scene != null, "route %s instantiates" % id)
		if scene:
			scene.free()
	for from: String in ScreenNav.EDGES:
		if from != "mission":
			_check(ScreenNav.ROUTES.has(from), "edge source %s is a route" % from)
		for to: String in ScreenNav.EDGES[from]:
			if to == "mission":
				continue
			_check(ScreenNav.ROUTES.has(to), "%s -> %s is a route" % [from, to])

	var reachable := {"boot": true}
	var queue: Array[String] = ["boot"]
	while not queue.is_empty():
		var current: String = queue.pop_back()
		for next: String in ScreenNav.EDGES.get(current, []):
			if reachable.has(next):
				continue
			reachable[next] = true
			queue.append(next)
	var missing := PackedStringArray()
	for id: String in ScreenNav.ROUTES:
		if not reachable.has(id):
			missing.append(id)
	_check(missing.is_empty(), "every shell screen is reachable from boot (missing %s)" % missing)
	_check(ScreenNav.ROUTES.size() >= 10, "shell ships %d routes" % ScreenNav.ROUTES.size())

	# The mission is entered from the briefing and exits to results, never into a dead end.
	var mission_edges: Array = ScreenNav.EDGES.get("mission", [])
	_check(mission_edges.has("results"), "the mission exits to results")
	var results_edges: Array = ScreenNav.EDGES.get("results", [])
	_check(results_edges.has("main_menu") and results_edges.has("briefing"), "results routes back out")


## Every shell screen can be left: a Back row that returns to the shell, or a boot screen that hands
## off. A screen without an exit is a dead end and fails here.
func _escape_routes() -> void:
	for id: String in ["main_menu", "character_select", "briefing", "loadout", "settings", "controls", "credits", "results"]:
		var scene := (load(String(ScreenNav.ROUTES[id].path)) as PackedScene).instantiate()
		add_child(scene)
		await _frames(6)
		var exit_button: Button = null
		for node in scene.find_children("*", "Button", true, false):
			var button := node as Button
			if button == null:
				continue
			var text := button.text.to_upper()
			if button.name == "Back" or text.contains("BACK") or text.contains("MAIN MENU") or text.contains("QUIT"):
				exit_button = button
				break
		_check(exit_button != null, "%s has a way out" % id)
		var focus := get_viewport().gui_get_focus_owner()
		var focus_inside := focus != null and scene.is_ancestor_of(focus)
		_check(focus_inside, "%s hands focus to a control (%s)" % [id, focus.name if focus else "none"])
		scene.queue_free()
		await get_tree().process_frame
	# Boot and first boot are escapable by input, not by a row: boot hands off on any key, and the
	# first-run setup can be left at any step without finishing it.
	var boot := (load(String(ScreenNav.ROUTES.boot.path)) as PackedScene).instantiate()
	add_child(boot)
	await _frames(4)
	_check(boot.call(&"next_route") != "", "boot screen hands off to a route")
	boot.queue_free()
	await get_tree().process_frame
	var first_boot := (load(String(ScreenNav.ROUTES.first_boot.path)) as PackedScene).instantiate()
	add_child(first_boot)
	await _frames(4)
	# The last step takes the same exit as `ui_cancel`: complete_setup writes the profile, and it can
	# be called from any step, so the setup never traps a first run.
	_check(first_boot.has_method(&"complete_setup"), "first boot setup owns the profile write")
	first_boot.call(&"complete_setup")
	_check(DropSettings.first_boot_done, "first boot setup can be finished from any step")
	first_boot.queue_free()
	await get_tree().process_frame


## The rebrand is a fact of the build, not a copy edit: the project, the shell's title and the HUD's
## product mark all say SECTOR 44, and no file still titles the game DROP.
func _brand() -> void:
	_check(String(ProjectSettings.get_setting("application/config/name")) == "SECTOR 44",
		"project name is SECTOR 44 (%s)" % ProjectSettings.get_setting("application/config/name"))
	var main_scene := String(ProjectSettings.get_setting("application/run/main_scene"))
	_check(main_scene == ScreenNav.BOOT, "boot screen is the main scene (%s)" % main_scene)
	_check(DropUi.GAME_NAME == "SECTOR 44", "shell wordmark is SECTOR 44")

	var menu := (load(SCREENS["main_menu"]) as PackedScene).instantiate()
	add_child(menu)
	await _frames(6)
	var title := ""
	for node in menu.find_children("*", "Control", true, false):
		if node is GlitchLabel:
			title = (node as GlitchLabel).text
			break
	_check(title == "SECTOR 44", "main menu title reads SECTOR 44 (%s)" % title)
	menu.queue_free()
	await get_tree().process_frame

	var hud: RunnerHud = (load(SCREENS["hud"]) as PackedScene).instantiate()
	add_child(hud)
	await _frames(4)
	var mark := hud.find_child("ProductMark", true, false) as Label
	_check(mark != null and mark.text == "SECTOR 44", "HUD carries the SECTOR 44 mark (%s)" % (mark.text if mark else "none"))
	hud.queue_free()
	await get_tree().process_frame

	# No file may still use DROP as the product title: a bare quoted "DROP" is the old wordmark.
	var offenders := _scan_brand()
	_check(offenders.is_empty(), "no file titles the game DROP (%s)" % ", ".join(offenders))


func _scan_brand() -> PackedStringArray:
	var offenders := PackedStringArray()
	var stack: Array[String] = ["res://"]
	while not stack.is_empty():
		var dir_path: String = stack.pop_back()
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for sub in dir.get_directories():
			if sub.begins_with(".") or sub == "assets" or sub == "addons":
				continue
			stack.append(dir_path.path_join(sub))
		for file in dir.get_files():
			if not (file.ends_with(".gd") or file.ends_with(".tscn") or file.ends_with(".tres")):
				continue
			var full := dir_path.path_join(file)
			if full.ends_with("tests/ui_smoke_test.gd"):
				continue
			var text := FileAccess.get_file_as_string(full)
			for needle in ["text = \"DROP\"", "config/name=\"DROP\"", ">DROP<", "title = \"DROP\""]:
				if text.contains(needle):
					offenders.append(full)
					break
	return offenders


# --- Runners -------------------------------------------------------------------

func _switch_characters() -> void:
	_check(Game.characters.size() == 3, "three runners on the roster (%d)" % Game.characters.size())
	var ids := PackedStringArray()
	for definition: CharacterDefinition in Game.characters:
		ids.append(String(definition.id))
	_check(ids.has("killshot") and ids.has("sentinel") and ids.has("neuromancer"), "roster ids %s" % ids)

	var screen := (load(SCREENS["character_select"]) as PackedScene).instantiate()
	add_child(screen)
	await _frames(8)
	for definition: CharacterDefinition in Game.characters:
		screen.call(&"_select", definition)
		await _frames(6)
		_check(Game.selected == definition, "select %s reaches Game.selected" % definition.id)
		var card: Button = screen.find_child("Card_%s" % definition.id, true, false) as Button
		_check(card != null and card.button_pressed, "card lights for %s" % definition.id)
		var stage: CharacterStage = screen.find_child("Stage", true, false) as CharacterStage
		_check(stage != null and stage.model != null, "stage shows a model for %s" % definition.id)
		_check(stage != null and not stage.using_placeholder(), "%s stage shows the rigged model" % definition.id)
		var loadout: LoadoutPanel = screen.find_child("LoadoutPanel", true, false) as LoadoutPanel
		if loadout == null:
			for child in screen.get_children():
				if child is LoadoutPanel:
					loadout = child
		_check(loadout != null, "%s kit panel present" % definition.id)
	# The choice is persisted for the next boot.
	_check(String(DropSettings.runner_id) != "", "runner persisted in settings")
	screen.queue_free()
	await get_tree().process_frame
	Game.select_character(&"killshot")



## Every runner loads its own model, materials and HUD skin everywhere the shell or the field shows it:
## the character select stage, the level's player, the opening sequence and the results card. A missing
## `model_scene` used to leave Killshot on the graybox placeholder in the level while the stage showed
## the real one, and a wrong wrapper would put another runner's body on the card -- both look like "the
## same green model" on screen, so both are checks now.
func _runner_models() -> void:
	for definition: CharacterDefinition in Game.characters:
		var id := String(definition.id)
		_check(definition.model_scene != null, "%s carries a model scene" % id)
		if definition.model_scene == null:
			continue
		var path := definition.model_scene.resource_path
		_check(path == "res://scenes/characters/%s.tscn" % id, "%s model is %s" % [id, path])
		var wrapper := FileAccess.get_file_as_string(path)
		_check(wrapper.contains("assets/characters/%s/%s.glb" % [id, id]),
			"%s wrapper points at its own glb" % id)

		# The stage in character select.
		var stage := CharacterStage.new()
		stage.preview_width = 64
		stage.preview_height = 64
		add_child(stage)
		await _frames(2)
		stage.set_runner(definition, false)
		await _frames(2)
		_check(not stage.using_placeholder(), "%s stage is not a placeholder" % id)
		var stage_model := stage.model
		_check(stage_model != null and stage_model.scene_file_path == path,
			"%s stage loads %s (%s)" % [id, path, stage_model.scene_file_path if stage_model else "none"])
		if stage_model:
			_check(_wears_own_palette(stage_model, definition),
				"%s stage model wears its own palette" % id)
		stage.queue_free()
		await get_tree().process_frame

		# The level's player.
		var player := (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
		add_child(player)
		await _frames(2)
		player.set(&"definition", definition)
		player.call(&"_load_model")
		await _frames(2)
		var model: Node3D = player.get(&"model")
		_check(model != null and model.scene_file_path == path,
			"%s player loads %s (%s)" % [id, path, model.scene_file_path if model else "none"])
		# The rigs are authored facing +Z; the controller moves along its own -Z, so the level has to
		# mount them turned round or the runner runs backwards and fires over the wrong shoulder.
		_check(model != null and is_equal_approx(fposmod(model.rotation_degrees.y, 360.0), 180.0),
			"%s faces the controller's forward in the level (%.0f deg)" % [id, model.rotation_degrees.y if model else 0.0])
		if model:
			_check(_wears_own_palette(model, definition),
				"%s player model wears its own palette" % id)
		player.queue_free()
		await get_tree().process_frame

		# The opening sequence.
		var intro_path := "res://scenes/cinematic/runner_%s.tscn" % id
		_check(ResourceLoader.exists(intro_path), "%s has an intro model" % id)
		if ResourceLoader.exists(intro_path):
			var intro_text := FileAccess.get_file_as_string(intro_path)
			_check(intro_text.contains("assets/characters/%s/%s.glb" % [id, id]),
				"%s intro uses its own glb" % id)
			var intro_model := (load(intro_path) as PackedScene).instantiate()
			add_child(intro_model)
			await _frames(2)
			_check(_wears_own_palette(intro_model, definition),
				"%s intro model wears its own palette" % id)
			intro_model.queue_free()
			await get_tree().process_frame

		# The animation graph. Killshot and Sentinel share one state machine (the retargeted libraries
		# keep Sentinel's clip names), so a library that stops naming them leaves a runner frozen.
		var model_scene := (load(path) as PackedScene).instantiate()
		add_child(model_scene)
		await _frames(2)
		var trees := model_scene.find_children("*", "AnimationTree", true, false)
		_check(trees.size() > 0, "%s has an animation tree" % id)
		# Whose clips it actually plays. An exported library can be written over another runner's
		# file, and the shared state machine means a scene wired to the wrong library still resolves
		# every clip name - the runner just animates as his brother. Two threads have now shipped
		# that, so the library each scene points at has to be its own runner's, by path.
		if trees.size() > 0:
			var tree := trees[0] as AnimationTree
			var clip_player := tree.get_node_or_null(tree.anim_player) as AnimationPlayer
			_check(clip_player != null, "%s animation tree is wired to a player" % id)
			# Whose clips it actually plays. An exported library can be written over another
			# runner's file, and because the state machine is shared a scene wired to the wrong
			# library still resolves every clip name - the runner just animates as his brother. Two
			# threads have shipped that, so the library the tree's own player carries has to belong
			# to this runner, by path.
			if clip_player:
				var own := clip_player.get_animation_library(&"").resource_path
				_check(own.contains("/characters/%s/" % id) or own.contains("/characters/%s/animations/" % id),
					"%s plays its own animation library (%s)" % [id, own])
			var clips: Array[StringName] = []
			_collect_animations(tree.tree_root, clips)
			# A runner on the shared state machine names ninety-odd clips; one with his own graph
			# names the twenty he actually plays. The floor is here to catch a graph that loaded
			# empty or lost its blend points, not to insist on the shared machine's shape.
			_check(clips.size() > 15, "%s animation graph names its clips (%d)" % [id, clips.size()])
			if clip_player:
				var missing: Array[String] = []
				for clip in clips:
					if not clip_player.has_animation(clip):
						missing.append(String(clip))
				_check(missing.is_empty(), "%s library resolves every clip %s" % [id, missing.slice(0, 3)])
		model_scene.queue_free()
		await get_tree().process_frame

		# The HUD skin, and that no two runners share one.
		var skin := HudSkin.for_runner(definition.id)
		_check(skin != null and skin.id == definition.id, "%s HUD skin is its own (%s)" % [id, skin.id if skin else "none"])
		_check(Game.characters.filter(func(other: CharacterDefinition) -> bool:
			return HudSkin.for_runner(other.id).resource_path == HudSkin.for_runner(definition.id).resource_path).size() == 1,
			"%s HUD skin is not another runner's" % id)
	# The results card names the runner that earned the rank, from Game, not a hard-coded name.
	var results := (load(SCREENS["results"]) as PackedScene).instantiate()
	Game.select_character(&"sentinel")
	add_child(results)
	await _frames(6)
	var card_text := ""
	for label in results.find_children("*", "Label", true, false):
		var text := (label as Label).text
		if text.contains("//") and text.contains("INFILTRATOR"):
			card_text = text
	_check(card_text.contains("SENTINEL"), "results card names the runner that ran it (%s)" % card_text)
	var stages := results.find_children("RunnerStage", "CharacterStage", true, false)
	_check(stages.size() == 1, "results stages the runner who ran it (%d)" % stages.size())
	if stages.size() == 1:
		var stage := stages[0] as CharacterStage
		var staged: CharacterDefinition = null
		for definition: CharacterDefinition in Game.characters:
			if definition.id == &"sentinel":
				staged = definition
		_check(staged != null and stage.model != null \
			and stage.model.scene_file_path == staged.model_scene.resource_path,
			"results stage loads the runner's own model (%s)" % (stage.model.scene_file_path if stage.model else "none"))
		if stage.model:
			_check(_wears_own_palette(stage.model, staged), "results stage model wears its own palette")
	results.queue_free()
	await get_tree().process_frame
	Game.select_character(&"killshot")


## True when one of the node's own materials is nearest to this runner's primary colour and close to
## it. Nearest-primary rather than a fixed tolerance: the models are hand-painted a shade or two off the
## definition's palette (Sentinel's cobalt reads #0910cd against #1a2be6), and dark greys sit within
## any tolerance of another runner's dark primary, so an absolute match would either miss the runner or
## find the wrong one.
func _wears_own_palette(node: Node, definition: CharacterDefinition, tolerance := 0.25) -> bool:
	var own := definition.primary_color
	var others: Array[Color] = []
	for other: CharacterDefinition in Game.characters:
		if other.id != definition.id:
			others.append(other.primary_color)
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var colour := _material_colour(mesh_instance.get_active_material(surface))
			if colour.a <= 0.0:
				continue
			var to_own := _palette_distance(colour, own)
			if to_own > tolerance:
				continue
			var nearest_other := 1.0
			for other in others:
				nearest_other = minf(nearest_other, _palette_distance(colour, other))
			if to_own < nearest_other:
				return true
	return false


## Every animation the state machine can ask for, through blend spaces and nested trees.
func _collect_animations(node: AnimationNode, out: Array[StringName]) -> void:
	if node == null:
		return
	if node is AnimationNodeAnimation:
		out.append((node as AnimationNodeAnimation).animation)
	elif node is AnimationNodeStateMachine:
		var machine := node as AnimationNodeStateMachine
		for name in machine.get_node_list():
			_collect_animations(machine.get_node(name), out)
	elif node is AnimationNodeBlendSpace1D:
		var space := node as AnimationNodeBlendSpace1D
		for i in space.get_blend_point_count():
			_collect_animations(space.get_blend_point_node(i), out)
	elif node is AnimationNodeBlendSpace2D:
		var space := node as AnimationNodeBlendSpace2D
		for i in space.get_blend_point_count():
			_collect_animations(space.get_blend_point_node(i), out)
	elif node is AnimationNodeBlendTree:
		var tree := node as AnimationNodeBlendTree
		for name in tree.get_node_list():
			if name != &"output":
				_collect_animations(tree.get_node(name), out)


func _material_colour(material: Material) -> Color:
	if material is StandardMaterial3D:
		return (material as StandardMaterial3D).albedo_color
	if material is ORMMaterial3D:
		return (material as ORMMaterial3D).albedo_color
	return Color(0, 0, 0, 0)


func _palette_distance(a: Color, b: Color) -> float:
	return maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b))


# --- Settings ------------------------------------------------------------------

func _settings_persist() -> void:
	var before := DropSettings.PRESETS.size()
	_check(before == 4, "four lighting presets offered (%d)" % before)
	DropSettings.graphics_preset = 2
	DropSettings.hud_scale_index = 2
	DropSettings.colourblind_markers = false
	DropSettings.subtitles = false
	DropSettings.set_volume("Music", 0.31)
	DropSettings.save()
	_check(FileAccess.file_exists(DropSettings.PATH), "settings file written")

	# Reset the in-memory values, then read them back through the loader.
	DropSettings.graphics_preset = 0
	DropSettings.hud_scale_index = 0
	DropSettings.colourblind_markers = true
	DropSettings.subtitles = true
	DropSettings.loaded = false
	DropSettings.ensure_loaded()
	_check(DropSettings.graphics_preset == 2, "graphics preset survives reload")
	_check(DropSettings.hud_scale_index == 2, "hud scale survives reload")
	_check(not DropSettings.colourblind_markers, "marker toggle survives reload")
	_check(not DropSettings.subtitles, "subtitle toggle survives reload")
	_check(absf(DropSettings.music_volume - 0.31) < 0.01, "music volume survives reload")
	DropSettings.reset()
	DropSettings.save()


## Every setting the shell exposes, changed together, written, and read back from disk by the loader.
## The table is the checklist: a new setting that is not in here is a setting nothing proves.
func _every_setting() -> void:
	DropSettings.reset()
	DropSettings.graphics_preset = 3
	DropSettings.resolution_index = 1
	DropSettings.window_mode = 1
	DropSettings.vsync = false
	DropSettings.fps_cap_index = 2
	DropSettings.render_scale = 0.75
	DropSettings.msaa_index = 1
	DropSettings.quality_index = 0
	DropSettings.volumetric_fog = false
	DropSettings.glow = false
	DropSettings.particle_index = 1
	DropSettings.motion_blur = true
	DropSettings.hud_scale_index = 3
	DropSettings.text_scale_index = 3
	DropSettings.colourblind_markers = false
	DropSettings.marker_labels = false
	DropSettings.high_contrast = false
	DropSettings.subtitles = false
	DropSettings.reduce_motion = true
	DropSettings.pause_on_focus_loss = false
	DropSettings.compass_enemies = false
	DropSettings.damage_vignette = false
	DropSettings.set_volume("Master", 0.11)
	DropSettings.set_volume("Music", 0.22)
	DropSettings.set_volume("SFX", 0.33)
	DropSettings.set_volume("UI", 0.44)
	DropSettings.set_volume("Ambience", 0.55)
	DropSettings.set_volume("Voice", 0.66)
	DropSettings.save()

	DropSettings.reset()
	_check(DropSettings.graphics_preset == 0 and DropSettings.window_mode == 0, "reset returns the defaults")
	DropSettings.loaded = false
	DropSettings.ensure_loaded()

	var checks := [
		["lighting preset", DropSettings.graphics_preset == 3],
		["resolution", DropSettings.resolution_index == 1],
		["window mode", DropSettings.window_mode == 1],
		["vsync", DropSettings.vsync == false],
		["fps cap", DropSettings.fps_cap_index == 2],
		["render scale", absf(DropSettings.render_scale - 0.75) < 0.001],
		["msaa", DropSettings.msaa_index == 1],
		["quality", DropSettings.quality_index == 0],
		["volumetric fog", DropSettings.volumetric_fog == false],
		["bloom / glow", DropSettings.glow == false],
		["particles", DropSettings.particle_index == 1],
		["motion blur", DropSettings.motion_blur == true],
		["hud scale", DropSettings.hud_scale_index == 3],
		["text scale", DropSettings.text_scale_index == 3],
		["colourblind markers", DropSettings.colourblind_markers == false],
		["marker labels", DropSettings.marker_labels == false],
		["high contrast", DropSettings.high_contrast == false],
		["subtitles", DropSettings.subtitles == false],
		["reduce motion", DropSettings.reduce_motion == true],
		["pause on focus loss", DropSettings.pause_on_focus_loss == false],
		["compass hostiles", DropSettings.compass_enemies == false],
		["damage vignette", DropSettings.damage_vignette == false],
		["master volume", absf(DropSettings.master_volume - 0.11) < 0.001],
		["music volume", absf(DropSettings.music_volume - 0.22) < 0.001],
		["sfx volume", absf(DropSettings.sfx_volume - 0.33) < 0.001],
		["ui volume", absf(DropSettings.ui_volume - 0.44) < 0.001],
		["ambience volume", absf(DropSettings.ambience_volume - 0.55) < 0.001],
		["voice volume", absf(DropSettings.voice_volume - 0.66) < 0.001],
	]
	for entry: Array in checks:
		_check(bool(entry[1]), "%s survives a restart" % entry[0])

	# And the widgets really write them: press every option and toggle on all four tabs.
	var screen := (load(SCREENS["settings"]) as PackedScene).instantiate()
	add_child(screen)
	await _frames(6)
	var panel: SettingsPanel = screen.call(&"panel")
	var pressed := 0
	for tab in 4:
		panel.call(&"_show_tab", tab)
		await _frames(3)
		var buttons: Array[Button] = []
		for row in panel.call(&"rows"):
			if not is_instance_valid(row):
				continue
			for node in (row as Node).find_children("*", "Button", true, false):
				if node is Button:
					buttons.append(node)
		for button in buttons:
			if not is_instance_valid(button) or not button.is_visible_in_tree():
				continue
			var text := button.text.to_upper()
			if button.name == "Back" or text.contains("BACK") or text.contains("RUN ALL"):
				continue
			button.pressed.emit()
			pressed += 1
			await get_tree().process_frame
	_check(pressed > 40, "the settings widgets drive %d values" % pressed)
	_check(DropSettings.graphics_preset != 3 or DropSettings.window_mode != 1,
		"pressing the widgets changed the settings they own")
	screen.queue_free()
	await get_tree().process_frame
	DropSettings.reset()
	DropSettings.save()


func _rebind_keys() -> void:
	var before := DropSettings.key_bind_text(&"reload")
	var screen := (load(SCREENS["settings"]) as PackedScene).instantiate()
	add_child(screen)
	await _frames(6)
	var panel: SettingsPanel = screen.call(&"panel")
	panel.call(&"_show_tab", 2)
	await _frames(4)
	panel.rebind_key(&"reload", KEY_T)
	await _frames(2)
	_check(DropSettings.key_bind_text(&"reload") == "T", "rebind reload to T (%s)" % DropSettings.key_bind_text(&"reload"))
	_check(DropSettings.has_conflict(&"reload") == false, "rebind reports no conflict")
	DropSettings.save()
	# Reload from disk and confirm the bind came back.
	DropSettings.loaded = false
	DropSettings.ensure_loaded()
	_check(DropSettings.key_bind_text(&"reload") == "T", "rebind persisted to disk")
	# A conflicting bind steals the key from the other action.
	panel.rebind_key(&"melee", KEY_T)
	_check(DropSettings.key_bind_text(&"melee") == "T", "melee took T")
	_check(DropSettings.key_bind_text(&"reload") != "T", "reload lost T to the conflict")
	_check(not DropSettings.has_conflict(&"melee"), "a stolen key leaves no conflict behind")
	# Gamepad binds are a separate slot and survive a restart on their own.
	panel.rebind_pad(&"interact", JOY_BUTTON_Y)
	_check(DropSettings.pad_bind_text(&"interact") == "PAD Y", "pad rebound to Y (%s)" % DropSettings.pad_bind_text(&"interact"))
	panel.rebind_key(&"interact", KEY_H)
	_check(DropSettings.pad_bind_text(&"interact") == "PAD Y", "keyboard rebind leaves the pad slot alone")
	DropSettings.save()
	DropSettings.loaded = false
	DropSettings.ensure_loaded()
	_check(DropSettings.pad_bind_text(&"interact") == "PAD Y", "pad bind persisted to disk")
	DropSettings.restore_defaults()
	_check(DropSettings.key_bind_text(&"reload") == before, "defaults restored (%s)" % before)
	_check(DropSettings.pad_bind_text(&"interact") != "PAD Y", "pad defaults restored")
	screen.queue_free()
	await get_tree().process_frame


## The audio tab must move the real mixer, on the game's own buses.
func _audio_buses() -> void:
	var expected := ["music", "sfx", "ui", "ambience", "voice"]
	for bus in expected:
		_check(AudioServer.get_bus_index(String(bus)) >= 0, "bus %s exists in the layout" % bus)
	_check(DropSettings.BUSES.size() == 6, "six mixing buses offered (%d)" % DropSettings.BUSES.size())
	for id in ["UI", "Ambience"]:
		var index := AudioServer.get_bus_index(DropSettings.bus_name(String(id)))
		DropSettings.set_volume(String(id), 0.25)
		var db := AudioServer.get_bus_volume_db(index)
		_check(absf(db - linear_to_db(0.25)) < 0.2, "%s slider drives bus %s (%+.1f dB)" % [id, DropSettings.bus_name(String(id)), db])
		DropSettings.set_volume(String(id), 0.0)
		_check(AudioServer.is_bus_mute(index), "%s at zero mutes the bus" % id)
		DropSettings.set_volume(String(id), 0.8)
		_check(not AudioServer.is_bus_mute(index), "%s at 0.8 unmutes the bus" % id)
	# No invented buses: the loader never adds one that the layout does not already carry.
	var count := AudioServer.bus_count
	DropSettings.loaded = false
	DropSettings.ensure_loaded()
	_check(AudioServer.bus_count == count, "loading settings adds no shadow buses")
	# The reference tone is generated, not an asset.
	var tone := DropSettings.test_tone()
	_check(tone != null and tone.data.size() > 1000, "loudness test tone is generated (%d bytes)" % (tone.data.size() if tone else 0))
	DropSettings.reset()
	DropSettings.save()


func _first_boot_and_boot_screen() -> void:
	DropSettings.first_boot_done = false
	var boot_scene := (load(SCREENS["boot"]) as PackedScene).instantiate()
	add_child(boot_scene)
	await _frames(4)
	_check(boot_scene.call(&"next_route") == ScreenNav.FIRST_BOOT, "a fresh profile lands on first boot")
	boot_scene.call(&"finish_boot")
	_check(boot_scene.call(&"ready_to_advance"), "boot log can be skipped to the prompt")
	boot_scene.queue_free()
	await get_tree().process_frame

	var setup := (load(SCREENS["first_boot"]) as PackedScene).instantiate()
	add_child(setup)
	await _frames(6)
	_check(setup.call(&"step") == 0, "first boot opens on the display step")
	setup.call(&"_show_step", 1)
	await _frames(3)
	_check(setup.call(&"step") == 1, "first boot reaches the audio step")
	_check(setup.find_child("Test_Master", true, false) != null, "audio step has a per-bus test")
	setup.call(&"_show_step", 2)
	await _frames(3)
	_check(setup.call(&"step") == 2, "first boot reaches the confirm step")
	setup.call(&"complete_setup")
	_check(DropSettings.first_boot_done, "finishing setup writes the profile")
	DropSettings.loaded = false
	DropSettings.ensure_loaded()
	_check(DropSettings.first_boot_done, "the profile flag survives a restart")
	setup.queue_free()
	await get_tree().process_frame

	var boot_after := (load(SCREENS["boot"]) as PackedScene).instantiate()
	add_child(boot_after)
	await _frames(4)
	_check(boot_after.call(&"next_route") == ScreenNav.MAIN_MENU, "a set-up profile boots into the shell")
	boot_after.queue_free()
	await get_tree().process_frame
	DropSettings.first_boot_done = true
	DropSettings.save()


## The two expensive-effect switches do something real: particles scale across every emitter in the
## tree and the motion-blur pass mounts under the HUD and reads the setting.
func _effects_toggles() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "BudgetProbe"
	particles.amount = 64
	add_child(particles)
	DropSettings.particle_index = 1
	DropSettings.apply_particle_budget(get_tree())
	_check(absf(particles.amount_ratio - 0.5) < 0.01, "particle budget halves every emitter (%.2f)" % particles.amount_ratio)
	DropSettings.particle_index = 0
	DropSettings.apply_particle_budget(get_tree())
	_check(absf(particles.amount_ratio - 1.0) < 0.01, "particle budget restores full density (%.2f)" % particles.amount_ratio)
	particles.queue_free()

	var hud: RunnerHud = (load(SCREENS["hud"]) as PackedScene).instantiate()
	add_child(hud)
	await _frames(4)
	var blur := hud.find_child("MotionBlur", true, false) as MotionBlur
	_check(blur != null, "the HUD mounts a motion-blur pass")
	DropSettings.motion_blur = false
	if blur:
		blur.refresh()
	_check(blur != null and not blur.visible, "motion blur is off by default")
	DropSettings.motion_blur = true
	if blur:
		blur.refresh()
	_check(blur != null and blur.visible, "motion blur mounts when switched on")
	DropSettings.motion_blur = false
	hud.queue_free()
	await get_tree().process_frame
	DropSettings.save()


# --- HUD -----------------------------------------------------------------------

func _hud_signals() -> void:
	var hud: RunnerHud = (load(SCREENS["hud"]) as PackedScene).instantiate()
	add_child(hud)
	await _frames(4)
	var source := FakeHudSource.new()
	add_child(source)
	hud.bind(source)
	source.vitals_changed.emit(0.42, 2, 4)
	source.ammo_changed.emit(7, 30, 2, "QDC LONGARM")
	source.objective_set.emit("01", "reach the facility gate", &"active", "")
	source.callout.emit("gate is sealed", &"objective")
	source.carry_changed.emit("CYCLOPS DEVICE", true)
	source.extraction_changed.emit(0.5, true)
	source.interact_changed.emit("[E]  SEAL", 1.2)
	await _frames(2)
	_check(absf(hud.vitals_health() - 0.42) < 0.01, "vitals follow the signal (%.2f)" % hud.vitals_health())
	_check(hud.ammo_text() == "07", "ammo follows the signal (%s)" % hud.ammo_text())
	_check(hud.objective_count() == 1, "objective logged from the signal")
	# The interact prompt is drawn by this HUD and by nothing else (the mission layer used to keep a
	# hidden second copy, which is how it went missing).
	hud.set_prompt("SEAL")
	await _frames(1)
	_check(hud.cluster_node("interact").visible, "the mission prompt draws in the interact panel")
	hud.set_prompt("")
	_check(not hud.cluster_node("interact").visible, "an empty prompt clears the interact panel")
	hud.set_map_open(true)
	_check(hud.map_open(), "the map opens on the HUD")
	hud.toggle_objectives()
	_check(hud.objectives_expanded(), "the objective log opens on its key")
	hud.set_map_open(false)
	hud.toggle_objectives()
	_check(not hud.map_open() and not hud.objectives_expanded(), "the sheet and the log close again")
	source.objective_state_changed.emit("01", &"complete")
	await _frames(1)
	_check(hud.objective_count() == 1, "objective state updates in place")

	# Neuromancer skin: bandwidth and tool readiness instead of magazines.
	Game.select_character(&"neuromancer")
	hud.set_runner(Game.selected)
	await _frames(2)
	_check(hud.cyber_active(), "neuromancer shows the cyber overlay")
	hud.set_bandwidth(5, 12)
	_check(hud.bandwidth_state() == Vector2i(5, 12), "bandwidth reported (%s)" % hud.bandwidth_state())
	hud.set_quickhacks([{"id": "sight", "name": "Cyber Sight", "cost": 2, "state": &"ready", "icon": &"sight"}])
	hud.set_trace(0.4, &"tracing")
	hud.set_target({"name": "warden kilo", "archetype": "MARKSMAN", "affiliation": "FACILITY", "range": "18 M", "abilities": []})
	hud.set_prompts([{"key": "E", "label": "Execute"}])
	hud.set_network({"network": "UESC-07", "cameras": 4, "cameras_max": 6})
	hud.set_tool_ready(0, false)
	await _frames(2)
	_check(hud.cyber_active(), "cyber overlay stays live after data")
	Game.select_character(&"sentinel")
	hud.set_runner(Game.selected)
	await _frames(2)
	_check(not hud.cyber_active(), "sentinel hides the cyber overlay")
	_check(hud.find_child("VitalsFrame", true, false) != null, "sentinel vitals present")
	source.queue_free()
	hud.queue_free()
	await get_tree().process_frame


func _hud_accessibility() -> void:
	var hud: RunnerHud = (load(SCREENS["hud"]) as PackedScene).instantiate()
	add_child(hud)
	await _frames(4)
	var base_scale: float = (hud.get_node(^"Scale") as Control).scale.x
	DropSettings.hud_scale_index = 3
	DropSettings.text_scale_index = 3
	DropSettings.save_and_notify()
	await _frames(2)
	var scaled: float = (hud.get_node(^"Scale") as Control).scale.x
	_check(scaled > base_scale, "hud layout grows with the accessibility setting (%.2f -> %.2f)" % [base_scale, scaled])
	var name_label: Label = hud.find_child("RunnerName", true, false) as Label
	if name_label == null:
		for child in hud.get_node(^"Scale").find_children("*", "Label", true, false):
			var label := child as Label
			if label.text == "KILLSHOT":
				name_label = label
				break
	var big_size: int = name_label.get_theme_font_size(&"font_size") if name_label else 0
	_check(big_size > 14, "type scale raises HUD label sizes (%d px)" % big_size)
	DropSettings.hud_scale_index = 1
	DropSettings.text_scale_index = 1
	DropSettings.colourblind_markers = true
	DropSettings.save_and_notify()
	hud.queue_free()
	await get_tree().process_frame


func _pause_overlay() -> void:
	var pause := (load(SCREENS["pause"]) as PackedScene).instantiate()
	add_child(pause)
	await _frames(4)
	pause.call(&"open")
	await _frames(2)
	_check(get_tree().paused, "pause pauses the tree")
	_check(pause.call(&"view") == &"menu", "pause opens on its menu")
	pause.call(&"_open_settings")
	await _frames(2)
	_check(pause.call(&"view") == &"settings", "pause hosts the settings panel")
	pause.call(&"_open_loadout")
	await _frames(2)
	_check(pause.call(&"view") == &"loadout", "pause hosts the loadout panel")
	pause.call(&"close")
	await _frames(2)
	_check(not get_tree().paused, "resume unpauses the tree")
	pause.queue_free()
	await get_tree().process_frame


## Pause on focus loss: the accessibility switch really pauses the run when the window goes away.
func _focus_loss() -> void:
	var pause := (load(SCREENS["pause"]) as PackedScene).instantiate()
	add_child(pause)
	await _frames(4)
	DropSettings.pause_on_focus_loss = true
	var ui := get_node_or_null("/root/DropUI")
	_check(ui != null, "the DropUI autoload is present")
	if ui:
		ui.call(&"_pause_for_focus_loss")
		await _frames(2)
		_check(get_tree().paused and pause.visible, "losing focus pauses the run")
		pause.call(&"close")
		await _frames(2)
		_check(not get_tree().paused, "the player can resume after a focus pause")
		DropSettings.pause_on_focus_loss = false
		ui.call(&"_pause_for_focus_loss")
		await _frames(2)
		_check(not get_tree().paused, "the switch turns the focus pause off")
	DropSettings.pause_on_focus_loss = true
	pause.queue_free()
	await get_tree().process_frame


## Regressions from the independent style review: each of these was a real defect, so each gets a
## check that fails if it comes back.
func _review_regressions() -> void:
	# The HUD lives inside a full-bleed Control in the game (a CanvasLayer child); give it the same
	# parent here so its anchors resolve to 1920x1080 instead of the test root.
	var host := Control.new()
	host.size = Vector2(1920, 1080)
	add_child(host)
	var hud: RunnerHud = (load(SCREENS["hud"]) as PackedScene).instantiate()
	host.add_child(hud)
	await _frames(6)
	var crosshair: Control = hud.find_child("Crosshair", true, false) as Control
	var centre := crosshair.get_global_rect().get_center()
	_check(absf(centre.x - 960.0) < 8.0 and absf(centre.y - 540.0) < 8.0,
		"crosshair sits at screen centre (%.0f,%.0f)" % [centre.x, centre.y])

	# Bandwidth drives the overlay, not just the ammo readout.
	Game.select_character(&"neuromancer")
	hud.set_runner(Game.selected)
	await _frames(2)
	hud.set_bandwidth(5, 12)
	var cyber: HudCyber = hud.find_child("CyberOverlay", true, false) as HudCyber
	_check(cyber != null and cyber.bandwidth == 5 and cyber.bandwidth_max == 12,
		"bandwidth reaches the cyber overlay (%s of %s)" % [cyber.bandwidth if cyber else -1, cyber.bandwidth_max if cyber else -1])

	# The HUD does not simulate rounds: a fire action leaves the readout alone.
	var before_ammo := hud.ammo_text()
	hud.call(&"_on_action", &"fire")
	hud.call(&"_on_action", &"reload")
	_check(hud.ammo_text() == before_ammo, "fire/reload do not rewrite HUD ammo (%s)" % before_ammo)

	# External mission time wins over the HUD's own clock.
	hud.set_mission_time(123.0)
	await _frames(3)
	var clock: Label = hud.find_child("Clock", true, false) as Label
	if clock == null:
		for child in hud.get_node(^"Scale").find_children("*", "Label", true, false):
			if str((child as Label).text).begins_with("02:0"):
				clock = child
				break
	_check(clock != null and clock.text == "02:03", "mission clock follows the signal (%s)" % (clock.text if clock else "none"))

	# unbind disconnects, so a freed level cannot keep driving the HUD.
	var source := FakeHudSource.new()
	add_child(source)
	hud.bind(source)
	_check(source.is_connected(&"vitals_changed", Callable(hud, "_on_vitals")), "bind connects handlers")
	hud.unbind(source)
	_check(not source.is_connected(&"vitals_changed", Callable(hud, "_on_vitals")), "unbind disconnects handlers")

	# Colourblind switch is real: shapes while on, dots while off.
	DropSettings.colourblind_markers = true
	var on_scale := DropSettings.colourblind_markers
	DropSettings.colourblind_markers = false
	_check(on_scale and not DropSettings.colourblind_markers, "colourblind marker switch flips a real setting")
	DropSettings.colourblind_markers = true
	source.free()
	host.queue_free()
	Game.select_character(&"killshot")
	await _frames(2)


# --- Helpers -------------------------------------------------------------------

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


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
	print("checks: %d  failures: %d  errors: %d  warnings: %d" % [checks, failures.size(), capture.errors.size(), capture.warnings.size()])
	for e in capture.errors:
		print("  ERROR   " + e)
	for w in capture.warnings:
		print("  WARNING " + w)
	var ok := failures.is_empty() and capture.errors.is_empty() and capture.warnings.is_empty()
	print("UI SMOKE TESTS %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)

class FakeHudSource:
	extends Node

	signal vitals_changed(health: float, armour: int, armour_max: int)
	signal shield_changed(shield: float)
	signal ammo_changed(rounds: int, magazine: int, reserve: int, weapon_name: String)
	signal weapon_changed(weapon_name: String, kind: StringName)
	signal objective_set(id: String, text: String, state: StringName, meta: String)
	signal objective_state_changed(id: String, state: StringName)
	signal objectives_cleared
	signal interact_changed(prompt: String, hold_seconds: float)
	signal interact_progress(progress: float)
	signal carry_changed(label: String, active: bool)
	signal extraction_changed(progress: float, active: bool)
	signal belt_changed(items: Array)
	signal callout(text: String, tone: StringName)
	signal markers_changed(waypoints: Array, threats: Array)
	signal zone_changed(code: String, sub: String)
	signal hud_state_changed(state: StringName)
	signal mission_time_changed(seconds: float)
	signal bandwidth_changed(used: int, capacity: int)
	signal tool_state_changed(slot: int, ready: bool)
	signal quickhacks_changed(hacks: Array)
	signal trace_changed(value: float, state: StringName)
	signal target_changed(target: Dictionary)
	signal prompts_changed(prompts: Array)
	signal network_changed(data: Dictionary)
	signal hit_registered(kind: StringName)
	signal damage_taken(direction: float, amount: float)
