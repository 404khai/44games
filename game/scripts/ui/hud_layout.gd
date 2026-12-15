## Where every HUD cluster sits, in one place. The HUD positions its elements from this table and the
## layout suite asserts the table is clean at every supported resolution and UI scale, so "nothing
## overlaps" is a property of the code rather than something a still has to prove by eye.
##
## Coordinates are the HUD's own virtual canvas (the `Scale` node's size), which is the viewport
## divided by the accessibility scale. The HUD caps that scale so the canvas never falls below the
## 1280x720 sheet this table is designed down to, which leaves one supported range —
## 1280x720 (MINIMAL on a 720p screen) to 2560x1440 (MINIMAL on a 4K screen) — and everything
## between. The bottom band is laid out as two side blocks with a corridor between them, and the
## centre column is fitted to that corridor instead of running under the vitals.
class_name HudLayout
extends RefCounted

## The HUD's reference canvas (style guide §6.1).
const CANVAS := Vector2(1920.0, 1080.0)
## The smallest sheet the table is designed for; `RunnerHud.apply_scale` caps the scale to keep it.
const MIN_CANVAS := Vector2(1280.0, 720.0)
const TOP := 24.0

var canvas: Vector2
var margin := 40.0
var tight := false
var cyber := false

var zone: Rect2
var state: Rect2
var objectives: Rect2
var compass: Rect2
var carry: Rect2
var vitals: Rect2
var belt: Rect2
var ammo: Rect2
var interact: Rect2
## The visor block and the scan panel (CAPY-47). They are two plates painted by one control, so they
## are reserved as two rects here and checked for overlap like every other cluster.
var visor: Rect2
var scan: Rect2
var extraction: Rect2
var subtitles: Rect2
var product: Rect2
# Neuromancer's overlay bands. They are in the same table as everything else because they are painted
# in the same space: the carry banner used to land on the bandwidth bar precisely because the overlay
# placed itself outside this table.
var cyber_band: Rect2
var cyber_scan: Rect2
var cyber_quick: Rect2
var cyber_prompt: Rect2


## The scale the sheet is actually drawn at: what the player asked for, capped so the virtual canvas
## never falls below `MIN_CANVAS`. Both the HUD and the layout suite call this, so "large" means the
## same thing to the code and to the test.
static func effective_scale(base: Vector2, requested: float) -> float:
	var fit := minf(base.x / MIN_CANVAS.x, base.y / MIN_CANVAS.y)
	return clampf(minf(requested, fit), 0.5, 1.6)


## `opts`: cyber (bool: Neuromancer's overlay is up), expanded (bool: objective log open),
## objectives (int: how many the mission has), zone_width (float: the top-left block's measured
## width).
static func build(view: Vector2, opts: Dictionary) -> HudLayout:
	var layout := HudLayout.new()
	layout._place(view, opts)
	return layout


func _place(view: Vector2, opts: Dictionary) -> void:
	canvas = view if view.x > 16.0 else CANVAS
	tight = canvas.x < 1680.0
	margin = 28.0 if tight else 40.0
	cyber = bool(opts.get("cyber", false))
	var zone_width: float = opts.get("zone_width", 452.0)
	var state_w := 300.0 if tight else 324.0
	var state_h := 112.0 if tight else 118.0

	zone = Rect2(margin, TOP, minf(zone_width, canvas.x * 0.40), 74.0)
	state = Rect2(canvas.x - margin - state_w, TOP, state_w, state_h)

	# The compass keeps the screen's centre while there is room for the tape there, and otherwise
	# centres itself in the span the zone block and the state panel leave free: a bearing tape
	# belongs where the eye is, but it never grows under a neighbour.
	var free_left := zone.end.x + 18.0
	var free_right := state.position.x - 18.0
	var centre := canvas.x * 0.5
	var compass_y := TOP + (30.0 if cyber else 0.0)
	var half := minf(360.0, minf(centre - free_left, free_right - centre))
	var compass_centre := centre
	if half < 150.0:
		compass_centre = (free_left + free_right) * 0.5
		half = clampf((free_right - free_left) * 0.5, 80.0, 360.0)
	compass = Rect2(compass_centre - half, compass_y, half * 2.0, 64.0)

	var objective_width := 330.0 if tight else 356.0
	# The carry banner sits in the span the zone block and the objective panel leave, so it can never
	# grow under the log at a small canvas.
	var top_left := zone.end.x + 12.0
	var top_right := canvas.x - margin - objective_width - 12.0
	var carry_w := minf(440.0, maxf(top_right - top_left, 120.0))
	var carry_x := clampf(compass_centre - carry_w * 0.5, top_left, top_right - carry_w)
	var carry_y := compass.end.y + 12.0
	# The bandwidth bar and the visibility meter own the strip under the compass on Neuromancer, so the
	# carry banner starts below them.
	cyber_band = Rect2(centre - 260.0, compass.end.y + 6.0, 440.0, 56.0)
	if cyber:
		carry_y = cyber_band.end.y + 10.0
	carry = Rect2(carry_x, carry_y, carry_w, 28.0)

	var objective_height := HudObjectives.height_for(int(opts.get("objectives", 0)),
			bool(opts.get("expanded", false)))
	objectives = Rect2(canvas.x - margin - objective_width, state.end.y + 12.0, objective_width,
			objective_height)
	# The scan readout sits below the tallest the log can ever be, so opening the log cannot cover it.
	var log_ceiling := HudObjectives.max_height()
	# The bottom band: two side blocks, then a corridor between them that the centre column lives in.
	var vitals_w := 380.0 if tight else 420.0
	var ammo_h := 146.0 if tight else 154.0
	var ammo_w := 300.0 if tight else 340.0
	vitals = Rect2(margin, canvas.y - margin - 118.0, vitals_w, 118.0)
	belt = Rect2(margin, vitals.position.y - 64.0, 208.0, 52.0)
	ammo = Rect2(canvas.x - margin - ammo_w, canvas.y - margin - ammo_h, ammo_w, ammo_h)

	var corridor_left := vitals.end.x + 16.0
	var corridor_right := ammo.position.x - 16.0
	var band_top := minf(vitals.position.y, ammo.position.y) - 8.0
	var half_corridor := minf(centre - corridor_left, corridor_right - centre)
	half_corridor = maxf(half_corridor, 60.0)

	product = Rect2(centre - 140.0, canvas.y - margin - 18.0, 280.0, 18.0)
	extraction = Rect2(centre - minf(280.0, half_corridor), product.position.y - 18.0 - 46.0,
			minf(560.0, half_corridor * 2.0), 46.0)
	# Subtitles sit above the whole bottom band, so a line of dialogue never lands on the vitals.
	var subtitle_h := 66.0
	subtitles = Rect2(centre - minf(380.0, half_corridor), band_top - subtitle_h,
			minf(760.0, half_corridor * 2.0), subtitle_h)

	# The visor block sits directly above the belt on the left: the suit's readouts belong with the
	# runner's own, and nothing else claims that column. The scan panel hangs in the right column
	# between the objective log's tallest state and the weapon, so opening the log cannot cover it and
	# it never grows down onto the ammo block; on a tight canvas it gives up rows instead.
	visor = Rect2(margin, belt.position.y - (118.0 if tight else 126.0), 320.0 if tight else 340.0,
			118.0 if tight else 126.0)
	var pulse_w := 330.0 if tight else 356.0
	var pulse_top := objectives.position.y + log_ceiling + 12.0
	var pulse_h := minf(300.0, ammo.position.y - 12.0 - pulse_top)
	scan = Rect2(canvas.x - margin - pulse_w, pulse_top, pulse_w, pulse_h)

	# The interact prompt lives between the carry banner and the subtitles, never on either.
	var interact_y := minf(canvas.y * 0.52, subtitles.position.y - 72.0)
	interact = Rect2(centre - 220.0, maxf(interact_y, carry.end.y + 24.0), 440.0, 64.0)

	# Neuromancer's three bands, placed last because two of them depend on where the sheet's column
	# and the centre stack ended up.
	var scan_w := 360.0 if tight else 396.0
	var scan_y := objectives.position.y + log_ceiling + 12.0
	var scan_h := clampf(ammo.position.y - scan_y - 60.0, 80.0, 200.0)
	cyber_scan = Rect2(canvas.x - margin - scan_w, scan_y, scan_w, scan_h)
	var quick_h := clampf(subtitles.position.y - 8.0 - cyber_scan.position.y, 60.0, 260.0)
	cyber_quick = Rect2(margin, cyber_scan.position.y, 340.0 if tight else 372.0, quick_h)
	cyber_prompt = Rect2(canvas.x - margin - 380.0, cyber_scan.end.y + 8.0, 380.0, 24.0)


## The map's panel on a given canvas. The suit's aperture is wider; the tablet is a slab in the
## hand, so it is narrower and stands taller in the frame.
static func map_panel(canvas: Vector2, mode: StringName) -> Rect2:
	var view := canvas if canvas.x > 16.0 else CANVAS
	var margin := 28.0 if view.x < 1680.0 else 40.0
	var size := Vector2(1180.0, 700.0) if mode != &"tablet" else Vector2(980.0, 700.0)
	var width := minf(size.x, view.x - margin * 2.0 - 48.0)
	var height := minf(size.y, view.y - margin * 2.0 - 48.0)
	return Rect2((view - Vector2(width, height)) * 0.5, Vector2(width, height))


## Every cluster the HUD paints, as named rects, in painting order. The layout suite walks this and
## the HUD itself uses the same names, so a rename cannot silently drop a cluster from the check.
func rects() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"id": "zone", "rect": zone},
		{"id": "state", "rect": state},
		{"id": "objectives", "rect": objectives},
		{"id": "compass", "rect": compass},
		{"id": "carry", "rect": carry},
		{"id": "vitals", "rect": vitals},
		{"id": "belt", "rect": belt},
		{"id": "ammo", "rect": ammo},
		{"id": "interact", "rect": interact},
		{"id": "extraction", "rect": extraction},
		{"id": "subtitles", "rect": subtitles},
		{"id": "product", "rect": product},
	]
	# The suit's two plates yield to the cyberdeck overlay: its scan list owns the right column and
	# its quick band owns the left, and a runner with the deck in his face is not reading his visor.
	if cyber:
		out.append_array([
			{"id": "cyber_band", "rect": cyber_band},
			{"id": "cyber_scan", "rect": cyber_scan},
			{"id": "cyber_quick", "rect": cyber_quick},
			{"id": "cyber_prompt", "rect": cyber_prompt},
		])
	else:
		out.append_array([
			{"id": "visor", "rect": visor},
			{"id": "scan", "rect": scan},
		])
	return out
