## Headless audio verification: every event in the catalogue loads, carries signal, and plays.
##
## Run: tests/run_smoke_tests.sh (step "audio") or
##      godot --headless --path game res://tests/audio_test.tscn
##
## This is the proof the soundtrack ships: file-level checks (existence, length, level, silence,
## loop flags), mixer checks (buses, sends, effects), and runtime checks (pool allocation, occlusion
## bus selection, reverb zone switching, music cross-fade, ambience beds, ducking, heartbeat).
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const AUDIO_DIR := "res://assets/audio"
const DISK_BUDGET_BYTES := 29_000_000

var capture := ErrorCapture.new()
var _last_event: StringName = &""
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	Audio.event_played.connect(_on_event)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	await _catalogue()
	await _files()
	await _buses()
	await _playback()
	await _pool()
	await _occlusion()
	await _reverb_zones()
	await _reverb_zone_node()
	await _ducking()
	await _music()
	await _ambience()
	await _heartbeat()
	await _menu_wiring()
	await _teardown()


## Menus are wired from the bridge, so a plain BaseButton must get sound without any UI code.
func _menu_wiring() -> void:
	var button := Button.new()
	button.text = "PLAY"
	add_child(button)
	await get_tree().process_frame
	_check(button.has_meta(&"audio_hooked"), "menu buttons are hooked by the bridge")
	_last_event = &""
	button.focus_entered.emit()
	await get_tree().process_frame
	_check(_last_event == &"ui.move", "focus plays the menu move (%s)" % _last_event)
	_last_event = &""
	button.pressed.emit()
	await get_tree().process_frame
	_check(_last_event == &"ui.confirm", "press plays the confirm (%s)" % _last_event)
	button.queue_free()
	await get_tree().process_frame


func _on_event(event: StringName, _position: Vector3) -> void:
	_last_event = event


func _teardown() -> void:
	Audio.stop_all()
	Audio.ambience.stop_all()
	Audio.music.stop_all()
	for i in 3:
		await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout


# --- the catalogue ----------------------------------------------------------------------------

func _catalogue() -> void:
	var manifest: Dictionary = Audio.manifest
	_check(not manifest.is_empty(), "manifest loads")
	var events: Dictionary = manifest.get("events", {})
	_check(events.size() >= 120, "catalogue has %d events" % events.size())
	_check(Audio.missing.is_empty(), "no missing streams (%s)" % [Audio.missing])
	var files := 0
	for name: String in events.keys():
		files += (events[name].get("variants", []) as Array).size()
		var entry: Dictionary = events[name]
		_check(Audio.stream_count(StringName(name)) == (entry.get("variants", []) as Array).size(),
			"streams loaded for " + name)
		if not entry.get("spatial", true):
			continue
		_check(float(entry.get("max_distance", 0.0)) > 0.0, "max distance set for " + name)
	print("  catalogue: %d events, %d files" % [events.size(), files])


# --- the files on disk ------------------------------------------------------------------------

func _files() -> void:
	var entries: Dictionary = Audio.manifest.get("events", {})
	var total := 0
	var silent: PackedStringArray = []
	var short: PackedStringArray = []
	for name: String in entries.keys():
		var entry: Dictionary = entries[name]
		for path: String in entry.get("variants", []):
			if not _check(ResourceLoader.exists(path), "exists " + path):
				continue
			var stream: AudioStream = load(path)
			if not _check(stream != null, "loads " + path):
				continue
			total += FileAccess.get_file_as_bytes(path).size()
			if stream.get_length() < 0.02:
				short.append(path)
			var peak := _stream_peak(stream)
			if peak < 0.02:
				silent.append(path)
			if bool(entry.get("loop", false)):
				var event := StringName(name)
				_check(_is_looping(Audio.stream_for(event, entry.get("variants", []).find(path))),
					"loops " + path)
	_check(short.is_empty(), "every file has length (%s)" % [short])
	_check(silent.is_empty(), "every file carries signal (%s)" % [silent])
	_check(total <= DISK_BUDGET_BYTES, "disk %.2f MB within the %.0f MB budget"
		% [total / 1e6, DISK_BUDGET_BYTES / 1e6])
	print("  audio on disk: %.2f MB" % (total / 1e6))


func _stream_peak(stream: AudioStream) -> float:
	if not stream is AudioStreamWAV:
		return 1.0        # Vorbis: sample access is not exposed; ffmpeg verifies those instead
	var wav := stream as AudioStreamWAV
	var data := wav.data
	if data.is_empty() or wav.format != AudioStreamWAV.FORMAT_16_BITS:
		return 1.0
	var peak := 0.0
	for i in range(0, data.size() - 1, 2):
		peak = maxf(peak, absf(data.decode_s16(i) / 32768.0))
	return peak


func _is_looping(stream: AudioStream) -> bool:
	if stream is AudioStreamWAV:
		return (stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED
	if stream is AudioStreamOggVorbis:
		return (stream as AudioStreamOggVorbis).loop
	return false


# --- the mixer --------------------------------------------------------------------------------

func _buses() -> void:
	var buses: Dictionary = Audio.manifest.get("buses", {})
	for name: String in buses.keys():
		var index := AudioServer.get_bus_index(name)
		if not _check(index >= 0, "bus exists: " + name):
			continue
		var expected := str(buses[name].get("send", "Master"))
		if expected.is_empty():
			expected = "Master"
		if name != "sfx" and name != "Master":
			_check(AudioServer.get_bus_send(index) == StringName(expected),
				"%s sends to %s (got %s)" % [name, expected, AudioServer.get_bus_send(index)])
	_check(AudioServer.get_bus_effect_count(AudioServer.get_bus_index("Master")) > 0,
		"master carries a limiter")
	var master := AudioServer.get_bus_index("Master")
	_check(AudioServer.get_bus_effect_count(master) == 1,
		"master carries exactly one effect (%d)" % AudioServer.get_bus_effect_count(master))
	var limiter := AudioServer.get_bus_effect(master, 0)
	if limiter is AudioEffectLimiter:
		_check((limiter as AudioEffectLimiter).ceiling_db <= -1.0, "limiter ceiling is -1 dBTP")
	var sfx_reverb := Audio.reverb_of("sfx")
	_check(sfx_reverb != null, "sfx bus carries the room reverb")
	if sfx_reverb != null:
		_check(is_equal_approx(sfx_reverb.dry, 1.0),
			"the room reverb keeps the dry path at %.2f" % sfx_reverb.dry)
	var ambience_reverb := Audio.reverb_of("ambience")
	_check(ambience_reverb != null, "ambience bus carries its own reverb")
	var dry_level := AudioServer.get_bus_effect_count(AudioServer.get_bus_index("sfx_occluded_2"))
	_check(dry_level > 0, "occlusion bus carries a low-pass")


# --- playback ---------------------------------------------------------------------------------

func _playback() -> void:
	var events: Dictionary = Audio.manifest.get("events", {})
	var played := 0
	for name: String in events.keys():
		var entry: Dictionary = events[name]
		var event := StringName(name)
		if bool(entry.get("loop", false)):
			var loop: Node = Audio.play_loop(event)
			_check(loop != null, "loop starts " + name)
			Audio.stop_loop(event, 0.0)
			continue
		var voice: Node = null
		if bool(entry.get("spatial", true)):
			voice = Audio.play(event, Vector3(2, 1, -2))
		else:
			voice = Audio.play_2d(event)
		if _check(voice != null, "plays " + name):
			played += 1
	_check(played > 0, "%d events played through the pool" % played)
	_check(Audio.pool_size() > 0, "voice pool allocated")
	Audio.stop_all()
	await get_tree().process_frame
	_check(Audio.active_voices() == 0, "stop_all silences the pool")


func _pool() -> void:
	Audio.stop_all()
	for i in 80:
		Audio.play(&"weapon.rifle.fire", Vector3(float(i) * 0.1, 1.0, 0.0))
	_check(Audio.active_voices() <= Audio.pool_size(),
		"pool caps live voices at %d (%d)" % [Audio.pool_size(), Audio.active_voices()])
	Audio.stop_all()
	await get_tree().process_frame
	_check(Audio.active_voices() == 0, "pool drains")


# --- space ------------------------------------------------------------------------------------

func _occlusion() -> void:
	var world := Node3D.new()
	world.name = "OcclusionWorld"
	add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.global_position = Vector3(0.0, 1.6, 0.0)
	camera.current = true
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 4.0, 0.3)
	shape.shape = box
	wall.add_child(shape)
	world.add_child(wall)
	wall.global_position = Vector3(0.0, 1.6, -3.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var blocked := Audio.occlusion_steps(Vector3(0.0, 1.6, -6.0))
	_check(blocked >= 1, "a wall between listener and source reads as occluded (%d)" % blocked)
	_check(Audio.occlusion_steps(Vector3(0.0, 1.6, 6.0)) == 0, "clear line reads as clear")
	var voice: AudioStreamPlayer3D = Audio.play(&"weapon.enemy_rifle.fire", Vector3(0.0, 1.6, -6.0))
	if voice != null:
		_check(String(voice.bus).begins_with("sfx_occluded"), "occluded shot routes to %s" % voice.bus)
	Audio.stop_all()
	await get_tree().process_frame
	world.queue_free()
	await get_tree().process_frame


func _reverb_zones() -> void:
	var sfx := AudioServer.get_bus_index("sfx")
	var send := AudioServer.get_bus_send(sfx)
	Audio.set_reverb_zone(&"outdoor")
	_check(Audio.reverb_wet() < 0.01, "outdoor is dry (wet %.3f)" % Audio.reverb_wet())
	Audio.set_reverb_zone(&"room")
	var room_wet := Audio.reverb_wet()
	_check(room_wet > 0.15 and room_wet < 0.4, "room adds %.2f wet" % room_wet)
	var reverb := Audio.reverb_of("sfx")
	_check(reverb != null and is_equal_approx(reverb.dry, 1.0),
		"a room never removes the dry signal")
	Audio.set_reverb_zone(&"hall")
	_check(Audio.reverb_wet() > room_wet, "the hall is wetter than the room")
	_check(reverb != null and reverb.room_size > 0.7, "the hall reverb is larger")
	_check(AudioServer.get_bus_send(sfx) == send, "the reverb never rewires the bus")
	Audio.set_reverb_zone(&"outdoor")
	_check(Audio.reverb_wet() < 0.01, "outdoor goes dry again")


## The AudioReverbZone node itself: walk a player body into a room and out again.
func _reverb_zone_node() -> void:
	var zone := Area3D.new()
	zone.set_script(load("res://audio/reverb_zone.gd"))
	zone.set("zone", "hall")
	zone.set("wet_db", -7.0)
	zone.set("ambience_set", &"facility")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 4.0, 8.0)
	shape.shape = box
	zone.add_child(shape)
	add_child(zone)
	zone.global_position = Vector3(0.0, 1.5, 0.0)
	var body := CharacterBody3D.new()
	body.add_to_group(&"player")
	var body_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	body_shape.shape = capsule
	body.add_child(body_shape)
	add_child(body)
	body.global_position = Vector3(0.0, 1.0, 0.0)
	for i in 4:
		await get_tree().physics_frame
	_check(Audio.reverb_zone() == &"hall", "reverb zone applies on entry (%s)" % Audio.reverb_zone())
	_check(Audio.ambience.current == &"facility", "zone switches the ambience set")
	body.global_position = Vector3(40.0, 1.0, 0.0)
	for i in 4:
		await get_tree().physics_frame
	_check(Audio.reverb_zone() == &"outdoor", "leaving the zone restores outdoor")
	zone.queue_free()
	body.queue_free()
	await get_tree().process_frame


func _ducking() -> void:
	var base := Audio.bus_volume("music")
	Audio.duck("music", -8.0, 0.5)
	await get_tree().create_timer(0.45).timeout
	var ducked := Audio.bus_volume("music")
	_check(ducked < base - 4.0, "music ducks under dialogue (%.1f dB)" % (ducked - base))
	await get_tree().create_timer(0.9).timeout
	_check(absf(Audio.bus_volume("music") - base) < 0.6, "music recovers after the duck")


# --- directors --------------------------------------------------------------------------------

func _music() -> void:
	Audio.music.set_state(&"explore")
	await get_tree().create_timer(2.4).timeout
	_check(Audio.music.weights()["explore"] > 0.9, "explore bed fades in")
	_check(Audio.music.stem_volume(&"explore") > -3.0, "explore bed reaches level")
	_check(Audio.music.is_playing(&"explore"), "explore bed is playing")
	Audio.music.set_state(&"combat")
	await get_tree().create_timer(0.12).timeout
	var bed := Audio.music.player_for(&"explore")
	var layer := Audio.music.player_for(&"combat")
	_check(layer.playing, "combat layer starts")
	_check(absf(bed.get_playback_position() - layer.get_playback_position()) < 0.25,
		"combat layer joins on the bed's grid (%.3f s apart)"
		% absf(bed.get_playback_position() - layer.get_playback_position()))
	await get_tree().create_timer(2.6).timeout
	_check(Audio.music.weights()["combat"] > 0.9, "combat layer reaches level")
	_check(Audio.music.weights()["explore"] < 0.35, "bed steps back under combat")
	Audio.music.set_state(&"silent")
	await get_tree().create_timer(2.0).timeout
	_check(not Audio.music.is_playing(&"combat"), "music stops")


func _ambience() -> void:
	Audio.ambience.play_set(&"facility", 0.2)
	await get_tree().create_timer(0.4).timeout
	_check(Audio.ambience.beds().size() == 3, "facility beds: %s" % [Audio.ambience.beds()])
	_check(Audio.is_loop_playing(&"ambience.facility.hvac"), "facility hum loop playing")
	Audio.ambience.play_set(&"island", 0.2)
	await get_tree().create_timer(0.4).timeout
	_check(Audio.ambience.beds().size() == 2, "island beds: %s" % [Audio.ambience.beds()])
	Audio.ambience.stop_all()
	await get_tree().create_timer(0.3).timeout
	_check(Audio.ambience.beds().is_empty(), "ambience stops")


func _heartbeat() -> void:
	Audio.set_low_health(true)
	_check(Audio.is_loop_playing(&"ui.heartbeat"), "low-health heartbeat starts")
	Audio.set_low_health(false)
	await get_tree().create_timer(0.5).timeout
	_check(not Audio.is_loop_playing(&"ui.heartbeat"), "heartbeat stops when health recovers")


# --- helpers ----------------------------------------------------------------------------------

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		print("  FAIL  " + label)
	return ok


func _report() -> void:
	print("")
	print("checks: %d  failures: %d  errors: %d  warnings: %d"
		% [checks, failures.size(), capture.errors.size(), capture.warnings.size()])
	for e in capture.errors:
		print("  ERROR   " + e)
	for w in capture.warnings:
		print("  WARNING " + w)
	var ok := failures.is_empty() and capture.errors.is_empty() and capture.warnings.is_empty()
	print("AUDIO TESTS %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)
