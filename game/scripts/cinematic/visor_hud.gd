## The runner's HUD, drawn as though the camera were behind their visor.
##
## Two skins, driven by the selected CharacterDefinition: Killshot's optics are a hard-edged
## technical frame in ice blue with a pitch ladder and a data rail; Sentinel's are an arched lens
## with the red face glyph as a watermark and acid tick marks around a rotating ring. Both follow
## the SECTOR 44 HUD rules in the style guide: 40 px margins, 16 px grid, mono microtext, acid for
## what matters, and the CONTAINED state colouring from effects.gif.
class_name VisorHud
extends Control

const VIGNETTE_SHADER := preload("res://ui/shaders/visor_overlay.gdshader")
const CROSSHAIR := preload("res://scripts/ui/crosshair.gd")

const KILLSHOT_LINE := Color("#8DC1EC")
const SENTINEL_LINE := Color("#5C6BFF")
const ACID := Color("#C8FF1E")
const CYAN := Color("#22E0D6")
const RED := Color("#E02A33")
const BONE := Color("#E6E8E3")
const STEEL := Color("#8E9499")
const VOID := Color("#0A0B0D")
const CONTAINED := Color("#EDDD5C")
const CONTAINED_EDGE := Color("#F2B33D")
const CONTAINED_FILL := Color("#120F0A")
const GLITCH_MAGENTA := Color("#FF1E9E")
const GLITCH_CYAN := Color("#22E0D6")

## corner: 0 top-left, 1 top-right, 2 bottom-left, 3 bottom-right, 4 bottom-centre
const LAYOUT := [
	["mission", &"MicroAccent", ACID, 0, Vector2(40, 40), Vector2(760, 20)],
	["mission_sub", &"Micro", STEEL, 0, Vector2(40, 56), Vector2(760, 20)],
	["altitude", &"Micro", BONE, 1, Vector2(-260, 40), Vector2(260, 20)],
	["wind", &"Micro", BONE, 1, Vector2(-260, 56), Vector2(260, 20)],
	["link", &"Micro", STEEL, 1, Vector2(-260, 72), Vector2(260, 20)],
	["runner", &"Index", BONE, 2, Vector2(52, -140), Vector2(540, 22)],
	["vitals", &"Micro", BONE, 2, Vector2(76, -110), Vector2(240, 20)],
	["vitals_state", &"Micro", CONTAINED, 2, Vector2(232, -110), Vector2(160, 20)],
	["weapon", &"Micro", STEEL, 3, Vector2(-420, -110), Vector2(420, 20)],
	["ammo", &"Subheading", BONE, 3, Vector2(-200, -96), Vector2(200, 56)],
	["jumpmaster", &"Micro", ACID, 3, Vector2(-420, -140), Vector2(420, 20)],
	["prompt", &"Micro", STEEL, 4, Vector2(0, -44), Vector2(900, 22)],
]

var definition: CharacterDefinition
var phase: StringName = &"intake"
var skin: StringName = &"killshot"

var _line := KILLSHOT_LINE
var _accent := ACID
var _glass: ColorRect
var _crosshair: Control
var _labels: Dictionary = {}
var _marks: Array[Label] = []
var _clock := 0.0
var _glitch := 0.0
var _next_glitch := 3.2
var _spread := 0.0
var _health := 0.98
var _shield := 0.74
var _glass_strength := 0.0
var _reveal := 0.0
var _flash := 0.0
var _player: ThirdPersonCharacter
var _dive_active := false
var _dive_speed := 0.0
var _dive_terminal := 78.0
var _dive_altitude := 0.0
var _zone_screen := Vector2.ZERO
var _zone_on_screen := false
## True from the first frame the landing zone is being tracked: the bracket and the "LZ 0000 M"
## readout are on the visor from then on, which is the fall's "indicated at the frame edge".
var _zone_tracked := false
var _zone_distance := 0.0
var _flare_ready := false
var _flare_active := false
var _impact := 0.0


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	resized.connect(_layout)
	_layout()


## Point the HUD at a runner definition: this is what makes the two visors different.
func setup(target: CharacterDefinition) -> void:
	definition = target
	skin = target.id if target != null and target.id in [&"killshot", &"sentinel"] else &"killshot"
	_line = KILLSHOT_LINE if skin == &"killshot" else SENTINEL_LINE
	_accent = ACID
	var glass := _glass.material as ShaderMaterial
	glass.set_shader_parameter(&"tint", _line)
	glass.set_shader_parameter(&"vignette", 0.72 if skin == &"sentinel" else 0.6)
	glass.set_shader_parameter(&"scan_strength", 0.05 if skin == &"sentinel" else 0.08)
	glass.set_shader_parameter(&"aperture", 0.82 if skin == &"sentinel" else 0.9)
	if target:
		_label(&"runner").text = "%s  //  %s" % [target.display_name, target.role]
		_label(&"weapon").text = target.weapons[target.weapons.size() - 1] if target.weapons.size() > 0 else "UNARMED"
		_label(&"mission").text = "// MISSION  -  RETRIEVE  C-1"
		_label(&"mission_sub").text = "SECTOR 07  //  ISLE OF DIR  //  DROP 01"
	for mark in _marks:
		mark.visible = skin == &"sentinel"
	_crosshair.set(&"spread", 0.0)
	queue_redraw()


func set_phase(next: StringName) -> void:
	phase = next
	_flash = 1.0
	_start_glitch(0.14)
	_dive_active = next in [&"dive", &"flare"]
	match phase:
		&"bay":
			_label(&"prompt").text = "DROP BAY  //  RAMP OPEN"
		&"edge":
			_label(&"prompt").text = "WALK TO THE RAMP  //  JUMP TO DEPLOY"
			_label(&"wind").modulate = BONE
		&"dive":
			_label(&"wind").modulate = ACID
			_label(&"prompt").text = "JUMPMASTER  //  GO   -   HOLD FLARE TO BRAKE"
		&"flare":
			_label(&"wind").modulate = ACID
			_label(&"prompt").text = "AIR BRAKE  //  FEET DOWN"
		&"landed":
			_label(&"prompt").text = "SIGNAL  LOCKED  //  MOVE OUT"
	queue_redraw()


## The fall's own readout: speed, the speed the suit converges on, and height above the ground.
## Drawn as ticks in the visor rather than a HUD bar, so it reads as instrumentation the suit has
## and not as a game overlay.
func set_fall(speed: float, terminal: float, altitude: float) -> void:
	_dive_speed = speed
	_dive_terminal = maxf(terminal, 1.0)
	_dive_altitude = altitude
	_label(&"altitude").text = "ALT  %05.0f M" % altitude
	_label(&"wind").text = "VEL  %03.0f M/S" % speed
	_label(&"link").text = "LZ  %04.0f M" % _zone_distance
	_spread = clampf(speed / _dive_terminal, 0.0, 1.0)


## Where the landing zone sits on screen, and how far away it is. The bracket is clamped to the
## frame so it always says which way to steer, even when the marker is out of view.
func set_zone(distance: float, screen: Vector2, on_screen: bool) -> void:
	_zone_distance = distance
	_zone_screen = screen
	_zone_on_screen = on_screen
	_zone_tracked = true


## True when the frame carries the landing-zone bracket. During the fall this is the "the objective
## is on screen or indicated at the frame edge" half of the landing readability rule: the bracket is
## clamped to the frame and always shows the bearing, in acid while the zone is in view and in the
## CONTAINED amber when it is not.
func zone_indicated() -> bool:
	return _zone_tracked


func set_flare(ready: bool, active: bool) -> void:
	_flare_ready = ready
	_flare_active = active


## Impact telegraph: 0..1 over a hard landing, drawn as a full-frame red edge.
func set_impact(amount: float) -> void:
	_impact = clampf(amount, 0.0, 1.0)


func set_prompt(text: String) -> void:
	_label(&"prompt").text = text


## After the handoff the vitals read the live controller instead of the scripted numbers.
func bind_player(target: ThirdPersonCharacter) -> void:
	_player = target


func set_readout(altitude_m: float, wind_ms: float, link := "LINK  NOMINAL") -> void:
	_label(&"altitude").text = "ALT  %05.0f M" % altitude_m
	_label(&"wind").text = "WIND  %03.0f M/S" % wind_ms
	_label(&"link").text = link
	# The reticle opens with airspeed, as in the in-game HUD spec.
	_spread = clampf(wind_ms / 52.0, 0.0, 1.0)


func _start_glitch(seconds: float) -> void:
	_glitch = seconds


## Glass strength also fades the whole overlay: the readouts belong to the visor beat, and the
## cinematic camera outside the helmet should not carry them.
func set_glass(alpha: float) -> void:
	_glass_strength = alpha
	modulate.a = clampf(alpha * 1.6, 0.0, 1.0)


func flash() -> void:
	_flash = 1.0


func _process(delta: float) -> void:
	var viewport_size := get_viewport_rect().size
	if size.distance_to(viewport_size) > 0.5:
		size = viewport_size
		position = Vector2.ZERO
		_layout()
	_clock += delta
	_flash = maxf(_flash - delta * 3.4, 0.0)
	_reveal = minf(_reveal + delta * 1.6, 1.0)
	_glitch = maxf(_glitch - delta, 0.0)
	_next_glitch -= delta
	if _next_glitch <= 0.0:
		_start_glitch(0.14)
		_next_glitch = 2.6 + fmod(_clock * 7.31, 2.2)
	_crosshair.set(&"spread", _spread)
	(_glass.material as ShaderMaterial).set_shader_parameter(&"speed",
			clampf(_dive_speed / 78.0, 0.0, 1.0) if _dive_active else 0.0)
	(_glass.material as ShaderMaterial).set_shader_parameter(&"strength", _glass_strength)
	if _player != null and is_instance_valid(_player):
		_label(&"wind").text = "MOVE  %03.1f M/S" % _player.get_horizontal_speed()
	_label(&"vitals").text = "VITALS  %d%%" % int(round(_health * 100.0))
	_label(&"vitals_state").modulate = Color(CONTAINED, 0.72 + 0.28 * sin(_clock * 2.4))
	_label(&"jumpmaster").modulate = Color(ACID, 0.6 + 0.4 * sin(_clock * (7.0 if phase != &"intake" else 2.6)))
	queue_redraw()


func _draw() -> void:
	if size.x < 2.0:
		return
	_draw_backing(Rect2(Vector2(28.0, 32.0), Vector2(420.0, 52.0)))
	_draw_backing(Rect2(Vector2(size.x - 300.0, 32.0), Vector2(272.0, 52.0)))
	_draw_state_panel()
	var margin := 40.0
	var alpha := 1.0 - _flash * 0.6
	var shift := Vector2.ZERO
	if _glitch > 0.0:
		shift = Vector2(sin(_clock * 91.0) * 12.0, 0.0)
	draw_set_transform(shift + Vector2(-4.0, 0.0))
	if skin == &"sentinel":
		_draw_sentinel(margin, alpha)
	else:
		_draw_killshot(margin, alpha)
	_draw_vitals()
	draw_set_transform(Vector2.ZERO)
	if _dive_active or phase == &"edge":
		_draw_fall_instruments(margin)
	if _impact > 0.001:
		_draw_impact()
	if _glitch > 0.0:
		# 140 ms RGB split on the frame, magenta and cyan ghosts, per the style guide's motion rules.
		draw_set_transform(shift + Vector2(-8.0, 0.0))
		_draw_frame_edges(Color(GLITCH_MAGENTA, 0.35))
		draw_set_transform(shift + Vector2(8.0, 0.0))
		_draw_frame_edges(Color(GLITCH_CYAN, 0.3))
		draw_set_transform(Vector2.ZERO)


# --- Killshot: optics frame, pitch ladder, data rail ------------------------

func _draw_killshot(margin: float, alpha: float) -> void:
	var line := Color(_line, 0.55 * _reveal * alpha)
	var dim := Color(_line, 0.22 * _reveal)
	var top := margin * 1.7
	var bottom := size.y - margin * 2.1
	var left := margin * 1.5
	var right := size.x - margin * 1.5
	var chamfer := 46.0
	var points := PackedVector2Array([
		Vector2(left, top), Vector2(right - chamfer, top), Vector2(right, top + chamfer),
		Vector2(right, bottom), Vector2(left + chamfer, bottom), Vector2(left, bottom - chamfer),
		Vector2(left, top),
	])
	draw_polyline(points, line, 2.0, true)
	var arm := 74.0
	for corner in [[left, top, 1.0, 1.0], [right, top, -1.0, 1.0], [left, bottom, 1.0, -1.0], [right, bottom, -1.0, -1.0]]:
		var x: float = corner[0]
		var y: float = corner[1]
		var sx: float = corner[2]
		var sy: float = corner[3]
		draw_line(Vector2(x + sx * 14.0, y + sy * 14.0), Vector2(x + sx * arm, y + sy * 14.0), _lift(line, 1.6), 3.0)
		draw_line(Vector2(x + sx * 14.0, y + sy * 14.0), Vector2(x + sx * 14.0, y + sy * arm), _lift(line, 1.6), 3.0)
	var mid := size.y * 0.5
	for i in 9:
		var y := mid + (float(i) - 4.0) * 46.0
		var long := i % 2 == 0
		draw_line(Vector2(left + 26.0, y), Vector2(left + 26.0 + (34.0 if long else 18.0), y), dim, 2.0)
	draw_line(Vector2(left + 26.0, mid), Vector2(left + 150.0, mid), Color(dim, 0.6), 2.0)
	var rail_x := right - 34.0
	draw_line(Vector2(rail_x, top + 120.0), Vector2(rail_x, bottom - 120.0), dim, 2.0)
	for i in 24:
		var y := top + 132.0 + float(i) * 30.0
		if y > bottom - 132.0:
			break
		draw_line(Vector2(rail_x - (16.0 if i % 4 == 0 else 9.0), y), Vector2(rail_x, y), dim, 2.0)
	var load := 0.42 + 0.06 * sin(_clock * 1.7)
	draw_rect(Rect2(rail_x + 8.0, bottom - 210.0, 6.0, 180.0), Color(_line, 0.16))
	draw_rect(Rect2(rail_x + 8.0, bottom - 30.0 - 180.0 * load, 6.0, 180.0 * load),
			Color(_accent, 0.7 * _reveal))
	for i in 26:
		var x := left + 70.0 + float(i) * 34.0
		draw_line(Vector2(x, top + 18.0), Vector2(x, top + 18.0 + (10.0 if i % 5 == 0 else 5.0)),
				Color(line, 0.7), 1.5)


# --- Sentinel: arched lens, glyph ring, acid ticks ---------------------------

func _draw_sentinel(margin: float, alpha: float) -> void:
	var line := Color(_line, 0.5 * _reveal * alpha)
	var dim := Color(_line, 0.2 * _reveal)
	var centre := Vector2(size.x * 0.5, size.y * 0.5)
	var glyph_font := get_theme_font(&"font", &"Label")
	draw_string(glyph_font, centre + Vector2(-110, 74), "丰", HORIZONTAL_ALIGNMENT_CENTER, 220, 190,
			Color(RED, 0.15 * _reveal))
	var arch := PackedVector2Array()
	var lower := PackedVector2Array()
	var steps := 72
	for i in steps + 1:
		var t := float(i) / float(steps)
		arch.append(centre + Vector2(-cos(PI * (1.0 - t)) * size.x * 0.42, -sin(PI * (1.0 - t)) * size.y * 0.44))
		lower.append(centre + Vector2(cos(PI * t) * size.x * 0.35, sin(PI * t) * size.y * 0.36))
	draw_polyline(arch, line, 2.0, true)
	draw_polyline(lower, Color(line, 0.7), 1.5, true)
	var radius := size.y * 0.27
	for i in 14:
		var start := TAU * float(i) / 14.0 + _clock * 0.05
		draw_arc(centre, radius, start, start + 0.24, 24, dim, 3.0, true)
	for i in 44:
		var a := TAU * float(i) / 44.0 - _clock * 0.12
		var inner := radius + 12.0
		var outer := radius + (26.0 if i % 11 == 0 else 17.0)
		var colour := _accent if i % 11 == 0 else dim
		draw_line(centre + Vector2(cos(a), sin(a)) * inner, centre + Vector2(cos(a), sin(a)) * outer,
				Color(colour, 0.5 * _reveal), 2.0)
	draw_arc(Vector2(size.x * 0.5, size.y * 1.04), size.x * 0.46, PI * 1.12, PI * 1.52, 48,
			Color(line, 0.8), 2.0)
	draw_arc(Vector2(size.x * 0.5, -size.y * 0.04), size.x * 0.46, PI * 0.48, PI * 0.88, 48,
			Color(line, 0.8), 2.0)


## The fall's instrumentation: a velocity ladder, the landing-zone bracket and the flare tell.
func _draw_fall_instruments(margin: float) -> void:
	var font := get_theme_font(&"font", &"Label")
	var x := margin * 1.5 + 26.0
	var bottom := size.y * 0.68
	var rail := size.y * 0.24
	var max_speed := 90.0
	var dim := Color(_line, 0.30)
	draw_line(Vector2(x, bottom - rail), Vector2(x, bottom), dim, 2.0)
	for i in 10:
		var speed := float(i) * 10.0
		var y := bottom - rail * (speed / max_speed)
		var long := i % 3 == 0
		draw_line(Vector2(x - (18.0 if long else 9.0), y), Vector2(x, y), dim, 2.0)
		if long:
			draw_string(font, Vector2(x - 52.0, y + 5.0), "%d" % int(speed),
					HORIZONTAL_ALIGNMENT_RIGHT, 30.0, 13, Color(dim, 0.9))
	var ratio := clampf(_dive_speed / max_speed, 0.0, 1.0)
	var speed_y := bottom - rail * ratio
	var fill := CONTAINED if _flare_active else ACID
	draw_rect(Rect2(x + 6.0, speed_y, 5.0, bottom - speed_y), Color(fill, 0.85))
	draw_line(Vector2(x - 4.0, speed_y), Vector2(x + 16.0, speed_y), fill, 2.0)
	# The speed the suit converges on, so the player can see the ceiling they are pushing against.
	var terminal_y := bottom - rail * clampf(_dive_terminal / max_speed, 0.0, 1.0)
	for i in 5:
		draw_rect(Rect2(x + 2.0 + float(i) * 3.0, terminal_y - 1.0, 2.0, 2.0), Color(dim, 0.8))
	draw_string(font, Vector2(x - 52.0, bottom - rail - 12.0), "V/S", HORIZONTAL_ALIGNMENT_RIGHT,
			30.0, 12, Color(dim, 0.9))

	# Landing zone bracket: a diamond that clamps to the frame, so it always shows the bearing.
	if _zone_distance > 0.5:
		var inner := Rect2(Vector2(margin * 2.0, margin * 2.4),
				size - Vector2(margin * 4.0, margin * 5.0))
		var at := Vector2(clampf(_zone_screen.x, inner.position.x, inner.end.x),
				clampf(_zone_screen.y, inner.position.y, inner.end.y))
		var tint := Color(ACID if _zone_on_screen else CONTAINED, 0.9)
		var arm := 13.0
		var diamond := PackedVector2Array([
			at + Vector2(0.0, -arm), at + Vector2(arm, 0.0), at + Vector2(0.0, arm),
			at + Vector2(-arm, 0.0), at + Vector2(0.0, -arm),
		])
		draw_polyline(diamond, tint, 2.0, true)
		draw_line(at + Vector2(-arm * 0.5, 0.0), at + Vector2(arm * 0.5, 0.0), Color(tint, 0.5), 1.0)
		if not _zone_on_screen:
			var to_centre := (size * 0.5 - at).normalized()
			draw_line(at, at + to_centre * 12.0, tint, 2.0)
		draw_string(font, at + Vector2(18.0, 5.0), "LZ  %d" % int(_zone_distance),
				HORIZONTAL_ALIGNMENT_LEFT, 120.0, 13, tint)

	if _flare_ready or _flare_active:
		var centre := Vector2(size.x * 0.5, size.y - margin * 2.1)
		var width := 210.0
		var box := Rect2(centre + Vector2(-width * 0.5, -20.0), Vector2(width, 24.0))
		var edge := CONTAINED if _flare_active else ACID
		draw_rect(box, Color(CONTAINED_FILL if _flare_active else VOID, 0.55))
		draw_rect(Rect2(box.position, Vector2(box.size.x, 1.0)), Color(edge, 0.9))
		draw_string(font, box.position + Vector2(0.0, 17.0),
				"FLARE ACTIVE" if _flare_active else "FLARE   [SPACE]", HORIZONTAL_ALIGNMENT_CENTER,
				width, 14, edge)


func _draw_impact() -> void:
	var edge := Color(RED, 0.16 + 0.34 * _impact)
	var thickness := 6.0 + 14.0 * _impact
	draw_rect(Rect2(0.0, 0.0, size.x, thickness), edge)
	draw_rect(Rect2(0.0, size.y - thickness, size.x, thickness), edge)
	draw_rect(Rect2(0.0, 0.0, thickness, size.y), edge)
	draw_rect(Rect2(size.x - thickness, 0.0, thickness, size.y), edge)


## Outer frame only, in an arbitrary colour: the glitch layer draws magenta and cyan ghosts of it.
func _draw_frame_edges(tint: Color) -> void:
	var margin := 40.0
	var top := margin * 1.7
	var bottom := size.y - margin * 2.1
	var left := margin * 1.5
	var right := size.x - margin * 1.5
	var chamfer := 46.0
	if skin == &"sentinel":
		var centre := Vector2(size.x * 0.5, size.y * 0.5)
		var arch := PackedVector2Array()
		for i in 49:
			var t := float(i) / 48.0
			arch.append(centre + Vector2(-cos(PI * (1.0 - t)) * size.x * 0.42,
					-sin(PI * (1.0 - t)) * size.y * 0.44))
		draw_polyline(arch, tint, 2.0, true)
		return
	var points := PackedVector2Array([
		Vector2(left, top), Vector2(right - chamfer, top), Vector2(right, top + chamfer),
		Vector2(right, bottom), Vector2(left + chamfer, bottom), Vector2(left, bottom - chamfer),
		Vector2(left, top),
	])
	draw_polyline(points, tint, 2.0, true)


## CONTAINED state panel from effects.gif: chamfered void plate, amber hairline, live sine wave.
func _draw_state_panel() -> void:
	var panel := Rect2(Vector2(24.0, size.y - 156.0), Vector2(392.0, 122.0))
	var chamfer := 16.0
	var points := PackedVector2Array([
		panel.position + Vector2(0, 0),
		panel.position + Vector2(panel.size.x - chamfer, 0),
		panel.position + Vector2(panel.size.x, chamfer),
		panel.position + Vector2(panel.size.x, panel.size.y),
		panel.position + Vector2(chamfer, panel.size.y),
		panel.position + Vector2(0, panel.size.y - chamfer),
	])
	var fill := PackedColorArray([Color(CONTAINED_FILL, 0.86), Color(CONTAINED_FILL, 0.86),
			Color(CONTAINED_FILL, 0.86), Color(CONTAINED_FILL, 0.86), Color(CONTAINED_FILL, 0.86),
			Color(CONTAINED_FILL, 0.86)])
	draw_polygon(points, fill)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, Color(CONTAINED, 0.55), 1.0, true)
	# The wave itself: 1.2 s period, clipped inside the plate.
	var baseline := panel.position.y + panel.size.y - 14.0
	var wave := PackedVector2Array()
	for i in 48:
		var t := float(i) / 47.0
		var x := panel.position.x + 12.0 + t * (panel.size.x - 24.0)
		var y := baseline - 7.0 + sin(t * TAU * 2.2 + _clock * 5.2) * 5.0
		wave.append(Vector2(x, y))
	draw_polyline(wave, Color(CONTAINED_EDGE, 0.5), 1.5, true)


## Soft void backing behind a corner of text so mono microtext reads over bright fog.
func _draw_backing(rect: Rect2) -> void:
	draw_rect(rect, Color(VOID, 0.34))


## Shared vitals block: runner chip, health and shield bars (12 px and 5 px, flat, square-ended).
func _draw_vitals() -> void:
	var origin := Vector2(40.0, size.y - 84.0)
	var chip := Rect2(origin, Vector2(6.0, 22.0))
	draw_rect(chip, definition.primary_color if definition else RED)
	draw_rect(Rect2(origin + Vector2(16.0, 6.0), Vector2(190.0, 12.0)), Color("#1C1E21"))
	draw_rect(Rect2(origin + Vector2(16.0, 6.0), Vector2(190.0 * _health, 12.0)),
			Color(ACID if skin == &"sentinel" else Color("#C8FF1E")))
	draw_rect(Rect2(origin + Vector2(16.0, 24.0), Vector2(190.0, 5.0)), Color("#1C1E21"))
	draw_rect(Rect2(origin + Vector2(16.0, 24.0), Vector2(190.0 * _shield, 5.0)), CYAN)


# --- Node tree -------------------------------------------------------------

func _build() -> void:
	_glass = ColorRect.new()
	_glass.set_anchors_preset(PRESET_FULL_RECT)
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := ShaderMaterial.new()
	shader.shader = VIGNETTE_SHADER
	_glass.material = shader
	_glass.z_index = -1
	add_child(_glass)

	_crosshair = CROSSHAIR.new()
	_crosshair.name = "Crosshair"
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.size = Vector2(80, 80)
	add_child(_crosshair)

	for spec in LAYOUT:
		var label := Label.new()
		label.name = spec[0]
		label.theme_type_variation = spec[1]
		label.add_theme_color_override(&"font_color", spec[2])
		label.add_theme_color_override(&"font_shadow_color", Color(VOID, 0.75))
		label.add_theme_constant_override(&"shadow_offset_x", 1)
		label.add_theme_constant_override(&"shadow_offset_y", 1)
		label.add_theme_constant_override(&"shadow_outline_size", 3)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.clip_text = true
		add_child(label)
		_labels[spec[0]] = label

	_label(&"mission").text = "// MISSION  -  RETRIEVE  C-1"
	_label(&"mission_sub").text = "SECTOR 07  //  ISLE OF DIR  //  DROP 01"
	_label(&"altitude").text = "ALT  00320 M"
	_label(&"wind").text = "WIND  046 M/S"
	_label(&"link").text = "LINK  NOMINAL"
	_label(&"runner").text = "KILLSHOT  //  ASSAULT"
	_label(&"vitals").text = "VITALS  98%"
	_label(&"vitals_state").text = "CONTAINED"
	_label(&"weapon").text = "RIFLE // QDC LONGARM"
	_label(&"ammo").add_theme_font_size_override(&"font_size", 56)
	_label(&"ammo").text = "30 / 120"
	_label(&"jumpmaster").text = "JUMPMASTER  //  GREEN"
	_label(&"prompt").text = "ESC   SKIP TO JUMP"

	for i in 2:
		var mark := Label.new()
		mark.theme_type_variation = &"Micro"
		mark.add_theme_color_override(&"font_color", Color(ACID, 0.6))
		mark.text = ["ABD", "UESC"][i]
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mark)
		_marks.append(mark)


func _layout() -> void:
	var margin := 40.0
	for spec in LAYOUT:
		var label: Label = _labels[spec[0]]
		var corner: int = spec[3]
		var offset: Vector2 = spec[4]
		var box: Vector2 = spec[5]
		var at := Vector2.ZERO
		match corner:
			0:
				at = Vector2(margin, 0) + offset
			1:
				at = Vector2(size.x - margin, 0) + offset
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			2:
				at = Vector2(margin, size.y) + offset
			3:
				at = Vector2(size.x - margin, size.y) + offset
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			4:
				at = Vector2((size.x - box.x) * 0.5, size.y) + offset
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.position = at
		label.size = box
	_crosshair.position = size * 0.5 - _crosshair.size * 0.5
	for i in _marks.size():
		_marks[i].position = Vector2(size.x * 0.5 + size.y * 0.27 + 22.0,
				size.y * 0.5 - 40.0 + float(i) * 20.0)
		_marks[i].size = Vector2(80, 18)


func _label(key: StringName) -> Label:
	return _labels.get(key) as Label


func _lift(color: Color, factor: float) -> Color:
	return Color(minf(color.r * factor, 1.0), minf(color.g * factor, 1.0), minf(color.b * factor, 1.0), color.a)
