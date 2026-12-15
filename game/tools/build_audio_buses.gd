## Builds the mixer: `res://audio/default_bus_layout.tres` (run with `tools/run_tool.sh build_audio_buses`).
##
## Bus names, static volumes and sends come from `audio/audio_manifest.json`, which the Python
## build writes from `scripts/audio/spec.py` — so the mixer cannot drift from the catalogue. The
## effects and the reverb buses live here, because they are routing decisions, not asset data.
##
##   Master        limiter at -1 dBTP; everything lands here
##   music  ────── bed and combat layer, cross-faded by MusicDirector
##   sfx    ────── 3D one-shots; sends to a reverb bus that the zone system switches
##     sfx_occluded_1..3  low-pass steps for sound behind walls
##     sfx_room / sfx_hall  reverb returns (wet only; the dry path is the sfx bus itself)
##   ui     ────── 2D menu and HUD audio
##   ambience ──── beds and world one-shots, with its own room return
##   voice  ────── reserved for dialogue and radio
extends RefCounted

const MANIFEST_PATH := "res://audio/audio_manifest.json"
const LAYOUT_PATH := "res://audio/default_bus_layout.tres"


func run() -> int:
	var manifest := _manifest()
	var buses: Dictionary = manifest.get("buses", {})
	if buses.is_empty():
		push_error("build_audio_buses: no buses in %s" % MANIFEST_PATH)
		return 1

	while AudioServer.bus_count > 1:
		AudioServer.remove_bus(AudioServer.bus_count - 1)
	# a rebuild must not stack a second limiter onto Master
	for index in AudioServer.bus_count:
		for effect in range(AudioServer.get_bus_effect_count(index) - 1, -1, -1):
			AudioServer.remove_bus_effect(index, effect)

	var ordered: Array[String] = ["Master"]
	for name: String in buses.keys():
		if name != "Master":
			ordered.append(name)

	for index in ordered.size():
		var bus_name := ordered[index]
		if index > 0:
			AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
		var spec: Dictionary = buses[bus_name]
		AudioServer.set_bus_volume_db(index, float(spec.get("volume_db", 0.0)))
		var send: String = str(spec.get("send", "Master"))
		if send.is_empty():
			send = "Master"
		AudioServer.set_bus_send(index, send)
		print("bus %d %-16s -> %-8s %+.1f dB" % [index, bus_name, send,
			AudioServer.get_bus_volume_db(index)])

	_add_effects(ordered)
	AudioServer.set_bus_mute(0, false)

	var layout := AudioServer.generate_bus_layout()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://audio"))
	var err := ResourceSaver.save(layout, LAYOUT_PATH)
	if err != OK:
		push_error("build_audio_buses: save failed (%d)" % err)
		return 1
	print("wrote %s (%d buses)" % [LAYOUT_PATH, AudioServer.bus_count])
	return 0


func _manifest() -> Dictionary:
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		push_error("build_audio_buses: cannot open %s" % MANIFEST_PATH)
		return {}
	var data: Variant = JSON.parse_string(file.get_as_text())
	return data if data is Dictionary else {}


func _index_of(bus_name: String) -> int:
	return AudioServer.get_bus_index(bus_name)


func _add_effects(ordered: Array[String]) -> void:
	for name in ordered:
		match name:
			"Master":
				var limiter := AudioEffectLimiter.new()
				limiter.ceiling_db = -1.0
				limiter.threshold_db = -3.0
				limiter.soft_clip_db = 2.0
				limiter.soft_clip_ratio = 4.0
				AudioServer.add_bus_effect(_index_of(name), limiter)
			"music":
				var glue := AudioEffectCompressor.new()
				glue.threshold = -14.0
				glue.ratio = 1.8
				glue.attack_us = 12000.0
				glue.release_ms = 240.0
				AudioServer.add_bus_effect(_index_of(name), glue)
			"sfx":
				var punch := AudioEffectCompressor.new()
				punch.threshold = -16.0
				punch.ratio = 2.2
				punch.attack_us = 6000.0
				punch.release_ms = 160.0
				AudioServer.add_bus_effect(_index_of(name), punch)
				# the room lives in-line on the bus (dry stays at 1.0) so entering a room never
				# costs the dry signal; the zone system only turns the wet up
				var sfx_room := AudioEffectReverb.new()
				sfx_room.dry = 1.0
				sfx_room.wet = 0.0
				sfx_room.room_size = 0.45
				sfx_room.damping = 0.55
				sfx_room.predelay_msec = 22.0
				sfx_room.spread = 0.8
				sfx_room.hipass = 0.12
				AudioServer.add_bus_effect(_index_of(name), sfx_room)
			"ambience":
				var air := AudioEffectReverb.new()
				air.dry = 1.0
				air.wet = 0.0
				air.room_size = 0.5
				air.damping = 0.6
				air.predelay_msec = 30.0
				air.spread = 0.9
				AudioServer.add_bus_effect(_index_of(name), air)
			"ui":
				var ui_glue := AudioEffectCompressor.new()
				ui_glue.threshold = -18.0
				ui_glue.ratio = 2.0
				ui_glue.attack_us = 4000.0
				ui_glue.release_ms = 200.0
				AudioServer.add_bus_effect(_index_of(name), ui_glue)
			"voice":
				var voice_comp := AudioEffectCompressor.new()
				voice_comp.threshold = -18.0
				voice_comp.ratio = 3.0
				voice_comp.attack_us = 4000.0
				voice_comp.release_ms = 180.0
				AudioServer.add_bus_effect(_index_of(name), voice_comp)
			"sfx_occluded_1":
				AudioServer.add_bus_effect(_index_of(name), _lowpass(2600.0))
			"sfx_occluded_2":
				AudioServer.add_bus_effect(_index_of(name), _lowpass(950.0))
			"sfx_occluded_3":
				AudioServer.add_bus_effect(_index_of(name), _lowpass(380.0))


func _lowpass(cutoff: float) -> AudioEffectLowPassFilter:
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = cutoff
	filter.resonance = 0.6
	return filter


func _reverb(room: float, damping: float, predelay: float, wet: float) -> AudioEffectReverb:
	var reverb := AudioEffectReverb.new()
	reverb.room_size = room
	reverb.damping = damping
	reverb.predelay_msec = predelay * 1000.0
	reverb.wet = wet
	reverb.dry = 0.0
	reverb.spread = 0.8
	reverb.hipass = 0.15
	return reverb
