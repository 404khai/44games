## The CCTV feed: a real render of the camera the runner took over, panned by mouse, with the
## feed's own furniture — timecode, camera id, signal bars, REC dot and scanlines — plus contact
## boxes over enemies the camera can actually see, and TAG to file them with the tablet.
class_name CCTVFeed
extends Control

signal closed
signal enemy_tagged(intel: Dictionary)

const FEED_SIZE := Vector2i(1280, 720)

var camera: SecurityCamera
var feed: SubViewport
var view_camera: Camera3D
var feed_rect: TextureRect
var overlay: ColorRect
var tagged_enemy: Node3D

var _labels: Dictionary = {}
var _contacts: Array[Dictionary] = []
var _t := 0.0
var _pan_drag := Vector2.ZERO


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build()


func _build() -> void:
	feed = SubViewport.new()
	feed.name = "FeedViewport"
	feed.size = FEED_SIZE
	feed.own_world_3d = false
	# Rendered only while a feed is open: the camera viewports are in the tree all level.
	feed.render_target_update_mode = SubViewport.UPDATE_DISABLED
	feed.transparent_bg = false
	feed.msaa_3d = Viewport.MSAA_4X
	add_child(feed)
	# The camera the feed renders from lives inside the viewport and mirrors the housing camera's
	# transform every frame, so panning the physical camera pans the feed.
	view_camera = Camera3D.new()
	view_camera.name = "FeedEye"
	view_camera.near = 0.05
	view_camera.far = 240.0
	view_camera.current = true
	feed.add_child(view_camera)

	feed_rect = TextureRect.new()
	feed_rect.name = "Feed"
	feed_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	feed_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	feed_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	feed_rect.texture = feed.get_texture()
	feed_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(feed_rect)

	overlay = ColorRect.new()
	overlay.name = "Scanlines"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SCANLINE_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	overlay.material = material
	add_child(overlay)

	# The feed's furniture starts below the game HUD's own top-left block.
	_labels["id"] = _label(Vector2(48, 118), 24, HackKit.BONE, "CCTV // FEED")
	_labels["rec"] = _label(Vector2(48, 148), 20, HackKit.SIGNAL_RED, "\u25cf REC")
	_labels["time"] = _label(Vector2(48, 172), 18, HackKit.STEEL, "00:00:00")
	_labels["signal"] = _label(Vector2(48, 196), 18, HackKit.CYAN, "LINK")
	_labels["contact"] = _label(Vector2(48, 222), 20, HackKit.MAGENTA, "")
	_labels["help"] = _label(Vector2(48, 900), 18, HackKit.STEEL,
			"MOUSE  PAN     WHEEL  ZOOM     E  TAG CONTACT     V  STOW DECK")


func _label(at: Vector2, size: int, colour: Color, text: String) -> Label:
	var label := Label.new()
	label.position = at
	label.text = text
	label.add_theme_font_override("font", load(HackKit.FONT_MONO))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_shadow_color", Color(HackKit.VOID, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


# --- open / close -------------------------------------------------------------------------------

func open(cam: SecurityCamera) -> bool:
	if cam == null or cam.feed_camera == null:
		return false
	camera = cam
	tagged_enemy = null
	feed.world_3d = cam.get_world_3d()
	cam.feed_camera.current = false
	cam.feed_camera.fov = cam.feed_fov
	view_camera.fov = cam.feed_fov
	_sync_camera()
	visible = true
	feed.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_labels["id"].text = "CCTV // %s  SECTOR %s" % [cam.cam_label, String(cam.sector)]
	_labels["signal"].text = "LINK \u2588\u2588\u2588\u2588  //  PAN LIMITS 220\u00b0  //  ZOOM 18-90\u00b0"
	_set_pointer_mode()
	return true


func close() -> void:
	if not visible:
		return
	visible = false
	feed.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if camera and is_instance_valid(camera) and camera.feed_camera:
		camera.feed_camera.current = false
		camera.feed_camera.position = Vector3(0, 0, -0.46)
		camera.feed_camera.rotation = Vector3.ZERO
	camera = null
	_contacts.clear()
	queue_redraw()
	closed.emit()


func is_open() -> bool:
	return visible


func _set_pointer_mode() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- per frame ----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if camera == null or not is_instance_valid(camera):
		close()
		return
	_sync_camera()
	_labels["rec"].modulate.a = 0.55 + 0.45 * absf(sin(_t * 2.2))
	_labels["time"].text = _timecode(camera)
	_contacts = spot()
	var tagged := ""
	if _contacts.size() > 0:
		tagged = "CONTACT  %s  //  %s" % [_contacts.size(), _contacts[0].intel.archetype]
	_labels["contact"].text = tagged
	queue_redraw()


## Mirror the physical camera into the feed viewport each frame.
func _sync_camera() -> void:
	if camera == null or not is_instance_valid(camera) or view_camera == null:
		return
	view_camera.global_transform = camera.feed_camera.global_transform
	view_camera.fov = camera.feed_camera.fov


func _timecode(cam: SecurityCamera) -> String:
	var total := int(Time.get_ticks_msec() / 1000.0)
	return "%02d:%02d:%02d  //  %s" % [total / 3600, (total / 60) % 60, total % 60, cam.cam_label]


## Pan and zoom, fed by the rig from mouse input.
func pan(relative: Vector2) -> void:
	if camera == null:
		return
	camera.pan(relative.x * 0.12, -relative.y * 0.12)


func zoom(steps: float) -> void:
	if camera:
		camera.zoom(steps * 4.0)


## Every enemy the feed camera can actually see: in frustum, in range, line of sight clear.
func spot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if camera == null or not is_instance_valid(camera) or view_camera == null:
		return out
	var cam := view_camera
	var world := cam.get_world_3d()
	if world == null:
		return out
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not node is Node3D or not QuickhackEffects.is_alive(node):
			continue
		var centre := QuickhackEffects.centre(node)
		if not cam.is_position_in_frustum(centre):
			continue
		if cam.global_position.distance_to(centre) > 45.0:
			continue
		var query := PhysicsRayQueryParameters3D.create(cam.global_position, centre, 1)
		if not world.direct_space_state.intersect_ray(query).is_empty():
			continue
		var intel := QuickhackEffects.intel(node)
		out.append({"enemy": node, "intel": intel, "screen": cam.unproject_position(centre),
				"head": cam.unproject_position(centre + Vector3.UP * 0.55),
				"feet": cam.unproject_position(centre - Vector3.UP * 1.2)})
	return out


## TAG the contact nearest the centre of the feed: the tablet keeps its intel.
func tag() -> bool:
	if _contacts.is_empty():
		return false
	var best: Dictionary = _contacts[0]
	var centre := Vector2(FEED_SIZE) * 0.5
	var best_distance := INF
	for contact in _contacts:
		var distance: float = (contact.screen as Vector2).distance_to(centre)
		if distance < best_distance:
			best_distance = distance
			best = contact
	tagged_enemy = best.enemy
	var intel: Dictionary = (best.intel as Dictionary).duplicate()
	intel["tagged_at"] = Time.get_ticks_msec()
	intel["source"] = "CCTV " + (camera.cam_label if camera else "")
	Hacknet.ensure().add_intel(intel)
	enemy_tagged.emit(intel)
	return true


func _draw() -> void:
	if not visible:
		return
	var rect_size := size
	var ink := HackKit.CYAN
	# Corner brackets, the feed's one piece of furniture that sells "camera".
	var arm := 42.0
	for corner in [Vector2(24, 24), Vector2(rect_size.x - 24, 24), Vector2(24, rect_size.y - 24),
			Vector2(rect_size.x - 24, rect_size.y - 24)]:
		var sx := 1.0 if corner.x < rect_size.x * 0.5 else -1.0
		var sy := 1.0 if corner.y < rect_size.y * 0.5 else -1.0
		draw_line(corner, corner + Vector2(arm * sx, 0), ink, 2.0)
		draw_line(corner, corner + Vector2(0, arm * sy), ink, 2.0)
	# Centre reticle.
	var centre := rect_size * 0.5
	draw_line(centre - Vector2(18, 0), centre - Vector2(6, 0), ink, 1.5)
	draw_line(centre + Vector2(6, 0), centre + Vector2(18, 0), ink, 1.5)
	draw_line(centre - Vector2(0, 18), centre - Vector2(0, 6), ink, 1.5)
	draw_line(centre + Vector2(0, 6), centre + Vector2(0, 18), ink, 1.5)
	# Contact boxes.
	for contact in _contacts:
		var head: Vector2 = contact.head
		var feet: Vector2 = contact.feet
		var box := Rect2(Vector2(head.x - 34, head.y - 8), Vector2(68, maxf(feet.y - head.y + 12, 20)))
		var is_tagged: bool = contact.enemy == tagged_enemy
		var colour: Color = HackKit.ACID if is_tagged else HackKit.MAGENTA
		draw_rect(box, colour, false, 1.5)
		draw_line(box.position, box.position + Vector2(12, 0), colour, 2.0)
		draw_line(box.position, box.position + Vector2(0, 12), colour, 2.0)
		var label := String(contact.intel.archetype)
		var font := get_theme_default_font()
		draw_string(font, box.position + Vector2(0, -8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, colour)


const SCANLINE_SHADER := """
shader_type canvas_item;
// Camera-feed furniture: soft scanlines, a vignette and a cold cast, so the feed never reads as
// the player's own eyes.
uniform float lines = 220.0;
uniform vec3 tint : source_color = vec3(0.86, 1.0, 1.06);
void fragment() {
	vec2 uv = UV;
	float scan = 0.94 + 0.06 * sin(uv.y * lines * 6.2831);
	float vignette = smoothstep(0.82, 0.28, distance(uv, vec2(0.5)));
	float roll = 1.0 - 0.05 * step(0.995, fract(uv.y * 2.0 - TIME * 0.15));
	COLOR = vec4(tint * scan * vignette * roll, 0.16);
}
"""
