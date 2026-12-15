## The bandwidth bar: the top-centre strip that owns the player's attention while the sight is up.
## Segmented pool on the left of the read, the trace meter and the sector's alert state beside it,
## and the cast progress nested in the middle while a quickhack lands.
class_name BandwidthBar
extends Control

const SEGMENTS := 20

var sight: CyberSight
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(target: CyberSight) -> void:
	sight = target


func _process(delta: float) -> void:
	if sight == null:
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	if sight == null:
		return
	var font_display := load(HackKit.FONT_DISPLAY)
	var font_mono := load(HackKit.FONT_MONO)
	var width := 640.0
	var origin := Vector2((size.x - width) * 0.5, 36.0)
	# Label row: pool name on the left, trace and alert on the right.
	draw_string(font_mono, origin + Vector2(0, 0), "BANDWIDTH", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HackKit.BONE)
	var trace := sight.sector_trace()
	var alert := sight.sector_alert()
	draw_string(font_mono, origin + Vector2(width - 260, 0), "TRACE  %.2f" % trace, HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			HackKit.MAGENTA)
	draw_string(font_mono, origin + Vector2(width - 110, 0), HackTypes.alert_name(alert), HORIZONTAL_ALIGNMENT_LEFT,
			-1, 18, HackKit.SIGNAL_RED if alert > 0 else HackKit.STEEL)

	# Segmented pool.
	var segment_width := (width - (SEGMENTS - 1) * 3.0) / SEGMENTS
	var filled := sight.bandwidth_fraction()
	var lap := fmod(_t * 0.12, 1.0)
	for i in SEGMENTS:
		var rect := Rect2(origin + Vector2(i * (segment_width + 3.0), 8.0), Vector2(segment_width, 18.0))
		var portion := clampf(filled * SEGMENTS - i, 0.0, 1.0)
		draw_rect(rect, Color(HackKit.GRAPHITE, 0.9), true)
		if portion > 0.0:
			var colour := HackKit.CYAN if filled > 0.35 else HackKit.SAFETY_ORANGE
			if portion < 1.0:
				colour = colour.lerp(HackKit.VOID, 1.0 - portion)
			draw_rect(Rect2(rect.position, Vector2(rect.size.x * portion, rect.size.y)), colour, true)
		# A slow sweep across the filled pool so the bar reads as live, not static.
		var sweep_x := origin.x + lap * width
		if sweep_x >= rect.position.x and sweep_x <= rect.end.x:
			draw_rect(rect, Color(HackKit.BONE, 0.5), true)
	draw_rect(Rect2(origin + Vector2(0, 8.0), Vector2(width, 18.0)), Color(HackKit.STEEL, 0.35), false, 1.0)
	draw_string(font_mono, origin + Vector2(0, 48), "%03d / %03d" % [roundi(sight.bandwidth), roundi(sight.bandwidth_max)],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HackKit.BONE)

	# Cast progress: the read sits right where the eye already is.
	if sight.cast_hack:
		var progress := sight.cast_progress
		draw_rect(Rect2(origin + Vector2(0, 56.0), Vector2(width, 4.0)), Color(HackKit.GRAPHITE, 0.9), true)
		draw_rect(Rect2(origin + Vector2(0, 56.0), Vector2(width * progress, 4.0)), sight.cast_hack.colour, true)
		draw_string(font_display, origin + Vector2(width * 0.5 - 90, 92), sight.cast_hack.hack_name,
				HORIZONTAL_ALIGNMENT_CENTER, 180, 26, sight.cast_hack.colour)
		draw_string(font_mono, origin + Vector2(width * 0.5 - 90, 112), "%02d%%  //  LINK HELD" % roundi(progress * 100.0),
				HORIZONTAL_ALIGNMENT_CENTER, 180, 15, HackKit.STEEL)
	else:
		draw_string(font_mono, origin + Vector2(width * 0.5 - 130, 84), "%s" % ("SIGHT UP  //  X RELEASE TO STOW" if sight.active else ""),
				HORIZONTAL_ALIGNMENT_CENTER, 260, 15, Color(HackKit.STEEL, 0.8))
