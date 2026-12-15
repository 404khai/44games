## HUD layout suite: the whole sheet, at every supported resolution and UI scale, measured rather
## than eyeballed. It asserts that
##
##   * every cluster lands inside the frame,
##   * no two clusters intersect (the review that found a CONFIRM prompt over a preview frame is the
##     reason this is a test and not a screenshot),
##   * the objectives panel stays a compact panel until it is opened,
##   * the UI scale really drives the sheet, and
##   * the nodes the HUD places are exactly the rects the table reserved.
##
## Run: godot --headless --path game res://tests/hud_layout_test.tscn
extends Node

const HUD_SCENE := "res://scenes/ui/hud.tscn"
## The two resolutions the brief names. Every other 16:9 size falls between them.
const RESOLUTIONS: Array[Vector2] = [Vector2(1920, 1080), Vector2(1280, 720)]

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	DropSettings.ensure_loaded()
	_table_checks()
	_objective_panel_checks()
	await _node_checks()
	_report()


# --- the table -------------------------------------------------------------------

func _table_checks() -> void:
	for resolution in RESOLUTIONS:
		for index in DropSettings.HUD_SCALES.size():
			var factor := HudLayout.effective_scale(resolution, DropSettings.HUD_SCALES[index])
			var canvas := resolution / factor
			for expanded in [false, true]:
				for cyber in [false, true]:
					var label := "%dx%d %s %s%s" % [int(resolution.x), int(resolution.y),
							DropSettings.HUD_SCALE_NAMES[index], "open" if expanded else "log",
							" cyber" if cyber else ""]
					var layout := HudLayout.build(canvas, {
						"cyber": cyber, "expanded": expanded, "objectives": 6,
						"zone_width": 452.0,
					})
					_assert_inside(layout, canvas, label)
					_assert_disjoint(layout, label)


func _assert_inside(layout: HudLayout, canvas: Vector2, label: String) -> void:
	for entry in layout.rects():
		var rect: Rect2 = entry.rect
		var ok := rect.position.x >= -0.5 and rect.position.y >= -0.5 \
				and rect.end.x <= canvas.x + 0.5 and rect.end.y <= canvas.y + 0.5
		_check(ok, "%s: %s inside the frame %s" % [label, entry.id, str(rect)])


## The open log is a deliberate overlay over the rest of the sheet (the map has the same licence), so
## it is checked for being inside the frame and left out of the pairwise pass. The compact panel —
## what the player sees while playing — is always in it.
func _assert_disjoint(layout: HudLayout, label: String) -> void:
	var entries := layout.rects()
	for i in entries.size():
		if entries[i].id == "objectives" and layout.objectives.size.y > 130.0:
			continue
		for j in range(i + 1, entries.size()):
			if entries[j].id == "objectives" and layout.objectives.size.y > 130.0:
				continue
			var a: Rect2 = entries[i].rect
			var b: Rect2 = entries[j].rect
			if a.intersects(b):
				_check(false, "%s: %s %s overlaps %s %s" % [label, entries[i].id, str(a),
						entries[j].id, str(b)])
				continue
			_check(true, "%s: %s clear of %s" % [label, entries[i].id, entries[j].id])


## The defect the player reported: the log hung five right-aligned rows down the frame. Compact is
## one row and a count, whatever the mission's length.
func _objective_panel_checks() -> void:
	var compact_max := 0.0
	for count in range(1, 10):
		compact_max = maxf(compact_max, HudObjectives.height_for(count, false))
	_check(compact_max <= 120.0, "the compact log stays under 120 px for any mission (%0.0f)"
			% compact_max)
	_check(HudObjectives.height_for(6, true) > HudObjectives.height_for(6, false) + 40.0,
			"the open log is the tall one")
	var panel := HudObjectives.new()
	panel.width = 356.0
	panel.set_objectives([
		{"id": "01", "text": "reach the facility gate", "state": &"complete", "meta": ""},
		{"id": "02", "text": "take down the id carrier", "state": &"active", "meta": "24M"},
		{"id": "03", "text": "recover the cyclops device", "state": &"locked", "meta": ""},
	])
	_check(panel.current_id() == "02", "the panel leads with the objective the runner is on")
	_check(panel.pending_count() == 2, "the count behind the key is the pending ones")
	_check(panel.preferred_height() == HudObjectives.height_for(3, false),
			"the panel asks for exactly the height it draws")
	panel.free()


# --- the real HUD ---------------------------------------------------------------

func _node_checks() -> void:
	var packed: PackedScene = load(HUD_SCENE)
	for resolution in RESOLUTIONS:
		for index in [0, 2, 4]:
			DropSettings.hud_scale_index = index
			var factor := HudLayout.effective_scale(resolution, DropSettings.HUD_SCALES[index])
			var hud := packed.instantiate() as RunnerHud
			add_child(hud)
			hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
			hud.size = resolution
			hud.apply_scale()
			hud.set_objectives([
				{"id": "01", "text": "reach the facility gate", "state": &"complete", "meta": ""},
				{"id": "02", "text": "take down the id carrier", "state": &"active", "meta": "24M"},
				{"id": "03", "text": "recover the cyclops device", "state": &"active", "meta": ""},
			])
			hud.skip_intro()
			await get_tree().process_frame
			var label := "%dx%d %s" % [int(resolution.x), int(resolution.y),
					DropSettings.HUD_SCALE_NAMES[index]]
			var canvas := resolution / factor
			var scale_node := hud.get_node(^"Scale") as Control
			_check(is_equal_approx(scale_node.scale.x, factor),
					"%s: the UI scale setting drives the sheet (%0.2f)" % [label, scale_node.scale.x])
			_check(scale_node.size.is_equal_approx(canvas),
					"%s: the sheet's canvas is the frame over the scale" % label)
			for entry in hud.layout_rects():
				var node := hud.cluster_node(String(entry.id))
				if node == null or not node.visible:
					continue
				var placed := node.get_rect()
				var planned: Rect2 = entry.rect
				_check(_within(planned, placed),
						"%s: %s is placed inside its rect (%s in %s)" % [label, entry.id,
								str(placed.size), str(planned.size)])
				_check(placed.position.distance_to(planned.position) < 1.0,
						"%s: %s sits where the table puts it" % [label, entry.id])
			# The scale has to mean something on screen: MAXIMUM draws a bigger state panel than
			# MINIMAL at the same resolution.
			var state_width := (hud.cluster_node("state") as Control).size.x * factor
			if index == 0:
				_breakpoint = state_width
			elif index == 4:
				_check(state_width > _breakpoint + 20.0,
						"%s: MAXIMUM draws a larger sheet than MINIMAL (%0.0f > %0.0f px)"
						% [label, state_width, _breakpoint])
			hud.queue_free()
			await get_tree().process_frame
	DropSettings.hud_scale_index = 2


var _breakpoint := 0.0


# --- harness --------------------------------------------------------------------

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("  FAIL  " + label)


## Bounds with a 1 px tolerance: a cluster placed exactly on its rect's edges is placed correctly.
func _within(outer: Rect2, inner: Rect2) -> bool:
	return inner.position.x >= outer.position.x - 1.0 and inner.position.y >= outer.position.y - 1.0 \
			and inner.end.x <= outer.end.x + 1.0 and inner.end.y <= outer.end.y + 1.0


func _report() -> void:
	print("")
	print("checks: %d  failures: %d" % [checks, failures.size()])
	print("HUD LAYOUT %s" % ("PASSED" if failures.is_empty() else "FAILED"))
	get_tree().quit(0 if failures.is_empty() else 1)
