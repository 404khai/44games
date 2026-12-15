## The loop's end-to-end suite: menu -> character select -> briefing -> cinematic -> campaign level
## -> mission -> extraction -> results, then a second run, a checkpoint and a death. The driving
## lives in tests/flow_driver.gd on a node outside the current scene, so it survives every scene
## change the loop makes. Fails (exit 1) on any error, warning or failed check.
## Run: godot --headless --path game res://tests/flow_test.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const Driver := preload("res://tests/flow_driver.gd")

var capture := ErrorCapture.new()
var driver: Node


func _ready() -> void:
	OS.add_logger(capture)
	# The loop plays real scene changes, so this node and its driver must not be the current scene
	# (change_scene_to_file frees that). Both stay as plain children of the tree root.
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	driver = Node.new()
	driver.name = "FlowDriver"
	driver.set_script(Driver)
	driver.finished_ok.connect(_report.bind(true))
	driver.finished_failed.connect(_report.bind(false))
	get_tree().root.add_child.call_deferred(driver)


func _report(driver_ok: bool) -> void:
	var check_count: int = int(driver.get(&"checks"))
	var failures: PackedStringArray = driver.get(&"failures")
	print("")
	print("checks: %d  failures: %d  errors: %d  warnings: %d" % [check_count, failures.size(),
			capture.errors.size(), capture.warnings.size()])
	for e in capture.errors:
		print("  ERROR   " + e)
	for w in capture.warnings:
		print("  WARNING " + w)
	var ok := driver_ok and failures.is_empty() and capture.errors.is_empty() \
			and capture.warnings.is_empty()
	print("FLOW TESTS %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)
