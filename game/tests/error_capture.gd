## Logger that records every engine/script error and warning raised while tests run.
extends Logger

var _mutex := Mutex.new()
var errors: PackedStringArray = []
var warnings: PackedStringArray = []


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	var text := "%s (%s:%d in %s)" % [rationale if rationale != "" else code, file, line, function]
	_mutex.lock()
	if error_type == ERROR_TYPE_WARNING:
		warnings.append(text)
	else:
		errors.append(text)
	_mutex.unlock()


func _log_message(_message: String, _error: bool) -> void:
	pass


func snapshot() -> Vector2i:
	_mutex.lock()
	var counts := Vector2i(errors.size(), warnings.size())
	_mutex.unlock()
	return counts
