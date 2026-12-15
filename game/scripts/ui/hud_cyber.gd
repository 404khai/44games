## Neuromancer's overlay layer for the shared HUD: the cyber-sight furniture his kit implies.
## A diegetic top strip (link time, record, camera net, uplink), a segmented bandwidth bar with the
## trace state, his numbered quickhacks down the left, a scan-target panel on the right, keycap
## prompts bottom-right, and a lock-on wireframe on the scanned target in his accent.
##
## Data comes from the hacking system (CAPY-19) through the HUD's signal bindings; nothing here
## invents gameplay values. Restyled in the SECTOR 44 language, not a copy of the reference.
class_name HudCyber
extends Control

var accent := Color("#9a74ff")
var hacks: Array = []
var target: Dictionary = {}
var prompts: Array = []
var trace := 0.0
var trace_state: StringName = &"clear"
var bandwidth := 0
var bandwidth_max := 12
var network := "UESC-07"
var cameras := 6
var cameras_max := 6
var recording := true
var uplink := 0.88
var lock_screen := Vector2.ZERO
var lock_size := 0.0
var lock_visible := false
var clock := "00:00"
## Cloak: `exposure` is how visible he is right now (0 cloaked and still, 1 fully exposed), `marked`
## means a hostile has him tracked, which pins the meter high whatever he does.
var cloaked := false
var exposure := 0.0
var marked := false

## Where the overlay's bands sit. The HUD's layout table owns these rects — the overlay used to place
## itself at fixed y offsets, which put its bandwidth bar and visibility meter straight under the
## carry banner on Neuromancer. A zero rect falls back to the authored offset.
var band_rect := Rect2()
var scan_rect := Rect2()
var quick_rect := Rect2()
var prompt_rect := Rect2()
## The scan readout steps aside while a panel that outranks it (the open objective log) is up.
var show_target := true

var _pulse := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(delta: float) -> void:
	_pulse += delta
	if not hacks.is_empty() or lock_visible or trace > 0.0:
		queue_redraw()


func _draw() -> void:
	if cloaked:
		_draw_cloak_frame()
	_draw_furniture()
	_draw_bandwidth()
	_draw_visibility()
	_draw_quickhacks()
	_draw_target()
	_draw_prompts()
	_draw_lock()


# --- Top furniture ---------------------------------------------------------------

## Every string in the overlay gets a 1 px void shadow so it holds over bright fog (§6.2).
func _text(at: Vector2, text: String, color: Color, font_size := 11, bold := true) -> void:
	var font: Font = DropUi.FONT_MONO_BOLD if bold else DropUi.FONT_MONO
	draw_string(font, at + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(font_size), Color(DropUi.VOID, 0.85 * color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(font_size), color)


func _plate(box: Rect2, alpha := 0.3) -> void:
	if DropSettings.high_contrast:
		draw_rect(box, Color(DropUi.VOID, alpha))


func _draw_furniture() -> void:
	var font := DropUi.FONT_MONO
	var y := 16.0
	# left: record dot + link clock
	var dot_alpha := 0.55 + 0.45 * (0.5 + 0.5 * sin(_pulse * 3.2)) if recording else 0.0
	_plate(Rect2(DropUi.HUD_MARGIN - 8.0, 0.0, 220.0, 26.0))
	_plate(Rect2(size.x * 0.5 - 158.0, 0.0, 330.0, 26.0))
	_plate(Rect2(size.x - DropUi.HUD_MARGIN - 104.0, 0.0, 112.0, 26.0))
	if recording:
		draw_circle(Vector2(DropUi.HUD_MARGIN + 4.0, y - 4.0), 3.5, Color(DropUi.SIGNAL_RED, dot_alpha))
	_text(Vector2(DropUi.HUD_MARGIN + 14.0, y), "REC", DropUi.BONE)
	_text(Vector2(DropUi.HUD_MARGIN + 52.0, y), "LINK  %s" % clock, DropUi.BONE)

	# centre: network name and camera net
	_text(Vector2(size.x * 0.5 - 150.0, y), "NET  //  %s" % network, accent)
	_text(Vector2(size.x * 0.5 + 40.0, y), "CAM NET  %02d / %02d" % [cameras, cameras_max], DropUi.BONE, 11, false)

	# right: uplink
	_text(Vector2(size.x - DropUi.HUD_MARGIN - 96.0, y), "UPLINK  %d%%" % int(round(uplink * 100.0)), DropUi.BONE, 11, false)


# --- Bandwidth and trace ---------------------------------------------------------

func _draw_bandwidth() -> void:
	var width := 440.0
	var x := size.x * 0.5 - width * 0.5 - 40.0
	var y := 128.0
	if band_rect.size.x > 0.0:
		width = band_rect.size.x
		x = band_rect.position.x
		y = band_rect.position.y
	_plate(Rect2(x - 8.0, y - 18.0, width + 190.0, 30.0))
	_text(Vector2(x, y - 6.0), "BANDWIDTH", DropUi.BONE)
	var segments := maxi(bandwidth_max, 1)
	var gap := 3.0
	var cell := (width - (segments - 1) * gap) / float(segments)
	for i in segments:
		var cell_x := x + i * (cell + gap)
		var spent := i < bandwidth
		draw_rect(Rect2(cell_x, y, cell, 9.0), Color(DropUi.VOID, 0.7))
		draw_rect(Rect2(cell_x, y, cell, 9.0), accent if spent else Color(DropUi.GUNMETAL, 0.95))
	_text(Vector2(x + width + 12.0, y + 9.0), "%02d / %02d" % [bandwidth, bandwidth_max], DropUi.BONE, 12)

	# trace state beside the bar
	var chip_text := "TRACE CLEAR"
	var chip_color := DropUi.CYAN
	if trace_state == &"traced":
		chip_text = "TRACED  %02d%%" % int(round(trace * 100.0))
		chip_color = DropUi.SIGNAL_RED
	elif trace_state == &"tracing":
		chip_text = "TRACING  %02d%%" % int(round(trace * 100.0))
		chip_color = DropUi.SAFETY_ORANGE
	var chip_rect := Rect2(x + width + 76.0, y - 8.0, 150.0, 24.0)
	if band_rect.size.x > 0.0:
		chip_rect = Rect2(band_rect.end.x + 8.0, y - 8.0, 150.0, 24.0)
	draw_rect(chip_rect, Color(DropUi.VOID, 0.75))
	draw_rect(chip_rect, Color(chip_color, 0.8), false, 1.0)
	_text(chip_rect.position + Vector2(8, 16), chip_text, chip_color)


# --- Cloak -----------------------------------------------------------------------

## While cloaked the whole overlay reads as a ghost: dashed frame, everything stepped back.
func _draw_cloak_frame() -> void:
	var tint := Color(DropUi.CYAN, 0.45)
	var inset := 12.0
	var box := Rect2(Vector2(inset, inset + 24.0), size - Vector2(inset * 2.0, inset * 2.0 + 24.0))
	_dashed_rect(box, tint, 2.0, 10.0, 8.0)
	draw_string(DropUi.FONT_MONO_BOLD, Vector2(inset + 6.0, inset + 18.0), "CLOAK  //  FRAME GHOSTED",
		HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(11), Color(DropUi.CYAN, 0.8))


func _draw_visibility() -> void:
	var width := 300.0
	var x := size.x * 0.5 - width * 0.5
	var y := 156.0
	if band_rect.size.x > 0.0:
		x = band_rect.position.x
		y = band_rect.position.y + 30.0
	_plate(Rect2(x - 8.0, y - 18.0, width + 140.0, 30.0))
	_text(Vector2(x, y - 6.0), "VISIBILITY", DropUi.BONE)
	var cells := 10
	var gap := 3.0
	var cell := (width - (cells - 1) * gap) / float(cells)
	var filled := int(round(exposure * cells))
	for i in cells:
		var cell_x := x + i * (cell + gap)
		var tint := DropUi.STEEL
		if i >= 7:
			tint = DropUi.SIGNAL_RED
		elif i >= 4:
			tint = DropUi.SAFETY_ORANGE
		draw_rect(Rect2(cell_x, y, cell, 7.0), Color(DropUi.VOID, 0.7))
		if i < filled:
			draw_rect(Rect2(cell_x, y, cell, 7.0), tint)
	var state_text := "CLOAKED"
	var state_color := DropUi.CYAN
	if marked:
		state_text = "MARKED"
		state_color = DropUi.SIGNAL_RED
	elif not cloaked or exposure > 0.55:
		state_text = "EXPOSED"
		state_color = DropUi.SAFETY_ORANGE
	var chip_rect := Rect2(x + width + 14.0, y - 8.0, 108.0, 24.0)
	draw_rect(chip_rect, Color(DropUi.VOID, 0.75))
	draw_rect(chip_rect, Color(state_color, 0.85), false, 1.0)
	_text(chip_rect.position + Vector2(8, 16), state_text, state_color)


func _dashed_rect(box: Rect2, tint: Color, width: float, dash: float, gap: float) -> void:
	_dashed_line(box.position, Vector2(box.end.x, box.position.y), tint, width, dash, gap)
	_dashed_line(Vector2(box.end.x, box.position.y), box.end, tint, width, dash, gap)
	_dashed_line(box.end, Vector2(box.position.x, box.end.y), tint, width, dash, gap)
	_dashed_line(Vector2(box.position.x, box.end.y), box.position, tint, width, dash, gap)


func _dashed_line(from: Vector2, to: Vector2, tint: Color, width: float, dash: float, gap: float) -> void:
	var length := from.distance_to(to)
	if length <= 0.01:
		return
	var direction := (to - from) / length
	var travelled := 0.0
	while travelled < length:
		var end := minf(travelled + dash, length)
		draw_line(from + direction * travelled, from + direction * end, tint, width)
		travelled = end + gap


# --- Quickhacks ------------------------------------------------------------------

func _draw_quickhacks() -> void:
	if hacks.is_empty():
		return
	var x := DropUi.HUD_MARGIN
	var y := 300.0
	if quick_rect.size.x > 0.0:
		x = quick_rect.position.x
		y = quick_rect.position.y + 14.0
	var width := 372.0
	_plate(Rect2(x - 6.0, y - 14.0, 190.0, 20.0))
	_text(Vector2(x, y), "QUICKHACKS  //  %02d" % hacks.size(), accent)
	y += 12.0
	var rows_fit := hacks.size()
	if quick_rect.size.y > 0.0:
		rows_fit = clampi(int((quick_rect.size.y - 26.0) / 54.0), 1, hacks.size())
	for i in rows_fit:
		var hack: Dictionary = hacks[i]
		var row := Rect2(x, y, width, 48.0)
		var state := StringName(hack.get("state", &"ready"))
		var line := accent
		match state:
			&"traced":
				line = DropUi.SIGNAL_RED
			&"cooling":
				line = DropUi.STEEL
		draw_rect(row, Color(DropUi.VOID, 0.66))
		draw_rect(row, Color(line, 0.5), false, 1.0)
		draw_rect(Rect2(row.position, Vector2(3.0, row.size.y)), line)
		_text(row.position + Vector2(12, 30), DropUi.index_string(i + 1), DropUi.STEEL, 12)
		_draw_hack_icon(row.position + Vector2(44, 24), StringName(hack.get("icon", &"sight")), line)
		draw_string(DropUi.FONT_DISPLAY_SEMI, row.position + Vector2(70, 26), String(hack.get("name", "HACK")).to_upper(),
			HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(22), DropUi.BONE)
		_text(row.position + Vector2(70, 40), "%02d BW" % int(hack.get("cost", 1)), DropUi.STEEL, 10, false)
		var chip_label := "READY"
		match state:
			&"traced":
				chip_label = "TRACED"
			&"cooling":
				chip_label = "COOLING"
		var chip_width := DropUi.FONT_MONO_BOLD.get_string_size(chip_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 14.0
		var chip := Rect2(row.end.x - chip_width - 10.0, row.position.y + 15.0, chip_width, 18.0)
		draw_rect(chip, Color(line, 0.16))
		draw_rect(chip, Color(line, 0.85), false, 1.0)
		_text(chip.position + Vector2(7, 13), chip_label, line, 10)
		y += 54.0
	if hacks.size() > rows_fit:
		_text(Vector2(x, y + 4.0), "+%02d MORE  //  DECK" % (hacks.size() - rows_fit),
				Color(DropUi.STEEL, 0.9), 10, false)


func _draw_hack_icon(at: Vector2, icon: StringName, tint: Color) -> void:
	draw_rect(Rect2(at - Vector2(12, 12), Vector2(24, 24)), Color(DropUi.VOID, 0.9))
	draw_rect(Rect2(at - Vector2(12, 12), Vector2(24, 24)), Color(tint, 0.6), false, 1.0)
	match icon:
		&"deck":
			draw_rect(Rect2(at - Vector2(8, 5), Vector2(16, 10)), tint, false, 1.5)
			draw_line(at + Vector2(-5, 5), at + Vector2(5, 5), tint, 1.0)
		&"tablet":
			draw_rect(Rect2(at - Vector2(6, 9), Vector2(12, 18)), tint, false, 1.5)
			draw_line(at + Vector2(-3, 4), at + Vector2(3, 4), Color(tint, 0.7), 1.0)
		&"camera":
			draw_arc(at, 7.0, 0.0, TAU, 18, tint, 1.5, true)
			draw_circle(at, 2.5, tint)
		&"grid":
			for i in 3:
				draw_line(at + Vector2(-8, -6 + i * 6), at + Vector2(8, -6 + i * 6), tint, 1.0)
			draw_line(at + Vector2(0, -8), at + Vector2(0, 8), Color(tint, 0.8), 1.0)
		_:
			# cyber sight: an eye made of two arcs and a pupil
			draw_arc(at, 8.0, PI + 0.5, TAU - 0.5, 16, tint, 1.5, true)
			draw_arc(at, 8.0, 0.5, PI - 0.5, 16, tint, 1.5, true)
			draw_circle(at, 2.5, tint)


# --- Scan target -----------------------------------------------------------------

func _draw_target() -> void:
	if not show_target:
		return
	var width := 396.0
	var x := size.x - DropUi.HUD_MARGIN - width
	var y := 300.0
	if scan_rect.size.x > 0.0:
		width = scan_rect.size.x
		x = scan_rect.position.x
		y = scan_rect.position.y + 10.0
	_plate(Rect2(x - 6.0, y - 14.0, 150.0, 20.0))
	_text(Vector2(x, y), "SCAN TARGET", accent)
	y += 10.0
	var panel := Rect2(x, y, width, 188.0)
	draw_rect(panel, Color(DropUi.VOID, 0.7))
	draw_rect(panel, Color(accent, 0.45), false, 1.0)
	if target.is_empty():
		_text(panel.position + Vector2(14, 30), "NO TARGET  //  LOOK TO SCAN", DropUi.BONE, 11, false)
		_text(panel.position + Vector2(14, 50), "cyber sight needs line of sight", DropUi.STEEL, 10, false)
		return
	draw_string(DropUi.FONT_DISPLAY_SEMI, panel.position + Vector2(14, 34), String(target.get("name", "UNKNOWN")).to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(28), DropUi.BONE)
	_text(panel.position + Vector2(14, 54), String(target.get("archetype", "")), accent)
	_text(panel.position + Vector2(14, 70), "%s  //  %s" % [String(target.get("affiliation", "")),
		String(target.get("range", ""))], DropUi.BONE, 11, false)
	var abilities: Array = target.get("abilities", [])
	var line_y := 96.0
	for ability in abilities:
		_text(panel.position + Vector2(14, line_y), "▸  %s" % String(ability), DropUi.BONE, 11, false)
		line_y += 18.0
	var status := "LOGGED" if target.get("logged", false) else "UNLOGGED"
	_text(panel.position + Vector2(14, 176), status, DropUi.ACID if target.get("logged", false) else DropUi.STEEL, 10)
	if target.has("resist"):
		_text(panel.end - Vector2(120, 8), "RESIST  %s" % String(target.resist), DropUi.STEEL, 10, false)


# --- Keycap prompts --------------------------------------------------------------

func _draw_prompts() -> void:
	if prompts.is_empty():
		return
	var x := size.x - DropUi.HUD_MARGIN
	var y := size.y - 236.0
	if prompt_rect.size.x > 0.0:
		x = prompt_rect.end.x
		y = prompt_rect.position.y + 16.0
	for i in range(prompts.size() - 1, -1, -1):
		var prompt: Dictionary = prompts[i]
		var label := String(prompt.get("label", "")).to_upper()
		var key_text := String(prompt.get("key", ""))
		var label_width := DropUi.FONT_MONO_BOLD.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		x -= label_width
		_text(Vector2(x, y), label, DropUi.BONE, 12)
		x -= 8.0
		var key_width := maxf(20.0, DropUi.FONT_MONO_BOLD.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12.0)
		x -= key_width
		var cap := Rect2(x, y - 15.0, key_width, 20.0)
		draw_rect(cap, Color(DropUi.VOID, 0.85))
		draw_rect(cap, Color(accent, 0.9), false, 1.0)
		_text(cap.position + Vector2(6, 14), key_text, accent, 12)
		x -= 26.0


# --- Lock-on wireframe -----------------------------------------------------------

func _draw_lock() -> void:
	if not lock_visible or lock_size <= 0.0:
		return
	var size_px := lock_size
	var centre := lock_screen
	var half := size_px * 0.5
	var corner := size_px * 0.22
	var tint := accent
	# four corner brackets
	for sign_x: float in [-1.0, 1.0]:
		for sign_y: float in [-1.0, 1.0]:
			var point := centre + Vector2(half * sign_x, half * sign_y)
			draw_line(point, point + Vector2(-corner * sign_x, 0), tint, 2.0)
			draw_line(point, point + Vector2(0, -corner * sign_y), tint, 2.0)
	# rotating reticle ticks
	for i in 4:
		var angle := _pulse * 0.8 + TAU * float(i) / 4.0
		var inner := half * 1.08
		var outer := half * 1.2
		draw_line(centre + Vector2(cos(angle), sin(angle)) * inner, centre + Vector2(cos(angle), sin(angle)) * outer,
			Color(tint, 0.7), 1.0)
	_text(centre + Vector2(-half, -half - 8.0), "LOCK", tint, 10)
	if target.has("range"):
		_text(centre + Vector2(half - 40.0, -half - 8.0), String(target.range), Color(tint, 0.95), 10, false)
	# scan sweep
	draw_line(centre + Vector2(-half, half * sin(_pulse * 1.7) * 0.9), centre + Vector2(half, half * sin(_pulse * 1.7) * 0.9),
		Color(tint, 0.28), 1.0)
