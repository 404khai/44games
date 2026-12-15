## The facility map: one system, two presentations. Neuromancer unfolds it on the tablet
## (`mode = &"tablet"`), the other two runners bring it up on the suit's visor (`mode = &"suit"`).
## Both draw the same plan, from the same data: `FacilityPlan` for the works, the live level for the
## gates, waypoints, extraction and amenities, and `MapReveal` for what has actually been seen.
##
## Nothing here reads the scene tree for geometry, so the map cannot invent a room: every polygon is
## an area from the plan, and the plan's rects are the layout constants the facility is built from
## (docs/facility-map.md).
class_name HudMap
extends Control

signal closed

## Plan-space grid drawn under the rooms, in metres.
const GRID_M := 8.0
## Vertically exaggerated? No: one scale for every deck, so a 16 m gallery is 16 m on every sheet.
const DECK_ROW := 30.0

var mode: StringName = &"suit"
var open := false:
	set(value):
		open = value
		if not open:
			closed.emit()
		queue_redraw()
## Facility origin in world space (`hooks["origin"]`): the plan is facility-local, the level is not.
var origin := Vector3.ZERO
var player_world := Vector3.ZERO
var player_yaw := 0.0
## [{position: Vector3, kind: StringName, label: String}] — objectives, the chip, the charge.
var waypoints: Array[Dictionary] = []
## [{id: StringName, position: Vector3, clearance: int, title: String}] — read off the live doors.
var gates: Array[Dictionary] = []
## [{id: StringName, position: Vector3, kind: StringName}] — medkits, shards, magazines.
var amenities: Array[Dictionary] = []
var extraction := Vector3(INF, INF, INF)
var deck_id: StringName = &"ground"
## Follows the runner's deck until he picks one by hand, so opening the map underground shows the
## deck he is standing on.
var auto_deck := true

var _open_t := 0.0
var _pulse := 0.0
var _flash := 0.0
var _panel := Rect2()
var _plan := Rect2()
var _directory := Rect2()
var _section := Rect2()
var _fit := 1.0
var _site := Rect2()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_site = FacilityPlan.site_bounds()
	_refresh_geometry()


func _process(delta: float) -> void:
	_pulse += delta
	_open_t = move_toward(_open_t, 1.0 if open else 0.0, delta * 8.0)
	_flash = maxf(_flash - delta * 2.2, 0.0)
	if open or _open_t > 0.0:
		queue_redraw()
	# Fog of war is explored by walking, not by opening the map: reveal from the runner's own
	# position whether or not the sheet is up.
	reveal_at_player()


func set_open(value: bool) -> void:
	if value == open:
		return
	open = value
	if value:
		auto_deck = true
		deck_id = deck_of(player_world).id


func toggle() -> void:
	set_open(not open)


func set_mode(value: StringName) -> void:
	mode = value
	_refresh_geometry()
	queue_redraw()


func select_deck(value: StringName) -> void:
	auto_deck = false
	deck_id = value
	_refresh_geometry()
	queue_redraw()


func cycle_deck(step: int) -> void:
	var index := FacilityPlan.deck_index(deck_id)
	index = posmod(index + step, FacilityPlan.DECKS.size())
	select_deck(FacilityPlan.DECKS[index].id)


# --- Data from the level ---------------------------------------------------------

## A whole snapshot in one call. The level passes its own hook origin, its live doors (so the
## clearance level on the sheet is the one the door enforces), the mission's waypoints and the
## pickups it has placed.
func set_world(data: Dictionary) -> void:
	origin = data.get("origin", origin)
	gates = _dict_array(data.get("gates", gates))
	amenities = _dict_array(data.get("amenities", amenities))
	extraction = data.get("extraction", extraction)
	waypoints = _dict_array(data.get("waypoints", waypoints))
	deck_id = deck_of(player_world).id
	queue_redraw()


func set_waypoints(list: Array[Dictionary]) -> void:
	waypoints = list
	queue_redraw()


## A plain Array from a Dictionary literal does not satisfy an `Array[Dictionary]` property, so a
## caller that builds its snapshot as a plain literal gets one conversion here rather than a
## silent failure mid-assignment.
func _dict_array(source: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in source:
		if entry is Dictionary:
			out.append(entry)
	return out


# --- Geometry --------------------------------------------------------------------

func _refresh_geometry() -> void:
	_panel = HudLayout.map_panel(size, mode)
	var inner := _panel.grow(-18.0)
	var header := 34.0
	var footer := 22.0
	var column := 196.0 if mode == &"suit" else 176.0
	_directory = Rect2(inner.position + Vector2(0.0, header + 8.0),
			Vector2(column, inner.size.y - header - footer - 16.0))
	var plan_left := _directory.end.x + 20.0
	_plan = Rect2(Vector2(plan_left, inner.position.y + header + 8.0),
			Vector2(inner.end.x - plan_left, inner.size.y - header - footer - 16.0))
	_section = Rect2(_directory.position + Vector2(0.0, FacilityPlan.DECKS.size() * DECK_ROW + 26.0),
			Vector2(column, _directory.size.y - FacilityPlan.DECKS.size() * DECK_ROW - 26.0))
	_frame_deck()


## Every deck is fitted to its own extent: one shared scale left L3, U1 and U2 as a stamp in the
## corner of the sheet, and the deck a player opens the map for is the secure deck. The footer states
## the deck's extent and the scale, so the sheet still says how big the place is.
func _frame_deck() -> void:
	_site = FacilityPlan.bounds(deck_id).grow(15.0)
	if _site.size.x < 1.0 or _site.size.y < 1.0:
		_site = FacilityPlan.site_bounds()
	var usable := _plan.grow(-14.0)
	_fit = minf(usable.size.x / maxf(_site.size.x, 1.0), usable.size.y / maxf(_site.size.y, 1.0))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_refresh_geometry()


## Plan-space position of a world point: the facility-local x/z, which is what the plan speaks.
func plan_of(world_pos: Vector3) -> Vector2:
	return Vector2(world_pos.x - origin.x, world_pos.z - origin.z)


func local_y(world_y: float) -> float:
	return world_y - origin.y


## The deck a world point stands on.
func deck_of(world_pos: Vector3) -> Dictionary:
	return FacilityPlan.deck_for_y(local_y(world_pos.y))


## A plan point in map pixels. The test drives the player and compares this against his transform,
## so this is the one conversion the marker, the waypoints and the extraction all go through.
func project(plan_point: Vector2) -> Vector2:
	return _plan.get_center() + (plan_point - _site.get_center()) * _fit


## The sheet's drawing area and the metres-to-pixels factor, for the suite that asserts every named
## room lands on the sheet at every resolution.
func plan_viewport() -> Rect2:
	return _plan


func pixel_scale() -> float:
	return _fit


## Where a plan area lands on the sheet, in the map's own pixels.
func area_screen_rect(area_id: StringName) -> Rect2:
	for area in FacilityPlan.AREAS:
		if area.id != area_id:
			continue
		var cells: Rect2i = area.cells
		return Rect2(project(Vector2(cells.position) * FacilityPlan.M),
				Vector2(cells.size) * FacilityPlan.M * _fit)
	return Rect2()


func player_plan() -> Vector2:
	return plan_of(player_world)


func marker_centre() -> Vector2:
	return project(player_plan())


## Reveals the area the runner stands in (plus whatever a 6 m look would cover) and records the
## amenities within reach. Returns the areas that were new this call.
func reveal_at_player() -> Array:
	if origin == Vector3.ZERO:
		return []
	var deck := deck_of(player_world)
	var fresh := MapReveal.visit(player_plan(), deck.id)
	if not fresh.is_empty():
		_flash = 1.0
	for entry in amenities:
		var to: Vector3 = entry.position - player_world
		if Vector2(to.x, to.z).length() <= MapReveal.AMENITY_RANGE and absf(to.y) <= 4.0:
			MapReveal.find_amenity(entry.id)
	return fresh


# --- Draw -------------------------------------------------------------------------

func _draw() -> void:
	if _open_t <= 0.01:
		return
	var accent := _accent()
	var ink := _ink()
	var rect := _panel
	var eased := _open_t * _open_t * (3.0 - 2.0 * _open_t)
	rect = Rect2(rect.position + Vector2(0.0, (1.0 - eased) * 10.0), rect.size)

	# A light scrim: the sheet is an overlay, but the world has to stay legible behind it.
	draw_rect(Rect2(Vector2.ZERO, size), Color(DropUi.VOID, 0.35 * eased))
	# The sheet comes up over 140 ms (§6.4), not on one frame.
	modulate.a = eased if _open_t < 1.0 else 1.0
	if mode == &"tablet":
		_draw_tablet_bezel(rect, accent, ink)
	else:
		_draw_suit_frame(rect, accent, ink)
	_draw_header(rect, accent, ink)
	_draw_directory(accent, ink)
	_draw_section(accent, ink)
	_draw_plan(accent, ink)
	_draw_footer(rect, accent, ink)


func _accent() -> Color:
	return DropUi.CYAN if mode == &"tablet" else DropUi.ACID


func _ink() -> Color:
	return DropUi.BONE


## Neuromancer's sheet is a slab in his hands: a bezel with a chin, a screen inset, scanlines and a
## deck uplink strip. It is the same drawing as the visor, wrapped in hardware.
func _draw_tablet_bezel(rect: Rect2, accent: Color, ink: Color) -> void:
	var shell := rect.grow(14.0)
	draw_style_box(DropUi.chamfer(Color(DropUi.VOID, 0.97), Color(DropUi.STEEL, 0.55), 2, 26,
			Vector4(22, 22, 22, 44)), shell)
	draw_style_box(DropUi.chamfer(Color("#0c0f12"), Color(accent, 0.45), 1, 18,
			Vector4(16, 16, 16, 16)), rect)
	# The chin is hardware: it is drawn after the screen, or the screen's inset paints over it.
	var chin := Rect2(shell.position.x + 16.0, shell.end.y - 30.0, shell.size.x - 32.0, 22.0)
	draw_rect(Rect2(chin.position, Vector2(64.0, 4.0)), Color(accent, 0.75))
	draw_string(DropUi.FONT_MONO_BOLD, chin.position + Vector2(74.0, 16.0),
			"NM-03  //  TABLET  //  DECK UPLINK", HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(10),
			Color(ink, 0.55))
	draw_circle(Vector2(chin.end.x, chin.position.y + 8.0), 4.0, Color(accent, 0.8))
	# Scanlines: the deck's screen, not a printout.
	var y := rect.position.y + 2.0
	var lines := PackedVector2Array()
	while y < rect.end.y:
		lines.append(Vector2(rect.position.x + 2.0, y))
		lines.append(Vector2(rect.end.x - 2.0, y))
		y += 4.0
	draw_multiline(lines, Color(accent, 0.05), 1.0)


## The suit's visor: a chamfered aperture with hard corner brackets and the stencilled frame number,
## so the two runners without a deck get the same plan in the suit's own language.
func _draw_suit_frame(rect: Rect2, accent: Color, ink: Color) -> void:
	draw_style_box(DropUi.chamfer(Color(DropUi.VOID, 0.92), Color(DropUi.STEEL, 0.5), 1, 20,
			Vector4(20, 20, 20, 20)), rect)
	var brackets := [
		[rect.position, Vector2(1, 0), Vector2(0, 1)],
		[Vector2(rect.end.x, rect.position.y), Vector2(-1, 0), Vector2(0, 1)],
		[Vector2(rect.position.x, rect.end.y), Vector2(1, 0), Vector2(0, -1)],
		[rect.end, Vector2(-1, 0), Vector2(0, -1)],
	]
	for entry in brackets:
		var corner: Vector2 = entry[0]
		var along: Vector2 = entry[1]
		var down: Vector2 = entry[2]
		draw_line(corner, corner + along * 26.0, accent, 2.0)
		draw_line(corner, corner + down * 26.0, accent, 2.0)


func _draw_header(rect: Rect2, accent: Color, ink: Color) -> void:
	var y := rect.position.y + 26.0
	var kicker := "TABLET  //  FIRMWARE 07" if mode == &"tablet" else "SUIT PLAN  //  VISOR 04"
	_text(Vector2(rect.position.x + 20.0, y), kicker, Color(accent, 0.9), 11)
	draw_string(DropUi.FONT_DISPLAY_SEMI, Vector2(rect.position.x + 20.0, y + 0.0),
			"", HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(11), ink)
	_text(Vector2(rect.position.x + 220.0, y), "SECTOR 44  //  ORDNANCE WORKS", Color(ink, 0.85), 11)
	var reveal_text := "MAPPED  %02d%%" % int(round(100.0 * float(MapReveal.count_visited()) /
			maxf(float(MapReveal.count_areas()), 1.0)))
	var text_width := DropUi.FONT_MONO_BOLD.get_string_size(reveal_text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, DropUi.fs(11)).x
	_text(Vector2(rect.end.x - 20.0 - text_width, y), reveal_text, Color(accent, 0.85), 11)
	draw_line(Vector2(rect.position.x + 18.0, rect.position.y + 34.0),
			Vector2(rect.end.x - 18.0, rect.position.y + 34.0), Color(DropUi.LINE, 0.9), 1.0)


func _draw_directory(accent: Color, ink: Color) -> void:
	var y := _directory.position.y
	_text(Vector2(_directory.position.x, y - 4.0), "DECKS", Color(DropUi.STEEL, 0.9), 10)
	y += 8.0
	for entry in FacilityPlan.DECKS:
		var active: bool = entry.id == deck_id
		var row := Rect2(_directory.position.x, y, _directory.size.x, DECK_ROW - 4.0)
		if active:
			draw_rect(row, Color(accent, 0.1))
			draw_rect(Rect2(row.position, Vector2(3.0, row.size.y)), accent)
		var visited := MapReveal.count_visited(entry.id)
		var total := MapReveal.count_areas(entry.id)
		var lift := "%s" % ("%.0f" % entry.y)
		_text(Vector2(row.position.x + 12.0, y + 17.0), String(entry.code),
				accent if active else Color(DropUi.STEEL, 0.9), 12)
		draw_string(DropUi.FONT_DISPLAY_SEMI, Vector2(row.position.x + 46.0, y + 19.0),
				String(entry.name), HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(17),
				ink if active else Color(ink, 0.55))
		var count := "%02d/%02d" % [visited, total]
		var width := DropUi.FONT_MONO.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1,
				DropUi.fs(10)).x
		_text(Vector2(row.end.x - 10.0 - width, y + 17.0), count,
				Color(DropUi.STEEL, 0.8 if not active else 1.0), 10, false)
		_text(Vector2(row.end.x - 10.0 - width - 42.0, y + 17.0), lift.replace("-", "−"),
				Color(DropUi.STEEL, 0.45), 10, false)
		y += DECK_ROW


## A section through the works: the deck stack as a column, so "two sub-levels" reads as depth and
## not only as another row of rooms.
func _draw_section(accent: Color, ink: Color) -> void:
	if _section.size.y < 120.0:
		return
	_text(Vector2(_section.position.x, _section.position.y), "SECTION  A-A",
			Color(DropUi.STEEL, 0.9), 10)
	var top := _section.position.y + 14.0
	var bar_height := 12.0
	var gap := (_section.size.y - 26.0 - FacilityPlan.DECKS.size() * bar_height) / maxf(
			FacilityPlan.DECKS.size() - 1.0, 1.0)
	var x := _section.position.x + 30.0
	for i in FacilityPlan.DECKS.size():
		var entry: Dictionary = FacilityPlan.DECKS[i]
		var active: bool = entry.id == deck_id
		var y := top + i * (bar_height + gap)
		var box := Rect2(x, y, _section.size.x - 76.0, bar_height)
		draw_rect(box, Color(DropUi.GRAPHITE, 0.9 if active else 0.45))
		if active:
			draw_rect(box, accent, false, 1.0)
		else:
			draw_rect(box, Color(DropUi.STEEL, 0.25), false, 1.0)
		_text(Vector2(_section.position.x, y + 9.0), String(entry.code),
				accent if active else Color(DropUi.STEEL, 0.7), 9)
		if i < FacilityPlan.DECKS.size() - 1:
			var next_y := top + (i + 1) * (bar_height + gap)
			draw_line(Vector2(x - 6.0, y + bar_height), Vector2(x - 6.0, next_y),
					Color(DropUi.STEEL, 0.3), 1.0)
	# The ground plane, so the sub-levels read as below the surface.
	var surface := top + bar_height
	draw_line(Vector2(_section.position.x, surface), Vector2(_section.end.x, surface),
			Color(DropUi.HULL_WHITE, 0.35), 1.0)
	_text(Vector2(_section.position.x + _section.size.x - 62.0, surface - 4.0), "±00.00",
			Color(DropUi.STEEL, 0.75), 10, false)
	_text(Vector2(_section.position.x + _section.size.x - 62.0, _section.end.y - 2.0), "−40.00",
			Color(DropUi.STEEL, 0.6), 10, false)


func _draw_plan(accent: Color, ink: Color) -> void:
	# Frame and grid: the sheet's own paper, at 8 m.
	draw_rect(_plan, Color(DropUi.VOID, 0.55))
	var grid := PackedVector2Array()
	var step := GRID_M * _fit
	var gx := _plan.get_center().x - (_site.get_center().x * _fit)
	while gx < _plan.end.x:
		if gx >= _plan.position.x:
			grid.append(Vector2(gx, _plan.position.y))
			grid.append(Vector2(gx, _plan.end.y))
		gx += step
	var gy := _plan.get_center().y - (_site.get_center().y * _fit)
	while gy < _plan.end.y:
		if gy >= _plan.position.y:
			grid.append(Vector2(_plan.position.x, gy))
			grid.append(Vector2(_plan.end.x, gy))
		gy += step
	draw_multiline(grid, Color(DropUi.STEEL, 0.09), 1.0)
	draw_rect(_plan, Color(DropUi.LINE, 0.9), false, 1.0)

	var shells: Array[Dictionary] = []
	var rooms: Array[Dictionary] = []
	for area in FacilityPlan.areas(deck_id):
		if area.get("shell", false):
			shells.append(area)
		else:
			rooms.append(area)
	for area in shells:
		_draw_area(area, accent, ink)
	for area in rooms:
		_draw_area(area, accent, ink)
	_draw_links(accent)
	_draw_gates(accent, ink)
	_draw_amenities(ink)
	_draw_waypoints(accent, ink)
	_draw_extraction(accent)
	_draw_player(accent)


func _draw_area(area: Dictionary, accent: Color, ink: Color) -> void:
	var cells: Rect2i = area.cells
	var rect := Rect2(project(Vector2(cells.position) * FacilityPlan.M),
			Vector2(cells.size) * FacilityPlan.M * _fit)
	var shell: bool = area.get("shell", false)
	var known: bool = MapReveal.is_visited(area.id) or shell
	var standing: bool = _standing_area() == area.id
	var kind: int = area.kind
	var tint := Color(DropUi.STEEL, 0.75)
	if not known:
		# Unknown: a dashed footprint with a hatch, the way a plan shows a space it cannot enter.
		draw_rect(rect, Color(DropUi.VOID, 0.55))
		_dashed_rect(rect, Color(DropUi.GUNMETAL, 0.75), 1.0, 5.0, 4.0)
		var comb := PackedVector2Array()
		var x := rect.position.x + 4.0
		while x < rect.end.x - 2.0:
			comb.append(Vector2(x, rect.position.y + 2.0))
			comb.append(Vector2(x, rect.end.y - 2.0))
			x += 8.0
		draw_multiline(comb, Color(DropUi.GUNMETAL, 0.45), 1.0)
		return
	match kind:
		FacilityPlan.Kind.SECURE:
			tint = Color(DropUi.SAFETY_ORANGE, 0.8)
		FacilityPlan.Kind.CHAMBER:
			tint = Color(DropUi.SIGNAL_RED, 0.8)
		_:
			tint = Color(DropUi.STEEL, 0.7)
	var fill := Color(DropUi.GRAPHITE, 0.55 if shell else 0.96)
	if kind == FacilityPlan.Kind.CHAMBER:
		# The guide's UNLEASHED fill, not a transparent red over graphite: an alpha lift turned the
		# ordnance chamber into a brown box.
		fill = Color("#140a0b")
	elif kind == FacilityPlan.Kind.SECURE:
		fill = Color("#0e0c08")
	elif kind == FacilityPlan.Kind.YARD:
		fill = Color(DropUi.VOID, 0.0)
	if fill.a > 0.0:
		draw_rect(rect, fill)
	if shell:
		# A container is drawn as four corner brackets: a dashed rectangle round the compound cuts
		# straight through every room inside it and reads as a wall that is not there.
		_corner_brackets(rect, Color(tint, 0.42), 22.0)
	else:
		draw_rect(rect, Color(tint, tint.a), false, 1.0)
		# The chamfer that keeps the sheet in the interface's language: one cut corner per room.
		draw_line(rect.position + Vector2(0.0, 8.0), rect.position, Color(tint, 0.9), 2.0)
		draw_line(rect.position, rect.position + Vector2(8.0, 0.0), Color(tint, 0.9), 2.0)
	if standing:
		draw_rect(rect, Color(accent, 0.07))
	# A state rail on the spaces the mission gates or hides behind clearance.
	if kind == FacilityPlan.Kind.SECURE or kind == FacilityPlan.Kind.CHAMBER:
		draw_rect(Rect2(rect.position, Vector2(3.0, rect.size.y)), Color(tint, 0.9))
	if rect.size.x < 46.0 or rect.size.y < 18.0:
		return
	var label_y := rect.position.y + 13.0
	var title := String(area.title)
	if shell:
		_text(Vector2(rect.position.x + 6.0, label_y), "%s  //  %s" % [String(area.code), title],
				Color(DropUi.STEEL, 0.7), 9)
		return
	if rect.size.x < 46.0 or rect.size.y < 16.0:
		return
	_text(Vector2(rect.position.x + 5.0, label_y), String(area.code), Color(tint, 1.0), 9)
	# Small rooms carry their name at a smaller size, and a room too small for either keeps its
	# number only: a truncated word reads as a bug, a number reads as a plan.
	var room_size := 13 if rect.size.x > 120.0 else 11
	var fitted := DropUi.FONT_DISPLAY_SEMI.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1,
			DropUi.fs(room_size)).x <= rect.size.x - 10.0
	if rect.size.x > 74.0 and fitted:
		draw_string(DropUi.FONT_DISPLAY_SEMI, Vector2(rect.position.x + 5.0, label_y + room_size),
				title, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 8.0, DropUi.fs(room_size),
				Color(ink, 0.88))


## The area the runner is standing in on the deck being drawn, so the sheet can pick it out.
func _standing_area() -> StringName:
	var deck := deck_of(player_world)
	if deck.id != deck_id:
		return &""
	var area := FacilityPlan.area_at(plan_of(player_world), deck.id)
	return area.get("id", &"") if not area.is_empty() else &""


func _corner_brackets(rect: Rect2, tint: Color, arm: float) -> void:
	var a := minf(arm, minf(rect.size.x, rect.size.y) * 0.4)
	var corners := [
		[rect.position, Vector2(1, 0), Vector2(0, 1)],
		[Vector2(rect.end.x, rect.position.y), Vector2(-1, 0), Vector2(0, 1)],
		[Vector2(rect.position.x, rect.end.y), Vector2(1, 0), Vector2(0, -1)],
		[rect.end, Vector2(-1, 0), Vector2(0, -1)],
	]
	for entry in corners:
		var corner: Vector2 = entry[0]
		draw_line(corner, corner + (entry[1] as Vector2) * a, tint, 1.0)
		draw_line(corner, corner + (entry[2] as Vector2) * a, tint, 1.0)


func _draw_links(accent: Color) -> void:
	for link in FacilityPlan.LINKS:
		var decks: Array = link.decks
		if not decks.has(deck_id):
			continue
		var at := project(link.at)
		if not _plan.has_point(at):
			continue
		var to := FacilityPlan.deck_index(decks[decks.size() - 1])
		var from := FacilityPlan.deck_index(decks[0])
		var down := from < to
		var box := Rect2(at - Vector2(7.0, 7.0), Vector2(14.0, 14.0))
		draw_rect(box, Color(DropUi.VOID, 0.9))
		draw_rect(box, Color(accent, 0.75), false, 1.0)
		# A ladder reads as rungs; a shaft as a dashed line; a lift as a boxed car.
		if link.kind == "shaft":
			_dashed_rect(box.grow(3.0), Color(accent, 0.5), 1.0, 3.0, 3.0)
		for i in 3:
			draw_line(at + Vector2(-5.0, -4.0 + i * 4.0), at + Vector2(5.0, -4.0 + i * 4.0),
					Color(accent, 0.8), 1.0)
		var arrow_y := at.y + (9.0 if down else -8.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(at.x, arrow_y + (4.0 if down else -4.0)),
			Vector2(at.x - 4.0, arrow_y), Vector2(at.x + 4.0, arrow_y)]), Color(accent, 0.9))


func _draw_gates(accent: Color, ink: Color) -> void:
	for entry in gates:
		var deck: Dictionary = deck_of(entry.position)
		var at := project(plan_of(entry.position))
		if not _plan.has_point(at):
			continue
		var on_deck: bool = deck.id == deck_id
		var tint := DropUi.SAFETY_ORANGE if on_deck else Color(DropUi.SAFETY_ORANGE, 0.4)
		# A gate on the sheet is a barred line across the opening, with its clearance beside it.
		draw_line(at + Vector2(-9.0, 0.0), at + Vector2(9.0, 0.0), tint, 2.0)
		for i in 3:
			draw_line(at + Vector2(-6.0 + i * 6.0, -4.0), at + Vector2(-6.0 + i * 6.0, 4.0), tint,
					1.0)
		if not on_deck:
			continue
		var label := "T%d" % int(entry.get("clearance", 0))
		var width := DropUi.FONT_MONO_BOLD.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				DropUi.fs(10)).x
		var chip := Rect2(at + Vector2(11.0, -7.0), Vector2(width + 8.0, 14.0))
		draw_rect(chip, Color(DropUi.VOID, 0.85))
		draw_rect(chip, Color(tint, 0.85), false, 1.0)
		_text(chip.position + Vector2(4.0, 11.0), label, tint, 9)


func _draw_amenities(ink: Color) -> void:
	for entry in amenities:
		if not MapReveal.amenity_found(entry.id):
			continue
		var deck: Dictionary = deck_of(entry.position)
		if deck.id != deck_id:
			continue
		var at := project(plan_of(entry.position))
		if not _plan.has_point(at):
			continue
		match StringName(entry.get("kind", &"medkit")):
			&"shard":
				_diamond(at, 4.0, DropUi.MAGENTA)
			&"magazine":
				draw_rect(Rect2(at - Vector2(2.0, 4.0), Vector2(4.0, 8.0)), Color(DropUi.SAFETY_ORANGE, 0.95))
			_:
				draw_line(at + Vector2(-4.0, 0.0), at + Vector2(4.0, 0.0), DropUi.ACID, 1.6)
				draw_line(at + Vector2(0.0, -4.0), at + Vector2(0.0, 4.0), DropUi.ACID, 1.6)


func _draw_waypoints(accent: Color, ink: Color) -> void:
	for entry in waypoints:
		var deck: Dictionary = deck_of(entry.position)
		var at := project(plan_of(entry.position))
		if not _plan.has_point(at):
			continue
		if deck.id == deck_id:
			_diamond(at, 6.0, accent, true)
			var label := String(entry.get("label", "")).to_upper()
			if label != "":
				draw_string(DropUi.FONT_MONO_BOLD, at + Vector2(10.0, 4.0), label,
						HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(10), Color(accent, 0.95))
		else:
			# On another sheet: an edge chevron pointing at the deck row it lives on.
			var up: bool = FacilityPlan.deck_index(deck.id) > FacilityPlan.deck_index(deck_id)
			var row_y := _directory.position.y + 8.0 + FacilityPlan.deck_index(deck.id) * DECK_ROW
			draw_colored_polygon(PackedVector2Array([
				Vector2(_directory.end.x + 6.0, row_y + 13.0),
				Vector2(_directory.end.x + 12.0, row_y + 9.0 if up else row_y + 17.0),
				Vector2(_directory.end.x + 12.0, row_y + 17.0 if up else row_y + 9.0)]), accent)


func _draw_extraction(accent: Color) -> void:
	if extraction == Vector3(INF, INF, INF):
		return
	var deck: Dictionary = deck_of(extraction)
	if deck.id != deck_id:
		return
	var at := project(plan_of(extraction))
	if not _plan.has_point(at):
		return
	var box := Rect2(at - Vector2(6.0, 6.0), Vector2(12.0, 12.0))
	draw_rect(box, Color(accent, 0.2))
	draw_rect(box, accent, false, 1.5)
	draw_string(DropUi.FONT_MONO_BOLD, at + Vector2(10.0, 4.0), "EXTRACT",
			HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(10), accent)


## The runner: a pointer at his real heading, with the optic ring the rest of the HUD uses.
func _draw_player(accent: Color) -> void:
	var deck := deck_of(player_world)
	if deck.id != deck_id:
		return
	var at := marker_centre()
	if not _plan.has_point(at):
		return
	var heading := deg_to_rad(player_yaw)
	var forward := Vector2(sin(heading), -cos(heading))
	var right := Vector2(forward.y, -forward.x)
	var points := PackedVector2Array([
		at + forward * 11.0,
		at - forward * 5.0 + right * 7.0,
		at - forward * 2.0,
		at - forward * 5.0 - right * 7.0,
	])
	draw_colored_polygon(points, accent)
	draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]),
			Color(DropUi.VOID, 0.9), 1.0)
	draw_arc(at, 14.0, 0.0, TAU, 26, Color(accent, 0.45), 1.0, true)
	if _flash > 0.0:
		draw_arc(at, 14.0 + (1.0 - _flash) * 22.0, 0.0, TAU, 32, Color(accent, 0.5 * _flash), 1.5,
				true)


func _draw_footer(rect: Rect2, accent: Color, ink: Color) -> void:
	var y := rect.end.y - 10.0
	_text(Vector2(rect.position.x + 20.0, y), "[M] CLOSE", Color(ink, 0.75), 10)
	_text(Vector2(rect.position.x + 108.0, y), "[TAB] OBJECTIVES", Color(ink, 0.75), 10)
	_text(Vector2(rect.position.x + 256.0, y), "[Q / E] DECK", Color(ink, 0.75), 10)
	var extent := FacilityPlan.bounds(deck_id).size
	var scale_text := "%02d × %02d M   //   1:%d" % [int(round(extent.x)), int(round(extent.y)),
			int(round(220.0 / maxf(_fit, 0.01)))]
	_text(Vector2(rect.position.x + 386.0, y), scale_text, Color(DropUi.STEEL, 0.8), 10, false)
	if rect.size.x > 900.0:
		var legend := "◇ OBJECTIVE   ▮ EXTRACT   + MED   ◈ LOG   ▮ AMMO   ║ T2 GATE"
		var legend_width := DropUi.FONT_MONO.get_string_size(legend, HORIZONTAL_ALIGNMENT_LEFT, -1,
				DropUi.fs(10)).x
		_text(Vector2(rect.end.x - 20.0 - legend_width, y), legend, Color(DropUi.STEEL, 0.85), 10, false)
	draw_line(Vector2(rect.position.x + 18.0, rect.end.y - 22.0),
			Vector2(rect.end.x - 18.0, rect.end.y - 22.0), Color(DropUi.LINE, 0.9), 1.0)


# --- small drawing helpers ---------------------------------------------------------

func _text(at: Vector2, text: String, color: Color, font_size := 10, bold := true) -> void:
	var font: Font = DropUi.FONT_MONO_BOLD if bold else DropUi.FONT_MONO
	draw_string(font, at + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			DropUi.fs(font_size), Color(DropUi.VOID, 0.8 * color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(font_size), color)


func _diamond(at: Vector2, radius: float, color: Color, filled := false) -> void:
	var points := PackedVector2Array([at + Vector2(0.0, -radius), at + Vector2(radius, 0.0),
			at + Vector2(0.0, radius), at + Vector2(-radius, 0.0)])
	if filled:
		draw_colored_polygon(points, color)
	else:
		draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]),
				color, 1.2)


func _dashed_rect(box: Rect2, color: Color, width: float, dash: float, gap: float) -> void:
	for edge in 4:
		var from := box.position
		var to := Vector2(box.end.x, box.position.y)
		match edge:
			1:
				from = Vector2(box.end.x, box.position.y)
				to = box.end
			2:
				from = box.end
				to = Vector2(box.position.x, box.end.y)
			3:
				from = Vector2(box.position.x, box.end.y)
				to = box.position
		var length := from.distance_to(to)
		var direction := (to - from) / maxf(length, 0.001)
		var travelled := 0.0
		while travelled < length:
			var end := minf(travelled + dash, length)
			draw_line(from + direction * travelled, from + direction * end, color, width)
			travelled = end + gap
