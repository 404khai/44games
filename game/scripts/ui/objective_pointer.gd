## Frame-edge indicator for the active objective: the acid chevron at the edge of the screen that
## says which way to turn when the waypoint is behind you or out of frame.
##
## The rule the landing is held to is "the objective is on screen, or it is indicated at the frame
## edge" — a player who comes out of the sky into the dark has to be able to see both the ground
## under them and the way forward. The 3D marker does the first job when it is in frame; this does
## the second when it is not, in the HUD's own language: a 2 px acid chevron on the 40 px margin,
## the objective's caption and its range in mono microtext, no panel and no fill.
##
## It reads the mission markers straight out of the `objective_marker` group, so it never disagrees
## with what the world is drawing: no marker visible, nothing on the HUD.
class_name ObjectivePointer
extends Control

const ACID := Color("C8FF1E")
const STEEL := Color("8E9499")
const MARGIN := 40.0
const ARM := 15.0
const TEXT_GAP := 12.0

## True on the frames where the objective is off screen and the chevron is standing in for it.
var indicating := false
## The marker being pointed at, for a test or a debug panel.
var target: Node3D

var _range := 0.0
var _caption := ""
var _anchor := Vector2.ZERO
var _direction := Vector2.UP


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	target = _active_marker()
	if camera == null or target == null:
		if indicating:
			indicating = false
			queue_redraw()
		return
	var point := target.global_position + Vector3.UP * _label_height()
	var view := get_viewport_rect().size
	var behind := camera.is_position_behind(point)
	var screen := camera.unproject_position(point)
	var inside := not behind and Rect2(Vector2.ZERO, view).has_point(screen)
	# In frame but behind the compound wall is still "cannot see it": a marker on the far side of a
	# 4.3 m fence is no more readable than one behind the runner, so the chevron takes over.
	if inside and _occluded(camera, point):
		inside = false
	if inside:
		if indicating:
			indicating = false
			queue_redraw()
		return
	# Direction on screen: away from the centre for an off-frame target, and flipped for one behind
	# the camera (unprojection mirrors those, so the raw vector would point the wrong way).
	var centre := view * 0.5
	_direction = (screen - centre) if not behind else (centre - screen)
	if _direction.length_squared() < 1.0:
		_direction = Vector2.DOWN
	_direction = _direction.normalized()
	var inset := Rect2(Vector2(MARGIN, MARGIN), view - Vector2(MARGIN, MARGIN) * 2.0)
	_anchor = _edge_point(inset, centre, _direction)
	_range = camera.global_position.distance_to(target.global_position)
	_caption = String(target.get("caption") if target.get("caption") != null else "OBJECTIVE")
	indicating = true
	queue_redraw()


## Is there geometry between the camera and the marker? One ray against the world layer, which is
## the same cheap test the interact sensor uses.
func _occluded(camera: Camera3D, point: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var world := get_viewport().world_3d
	if world == null:
		return false
	var space := world.direct_space_state
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, point, 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return not space.intersect_ray(query).is_empty()


## Where the ray from the frame centre along `direction` leaves the inset rectangle.
func _edge_point(box: Rect2, centre: Vector2, direction: Vector2) -> Vector2:
	var half := box.size * 0.5
	var scale := INF
	if absf(direction.x) > 0.0001:
		scale = minf(scale, half.x / absf(direction.x))
	if absf(direction.y) > 0.0001:
		scale = minf(scale, half.y / absf(direction.y))
	return centre + direction * scale


func _draw() -> void:
	if not indicating:
		return
	var font := DropUi.FONT_MONO
	var size_px := DropUi.fs(12)
	var side := Vector2(-_direction.y, _direction.x)
	# The chevron is the marker: two 2 px acid strokes opening back toward the frame centre. It is
	# the whole indicator — no panel, no dot, no halo (§6.2).
	var tip := _anchor
	draw_line(tip, tip - _direction * ARM + side * ARM * 0.85, ACID, 2.0)
	draw_line(tip, tip - _direction * ARM - side * ARM * 0.85, ACID, 2.0)
	# The caption is microtext, and microtext is steel; only the marker itself is acid (§5.1).
	var text := "%s  %d M" % [_caption.to_upper(), int(round(_range))]
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var origin := tip - _direction * (ARM + TEXT_GAP) - side * width * 0.5
	origin.y += size_px * 0.35
	# Keep the label inside the frame on a left or right edge: the chevron may sit on the margin,
	# the type may not run off it.
	var view := get_viewport_rect().size
	origin.x = clampf(origin.x, MARGIN, view.x - MARGIN - width)
	origin.y = clampf(origin.y, MARGIN + size_px, view.y - MARGIN)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(STEEL, 0.9))


func _label_height() -> float:
	return 1.2


## The mission's live marker: markers put themselves in `objective_marker` and switch themselves off
## when their objective is locked, done or held, so visibility is the whole test.
func _active_marker() -> Node3D:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var best: Node3D = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group(&"objective_marker"):
		var marker := node as Node3D
		if marker == null or not marker.is_visible_in_tree():
			continue
		var distance := marker.global_position.distance_to(camera.global_position) if camera else 0.0
		if distance < best_distance:
			best = marker
			best_distance = distance
	return best
