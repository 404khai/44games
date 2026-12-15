## Autoload "DropUI". Loads the persisted settings before the first scene runs, so rebinds, audio
## buses, display mode and the runner pick are already in place on boot (scripts/ui/drop_settings.gd),
## applies the display and effect settings to the running window, and owns the accessibility rule that
## the game pauses itself when the window loses focus.
extends Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DropSettings.ensure_loaded()
	# apply_display covers the window, the frame cap, the render scale, MSAA and the particle budget.
	DropSettings.apply_display()
	# The persisted runner pick is applied by the shell (main menu), not globally: levels and the
	# shared test suites must spawn whatever Game is set to without a user settings file changing
	# their behaviour.


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_pause_for_focus_loss()


## Pause-on-focus-loss: if the player is in a mission and the window goes away, the run pauses with
## the pause overlay open, so nothing happens while they are not looking.
func _pause_for_focus_loss() -> void:
	if not DropSettings.loaded or not DropSettings.pause_on_focus_loss:
		return
	var tree := get_tree()
	if tree == null or tree.paused:
		return
	for node in tree.get_nodes_in_group(&"pause_overlay"):
		if node.visible:
			return
		if node.has_method(&"open"):
			node.call(&"open")
			return
