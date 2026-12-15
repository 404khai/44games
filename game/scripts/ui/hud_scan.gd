## The visor block and the scan panel: what the suit's sensors are doing, in the interface language.
##
## Two pieces, both drawn (not laid out) so they sit exactly on the HUD grid:
##   * the visor block, above the belt on the left: the two sensor modes with their ON/OFF state,
##     keycap and cell cost, the cell's own segmented bar, and the pulse's state;
##   * the scan panel on the right, which only exists while a pulse has something to say: each
##     contact's callsign, archetype, range and how firmly the pulse resolved it.
##
## Style: docs/style-guide.md §6. Chamfered plates, mono microtext at 11–13 px, Saira for the range
## numerals, acid for what is ready and cyan for what the scan has found (cyan is the scan VFX
## colour in §2.2), amber for a partial contact, steel for a faint one.
class_name HudScan
extends Control

const PANEL_WIDTH := 360.0
const VISOR_WIDTH := 340.0

## Latest state, written by the HUD's signal handlers.
var mode: StringName = &"none"
var charge := 100.0
var capacity := 100.0
var contacts: Array = []
var radius := 18.0
var coherence := 0.0
var scan_ready := true
var cooldown_left := 0.0
var cooldown_max := 10.0
var pulse_cost := 25.0
var wave := -1.0

## The plates' rects, from the HUD's own layout table (`HudLayout`), so this control never invents
## a position the layout suite cannot see.
var visor_rect := Rect2(40.0, 728.0, 340.0, 126.0)
var scan_rect := Rect2(1524.0, 574.0, 356.0, 300.0)

## While the cyberdeck overlay is up the suit's plates do not draw: the overlay's own scan list owns
## that column (`HudLayout` drops them from the table in the same state).
var suppressed := false

var _refresh_left := 0.0


## Called by the HUD after every layout pass.
func set_layout_rects(visor: Rect2, scan: Rect2) -> void:
	visor_rect = visor
	scan_rect = scan
	queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)


func _process(delta: float) -> void:
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 0.1
		queue_redraw()


func _draw() -> void:
	if suppressed:
		return
	_draw_visor()
	if not contacts.is_empty():
		_draw_scan()


# --- the visor block -------------------------------------------------------------------

func _draw_visor() -> void:
	var rect := visor_rect
	_plate(rect)
	var inner := rect.position + Vector2(14.0, 20.0)
	_text(inner, "VISOR  //  SUIT OPTIC", DropUi.STEEL, 11)

	var row := inner + Vector2(0.0, 19.0)
	_toggle_row(row, "THERMAL", "4", &"thermal", VisionTypes.mode_note(&"thermal"), 6.0)
	row += Vector2(0.0, 25.0)
	_toggle_row(row, "NIGHT", "5", &"night", VisionTypes.mode_note(&"night"), 4.0)

	row += Vector2(0.0, 24.0)
	# The cell: a segmented bar in acid, with the cost of what is on in mono beside it.
	_text(row, "CELL", DropUi.STEEL, 11)
	var bar := Rect2(row + Vector2(46.0, -9.0), Vector2(maxf(60.0, rect.size.x - 236.0), 8.0))
	draw_rect(bar, DropUi.GRAPHITE, true)
	var fraction := clampf(charge / maxf(1.0, capacity), 0.0, 1.0)
	var colour := DropUi.ACID if fraction > 0.25 else DropUi.SIGNAL_RED
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fraction, bar.size.y)), colour, true)
	var segments := 10
	for i in range(1, segments):
		var sx := bar.position.x + bar.size.x * (float(i) / float(segments))
		draw_line(Vector2(sx, bar.position.y), Vector2(sx, bar.end.y), Color(DropUi.VOID, 0.9), 1.0)
	_text(row + Vector2(56.0, 0.0) + Vector2(bar.size.x + 12.0, 0.0),
			"%03d/%03d" % [roundi(charge), roundi(capacity)], DropUi.BONE, 11)

	row += Vector2(0.0, 22.0)
	var pulse_colour := DropUi.ACID if scan_ready else DropUi.STEEL
	var pulse_text := "PULSE  %s  %02d CELL" % ["READY" if scan_ready else "COOLING", roundi(pulse_cost)]
	_text(row, pulse_text, pulse_colour, 11)
	_text(row + Vector2(rect.size.x - 168.0, 0.0), "6/R %02d M" % roundi(radius), DropUi.STEEL, 11)
	if not scan_ready:
		var track := Rect2(row + Vector2(0.0, 6.0), Vector2(rect.size.x - 28.0, 2.0))
		draw_rect(track, Color(DropUi.GRAPHITE, 1.0), true)
		var progress := 1.0 - clampf(cooldown_left / maxf(0.01, cooldown_max), 0.0, 1.0)
		draw_rect(Rect2(track.position, Vector2(track.size.x * progress, track.size.y)), DropUi.STEEL, true)


func _toggle_row(at: Vector2, label: String, key: String, id: StringName, note: String,
		drain: float) -> void:
	var on := mode == id
	var line := DropUi.ACID if on else DropUi.STEEL
	# Keycap, in the interface's own language: a small chamfered box with the bound key.
	var cap := Rect2(at + Vector2(0.0, -11.0), Vector2(16.0, 15.0))
	draw_rect(cap, Color(DropUi.GRAPHITE, 1.0), true)
	draw_rect(cap, Color(line, 0.6), false, 1.0)
	_text(cap.position + Vector2(5.0, 11.0), key, DropUi.BONE, 10)
	_text(at + Vector2(24.0, 0.0), label, line, 12)
	_text(at + Vector2(112.0, 0.0), note, Color(DropUi.STEEL, 0.85), 10)
	var state := "ON" if on else "OFF"
	var width := visor_rect.size.x
	var chip := Rect2(at + Vector2(width - 88.0, -12.0), Vector2(36.0, 16.0))
	if on:
		# A filled chip for ON, an outline for OFF: the state reads without reading the word.
		draw_rect(chip, DropUi.ACID, true)
		_text(chip.position + Vector2(6.0, 12.0), state, DropUi.VOID, 10)
	else:
		draw_rect(chip, Color(line, 0.55), false, 1.0)
		_text(chip.position + Vector2(5.0, 12.0), state, DropUi.STEEL, 10)
	_text(at + Vector2(width - 44.0, 0.0), "-%d/d" % roundi(drain), Color(DropUi.STEEL, 0.8), 10)


# --- the scan panel ---------------------------------------------------------------------

func _draw_scan() -> void:
	var rows := mini(contacts.size(), 6)
	var width := scan_rect.size.x
	var height := minf(84.0 + rows * 34.0, scan_rect.size.y)
	var rect := Rect2(Vector2(scan_rect.position.x, scan_rect.end.y - height), Vector2(width, height))
	_plate(rect)
	var inner := rect.position + Vector2(16.0, 22.0)
	var title := "SCAN  //  %02d CONTACT%s" % [contacts.size(), "" if contacts.size() == 1 else "S"]
	_text(inner, title, DropUi.CYAN, 11)
	_text(inner + Vector2(width - 168.0, 0.0), "R %02d M  //  %s" % [roundi(radius),
			"FIRM" if coherence >= 0.6 else "RESOLVING"], Color(DropUi.STEEL, 0.9), 10)

	# The sweep ring: a two-tone gauge, acid for what the wave has covered.
	var centre := inner + Vector2(width - 42.0, 40.0)
	var ring_radius := 17.0
	draw_arc(centre, ring_radius, 0.0, TAU, 40, Color(DropUi.GRAPHITE, 1.0), 2.0)
	var swept := clampf(wave, 0.0, 1.0)
	if swept > 0.0:
		draw_arc(centre, ring_radius, -PI * 0.5, -PI * 0.5 + TAU * swept, 40, DropUi.CYAN, 2.0)
	draw_circle(centre, 3.0, DropUi.CYAN if scan_ready else DropUi.STEEL)

	var row := inner + Vector2(0.0, 30.0)
	for i in rows:
		var contact: Dictionary = contacts[i]
		var band: StringName = contact.get("band", &"faint")
		var colour := ScanPulse.contact_colour(band)
		_text(row, String(contact.get("name", "WN-??")), colour, 11)
		_text(row + Vector2(58.0, 0.0), String(contact.get("archetype", "WARDEN")), DropUi.BONE, 12)
		# Range in the display face, right-aligned, the one number that must read at a glance.
		var range_text := "%04.1f M" % float(contact.get("distance", 0.0))
		draw_string(DropUi.FONT_DISPLAY_SEMI, row + Vector2(width - 160.0, 1.0), range_text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(17), DropUi.BONE)
		_text(row + Vector2(width - 78.0, 0.0), VisionTypes.contact_label(band),
				Color(colour, 0.9), 10)
		# A confidence bar: length is how much of the body the pulse actually resolved.
		var bar := Rect2(row + Vector2(0.0, 6.0), Vector2(width - 96.0, 2.0))
		draw_rect(bar, Color(DropUi.GRAPHITE, 1.0), true)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(contact.get("confidence", 0.0)), 2.0)),
				Color(colour, 0.85), true)
		var tags: PackedStringArray = []
		if contact.get("through_wall", false):
			tags.append("WALL")
		if contact.get("in_cover", false):
			tags.append("COVER")
		if contact.get("concealed", false):
			tags.append("FOLIAGE")
		if not tags.is_empty():
			_text(row + Vector2(0.0, 20.0), "  ".join(tags), Color(DropUi.STEEL, 0.75), 10)
		row += Vector2(0.0, 34.0)


# --- shared furniture --------------------------------------------------------------------

func _plate(rect: Rect2) -> void:
	var cut := 16.0
	var points := PackedVector2Array([
		rect.position,
		Vector2(rect.end.x - cut, rect.position.y),
		Vector2(rect.end.x, rect.position.y + cut),
		rect.end,
		Vector2(rect.position.x + cut, rect.end.y),
		Vector2(rect.position.x, rect.end.y - cut),
	])
	draw_colored_polygon(points, Color(DropUi.PANEL, 0.92))
	for i in points.size():
		draw_line(points[i], points[(i + 1) % points.size()], DropUi.LINE, 1.0)


## Every string gets a 1 px void shadow so it holds over bright fog (§6.2).
func _text(at: Vector2, text: String, colour: Color, size_px := 11) -> void:
	var font: Font = DropUi.FONT_MONO_BOLD
	draw_string(font, at + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(size_px),
			Color(DropUi.VOID, 0.85 * colour.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(size_px), colour)
