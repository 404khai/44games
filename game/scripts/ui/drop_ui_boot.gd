## Autoload that loads the persisted settings before the first scene runs, so rebinds, audio buses and
## the runner pick are already in place on boot (scripts/ui/drop_settings.gd).
extends Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DropSettings.ensure_loaded()
	DropSettings.apply_graphics()
	# The persisted runner pick is applied by the shell (main menu), not globally: levels and the
	# shared test suites must spawn whatever Game is set to without a user settings file changing
	# their behaviour.
