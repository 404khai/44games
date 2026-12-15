## Autoload "Game": the selected runner, the opening sequence and the scene flow between them.
##
## The loop is one path: main menu -> character select -> briefing -> intro cinematic -> campaign
## level -> mission -> results -> main menu. The level is entered either from the cinematic's
## handoff (`enter_level`, which drops the runner at the level's own drop zone) or directly from the
## briefing, and the debug entry in `demo_requested` boots straight into it.
extends Node

const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const CHARACTER_SELECT := "res://scenes/ui/character_select.tscn"
const BRIEFING := "res://scenes/ui/mission_briefing.tscn"
const RESULTS := "res://scenes/ui/mission_results.tscn"
const INTRO_SCENE := "res://scenes/cinematic/intro_cinematic.tscn"
const CAMPAIGN := "res://scenes/levels/campaign.tscn"
## The graybox range stays available for development; it is not part of the loop.
const FIRST_LEVEL := "res://scenes/levels/graybox.tscn"

var characters: Array[CharacterDefinition] = [
	preload("res://characters/killshot.tres"),
	preload("res://characters/sentinel.tres"),
	preload("res://characters/neuromancer.tres"),
]
var selected: CharacterDefinition = characters[0]
## True once something in this session has chosen a runner (the shell, the character select, a test
## driver). The main menu only restores the persisted pick while nothing has chosen yet, so returning
## to the shell never overwrites a pick made since boot.
var runner_chosen := false

## How far the opening sequence has run (IntroCinematic.Beat: 0 intake, 1 pan, 2 drop, 3 landed),
## so a quit mid-sequence resumes at the beat it stopped on instead of replaying from the bay.
var intro_progress := 0
## Where the drop put the runner down. The level that follows spawns the player here.
var spawn_transform := Transform3D.IDENTITY
var spawn_set := false
## Set by the cinematic's handoff: the campaign level spawns at its own drop zone, because the
## cinematic's island and the level are different worlds and only the level owns the mission.
var spawn_at_drop := false
## Demo/debug entry parsed from the command line (see `cli_help`). Empty in a normal session.
var cli: Dictionary = {}


func _ready() -> void:
	cli = _parse_cli()
	if cli.has("runner"):
		select_character(StringName(cli["runner"]))


## True when the session asked to boot straight into the level (CLI demo mode).
func demo_requested() -> bool:
	return cli.has("demo") or cli.has("level")


## Set by a restart so the next level build re-enters at the saved continue point.
var resume_checkpoint := false


func take_resume_checkpoint() -> bool:
	var value := resume_checkpoint
	resume_checkpoint = false
	return value


## Boots the level with no menu and no cinematic, as the runner the command line asked for.
func launch_demo() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	spawn_at_drop = true
	_change_scene(CAMPAIGN)


func select_character(id: StringName) -> void:
	for definition in characters:
		if definition.id == id:
			selected = definition
			runner_chosen = true
			return
	push_warning("Unknown character id: %s" % id)


## A new drop: the opening sequence plays from the top and the last run's staging is cleared.
func play() -> void:
	reset_intro()
	ScreenNav.last_result = {}
	get_tree().paused = false
	_change_scene(INTRO_SCENE)


## Briefing's "begin deployment": the cinematic plays unless the session skipped it.
func play_from_briefing() -> void:
	if cli.has("skip_intro"):
		enter_level()
		return
	play()


## The cinematic hands off: the level takes the runner from here, at its own drop zone.
func enter_level() -> void:
	# The cinematic's spawn survives the handoff: the level stands the runner up exactly where they
	# landed, not on a generic anchor.
	spawn_at_drop = true
	intro_progress = 4
	_change_scene(CAMPAIGN)


func set_spawn(transform: Transform3D) -> void:
	spawn_transform = transform
	spawn_set = true


## Consumes the drop handoff so a level entered twice (restart, reload) does not reuse it.
func take_drop_spawn() -> bool:
	var drop := spawn_at_drop
	spawn_at_drop = false
	return drop


func reset_intro() -> void:
	intro_progress = 0
	spawn_set = false
	spawn_at_drop = false


func open_character_select() -> void:
	_change_scene(CHARACTER_SELECT)


func open_main_menu() -> void:
	_change_scene(MAIN_MENU)


func _change_scene(path: String) -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(path)


# --- Debug entry ----------------------------------------------------------------

## Flags, after `--` on the command line:
##   demo=1              land in the campaign level, skipping the menu and the cinematic
##   runner=<id>         killshot | sentinel | neuromancer
##   area=<id>           drop | entry | l0 | sector_b | boiler | extraction
##   objective=<id>      pull that objective (and its dependencies) live on load
##   checkpoint=1        restore the saved checkpoint instead of the drop zone
func _parse_cli() -> Dictionary:
	var out: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		var text := String(arg).trim_prefix("--")
		var split := text.split("=", true, 1)
		var key := split[0].to_lower()
		var value := split[1] if split.size() > 1 else "1"
		out[key] = value
	return out


func cli_value(key: String, fallback := "") -> String:
	return String(cli.get(key, fallback))


func cli_flag(key: String) -> bool:
	return cli.has(key) and String(cli[key]) != "0"
