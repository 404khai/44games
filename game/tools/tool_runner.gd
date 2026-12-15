## Runs one bootstrap tool from tools/ with the project's autoloads available.
## Usage: godot --headless --path game res://tools/tool_runner.tscn -- <tool_name>
extends Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("tool_runner: pass a tool name, e.g. -- build_graybox")
		get_tree().quit(2)
		return
	var script: GDScript = load("res://tools/%s.gd" % args[0])
	var tool: RefCounted = script.new()
	var code: int = tool.call(&"run")
	get_tree().quit(code)
