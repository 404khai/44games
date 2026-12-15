## Combat feedback in the Marathon graphic language (docs/style-guide.md §6): four-tick hit markers,
## red damage-direction arcs around the crosshair, a mono kill confirmation, squad callouts and the
## takedown / chip prompt. No RPG damage numbers: every cue is diegetic UI.
class_name CombatFeedback
extends Control

const ACID := Color("#c8ff1e")
const RED := Color("#ff2a3d")
const AMBER := Color("#eddd5c")
const BONE := Color("#e6e8e3")
const STEEL := Color("#8e9499")
const VOID := Color("#0a0b0d")

const HIT_TIME := 0.12
const KILL_TIME := 1.8
const DAMAGE_TIME := 1.3
const CALLOUT_TIME := 3.2

var _hit_left := 0.0
var _hit_kill := false
var _hit_zone := 0
var _kill_left := 0.0
var _kill_text := ""
var _prompt := ""
var _damage := []
var _callouts := []
var _health_ratio := 1.0
var _health_flash := 0.0
var _font_display: Font
var _font_mono: Font


func _ready() -> void:
	add_to_group(&"combat_feedback")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font_display = load("res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf") as Font
	_font_mono = load("res://assets/ui/fonts/SpaceMono-Bold.ttf") as Font


func show_hit(zone: int, killed := false) -> void:
	_hit_left = HIT_TIME
	_hit_zone = zone
	_hit_kill = killed


func show_kill(label: String) -> void:
	_kill_text = label
	_kill_left = KILL_TIME


func show_damage_direction(world_direction: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	var angle := 0.0
	if camera:
		var basis := camera.global_transform.basis
		var flat := Vector3(world_direction.x, world_direction.y, world_direction.z).normalized()
		var x := flat.dot(basis.x)
		var y := flat.dot(basis.y)
		angle = atan2(y, x)
	_damage.append({&"angle": angle, &"left": DAMAGE_TIME})
	_health_flash = 0.35


func show_callout(text: String, color := BONE) -> void:
	_callouts.append({&"text": text, &"color": color, &"left": CALLOUT_TIME})
	if _callouts.size() > 4:
		_callouts.remove_at(0)


func set_prompt(text: String) -> void:
	_prompt = text


func show_health(ratio: float) -> void:
	_health_ratio = clampf(ratio, 0.0, 1.0)


func _process(delta: float) -> void:
	if _hit_left > 0.0:
		_hit_left -= delta
	if _kill_left > 0.0:
		_kill_left -= delta
	if _health_flash > 0.0:
		_health_flash = maxf(_health_flash - delta, 0.0)
	for entry in _damage:
		entry[&"left"] = float(entry[&"left"]) - delta
	_damage = _damage.filter(func(entry: Dictionary) -> bool: return float(entry[&"left"]) > 0.0)
	for entry in _callouts:
		entry[&"left"] = float(entry[&"left"]) - delta
	_callouts = _callouts.filter(func(entry: Dictionary) -> bool: return float(entry[&"left"]) > 0.0)
	queue_redraw()


func _draw() -> void:
	var centre := size * 0.5
	_draw_damage_arcs(centre)
	_draw_hit_marker(centre)
	_draw_kill_confirm(centre)
	_draw_prompt(centre)
	_draw_callouts()
	_draw_health_edge()


func _draw_hit_marker(centre: Vector2) -> void:
	if _hit_left <= 0.0:
		return
	var t := _hit_left / HIT_TIME
	var color := RED if _hit_kill else ACID
	var inner := 7.0 + (1.0 - t) * 4.0
	var outer := inner + 7.0 + (6.0 if _hit_kill else 0.0)
	for dir: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var a := centre + dir.normalized() * inner
		var b := centre + dir.normalized() * outer
		draw_line(a + Vector2(1, 1), b + Vector2(1, 1), Color(0, 0, 0, 0.6 * t), 2.0)
		draw_line(a, b, Color(color.r, color.g, color.b, t), 2.0)
	if _hit_zone == DamageInfo.Zone.HEAD and _hit_left > 0.0:
		var text := "HEAD"
		draw_string(_font_mono, centre + Vector2(-24, -26), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color(ACID.r, ACID.g, ACID.b, t))


func _draw_damage_arcs(centre: Vector2) -> void:
	for entry in _damage:
		var left: float = entry[&"left"]
		var t := clampf(left / DAMAGE_TIME, 0.0, 1.0)
		var angle: float = entry[&"angle"]
		var radius := 92.0
		var color := Color(RED.r, RED.g, RED.b, t * 0.9)
		for i in 3:
			var a := angle + (float(i) - 1.0) * 0.13
			var from := centre + Vector2(cos(a), sin(a)) * radius
			var to := centre + Vector2(cos(a), sin(a)) * (radius + 16.0)
			draw_line(from, to, color, 3.0)


func _draw_kill_confirm(centre: Vector2) -> void:
	if _kill_left <= 0.0:
		return
	var t := clampf(_kill_left / KILL_TIME, 0.0, 1.0)
	var alpha := minf(t * 3.0, 1.0)
	var text := "SHELL DOWN // %s" % _kill_text
	var width := 34.0 + text.length() * 9.0
	var rect := Rect2(centre + Vector2(-width * 0.5, 44.0), Vector2(width, 26.0))
	_draw_chamfer(rect, Color(VOID.r, VOID.g, VOID.b, 0.82 * alpha), Color(RED.r, RED.g, RED.b, alpha))
	draw_string(_font_mono, rect.position + Vector2(0, 18), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 13,
		Color(BONE.r, BONE.g, BONE.b, alpha))


func _draw_prompt(centre: Vector2) -> void:
	if _prompt == "":
		return
	var text := "[ F ]  %s" % _prompt
	var width := 40.0 + text.length() * 8.4
	var rect := Rect2(centre + Vector2(-width * 0.5, 150.0), Vector2(width, 30.0))
	_draw_chamfer(rect, Color(VOID.r, VOID.g, VOID.b, 0.86), Color(ACID.r, ACID.g, ACID.b, 0.95))
	draw_string(_font_mono, rect.position + Vector2(0, 20), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 14, ACID)


func _draw_callouts() -> void:
	var y := size.y - 150.0
	for entry in _callouts:
		var left: float = entry[&"left"]
		var alpha := minf(left / 0.6, 1.0)
		var color: Color = entry[&"color"]
		var text: String = entry[&"text"]
		draw_string(_font_mono, Vector2(size.x * 0.5 - 220.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, 440.0, 13,
			Color(0, 0, 0, 0.7 * alpha))
		draw_string(_font_mono, Vector2(size.x * 0.5 - 220.0, y - 1.0), text, HORIZONTAL_ALIGNMENT_CENTER, 440.0, 13,
			Color(color.r, color.g, color.b, alpha))
		y += 20.0


func _draw_health_edge() -> void:
	if _health_flash <= 0.0 and _health_ratio > 0.35:
		return
	var strength := maxf(_health_flash / 0.35, 0.0)
	if _health_ratio <= 0.35:
		strength = maxf(strength, (0.35 - _health_ratio) / 0.35)
	if strength <= 0.0:
		return
	var color := Color(RED.r, RED.g, RED.b, strength * 0.55)
	var thickness := 26.0
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, thickness)), color)
	draw_rect(Rect2(Vector2(0, size.y - thickness), Vector2(size.x, thickness)), color)
	draw_rect(Rect2(Vector2.ZERO, Vector2(thickness, size.y)), color)
	draw_rect(Rect2(Vector2(size.x - thickness, 0), Vector2(thickness, size.y)), color)


func _draw_chamfer(rect: Rect2, fill: Color, border: Color) -> void:
	var cut := 6.0
	var points := PackedVector2Array([
		rect.position + Vector2(cut, 0),
		rect.position + Vector2(rect.size.x, 0),
		rect.position + Vector2(rect.size.x, rect.size.y - cut),
		rect.position + Vector2(rect.size.x - cut, rect.size.y),
		rect.position + Vector2(0, rect.size.y),
		rect.position + Vector2(0, cut),
	])
	draw_colored_polygon(points, fill)
	var outline := points
	outline.append(points[0])
	draw_polyline(outline, border, 1.0)
