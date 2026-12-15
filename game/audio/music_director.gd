## Music director: three stems on one grid, cross-faded, ducked, and stopped cleanly.
##
## `explore` and `combat` are the same 84 BPM, 16-bar grid (45.714 s each), so the combat layer can
## be faded in while the bed keeps playing and the two stay phase-locked. When the combat layer is
## started from rest it joins at the bed's playback position, so the pulses line up.
##
##   Audio.music.set_state(&"menu" | &"explore" | &"combat" | &"extraction" | &"silent")
##   Audio.music.set_layer_weight(&"combat", 0.6)      manual control, for a scripted moment
##   Audio.music.stinger(&"ui.mission_complete")       one-shot over the music bus
##   Audio.music.duck(-8.0, 0.6)                       under dialogue and cinematics
class_name MusicDirector
extends Node

const STEMS: Array[StringName] = [&"menu", &"explore", &"combat"]


class Stem:
	var player: AudioStreamPlayer
	var weight := 0.0
	var target := 0.0

	func _init(bus: StringName) -> void:
		player = AudioStreamPlayer.new()
		player.bus = bus
		player.volume_db = -80.0


var stems: Dictionary = {}
var state: StringName = &"silent"
var enabled := true

var _manager: Node
var _duck := 0.0
var _duck_target := 0.0
var _duck_until := 0.0


func _exit_tree() -> void:
	for stem_name: StringName in stems.keys():
		var stem: Stem = stems[stem_name]
		if is_instance_valid(stem.player):
			stem.player.stop()
			stem.player.stream = null
	stems.clear()


func shutdown() -> void:
	_exit_tree()


func setup(manager: Node) -> void:
	_manager = manager
	for stem_name in STEMS:
		var stem := Stem.new(&"music")
		stem.player.name = "Music_%s" % stem_name
		add_child(stem.player)
		stems[stem_name] = stem
	_load()


func _load() -> void:
	var music_manifest: Dictionary = _manager.manifest.get("music", {})
	for stem_name: StringName in stems.keys():
		var entry: Dictionary = music_manifest.get(String(stem_name), {})
		var path := str(entry.get("path", ""))
		if path.is_empty():
			continue
		var stream: AudioStream = load(path)
		if stream == null:
			push_warning("MusicDirector: cannot load %s" % path)
			continue
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		(stems[stem_name] as Stem).player.stream = stream


func player_for(stem_name: StringName) -> AudioStreamPlayer:
	var stem: Stem = stems.get(stem_name)
	return stem.player if stem != null else null


func is_playing(stem_name: StringName) -> bool:
	var stem: Stem = stems.get(stem_name)
	return stem != null and stem.player.playing


func set_state(next: StringName) -> void:
	state = next
	match next:
		&"menu":
			_set_targets({&"menu": 1.0, &"explore": 0.0, &"combat": 0.0})
		&"explore":
			_set_targets({&"menu": 0.0, &"explore": 1.0, &"combat": 0.0})
		&"combat":
			# keep the bed audible underneath so the transition reads as one piece, not a swap
			_set_targets({&"menu": 0.0, &"explore": 0.22, &"combat": 1.0})
			_sync_combat_to_bed()
		&"extraction":
			_set_targets({&"menu": 0.0, &"explore": 0.0, &"combat": 1.0})
		&"silent", &"":
			_set_targets({&"menu": 0.0, &"explore": 0.0, &"combat": 0.0})


func set_layer_weight(stem_name: StringName, weight: float) -> void:
	var stem: Stem = stems.get(stem_name)
	if stem == null:
		return
	stem.target = clampf(weight, 0.0, 1.0)


func _set_targets(weights: Dictionary) -> void:
	for stem_name: StringName in weights.keys():
		set_layer_weight(stem_name, float(weights[stem_name]))


func _sync_combat_to_bed() -> void:
	var bed: Stem = stems.get(&"explore")
	var combat: Stem = stems.get(&"combat")
	if bed == null or combat == null or combat.player.stream == null:
		return
	if bed.player.playing and not combat.player.playing:
		combat.player.play(bed.player.get_playback_position())
	elif not combat.player.playing:
		combat.player.play()


func stinger(event: StringName, options: Dictionary = {}) -> void:
	var merged := options.duplicate()
	merged["bus"] = "music"
	_manager.play_2d(event, merged)


func duck(db: float, seconds: float) -> void:
	_duck_target = db
	_duck_until = (Time.get_ticks_msec() / 1000.0) + seconds


func stop_all() -> void:
	for stem_name: StringName in stems.keys():
		var stem: Stem = stems[stem_name]
		stem.target = 0.0
		stem.weight = 0.0
		stem.player.stop()
		stem.player.volume_db = -80.0
	state = &"silent"


func _process(delta: float) -> void:
	if _duck_until > 0.0 and Time.get_ticks_msec() / 1000.0 >= _duck_until:
		_duck_target = 0.0
		_duck_until = 0.0
	_duck = lerpf(_duck, _duck_target, clampf(delta * 6.0, 0.0, 1.0))

	for stem_name: StringName in stems.keys():
		var stem: Stem = stems[stem_name]
		var speed := 0.55 if stem.target > stem.weight else 0.9
		if absf(stem.weight - stem.target) > 0.001:
			stem.weight = move_toward(stem.weight, stem.target, delta * speed)
		if stem.target > 0.0 and not stem.player.playing:
			if stem_name == &"combat":
				_sync_combat_to_bed()
			else:
				stem.player.play()
		if stem.weight > 0.001 and not stem.player.playing and stem.target > 0.0:
			stem.player.play()
		var level := 20.0 * log(maxf(stem.weight * (1.0 if enabled else 0.0), 0.0001)) / log(10.0)
		stem.player.volume_db = clampf(level + _duck, -80.0, 0.0)
		if stem.weight <= 0.001 and stem.target <= 0.0 and stem.player.playing:
			stem.player.stop()


func stem_volume(stem_name: StringName) -> float:
	var stem: Stem = stems.get(stem_name)
	return stem.player.volume_db if stem != null else -80.0


func weights() -> Dictionary:
	var out := {}
	for stem_name: StringName in stems.keys():
		out[String(stem_name)] = (stems[stem_name] as Stem).weight
	return out
