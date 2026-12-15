## Belt slots (§6.2 bottom-centre-left): medkits, ID chips and collectibles as four chamfered slots
## with count badges. Shapes are geometric per §7 (a + for meds, a cartridge for IDs, a diamond for
## collectibles) so slot reading never depends on colour.
class_name HudBelt
extends Control

const SLOT := 46.0
const GAP := 8.0
const SLOT_COUNT := 4

var items: Array = []:
	set(value):
		items = value
		queue_redraw()
var optic := DropUi.ACID
var selected := 0:
	set(value):
		selected = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SLOT_COUNT * SLOT + (SLOT_COUNT - 1) * GAP, SLOT)


func _draw() -> void:
	if DropSettings.high_contrast:
		draw_rect(Rect2(Vector2(-6, -6), size + Vector2(12, 12)), Color(DropUi.VOID, 0.2))
	for i in SLOT_COUNT:
		var origin := Vector2(i * (SLOT + GAP), 0.0)
		var box := Rect2(origin, Vector2(SLOT, SLOT))
		var fill := Color(DropUi.VOID, 0.78)
		draw_rect(box, fill)
		var line := Color(optic, 0.45)
		if i == selected:
			line = optic
			draw_rect(Rect2(origin + Vector2(-3.0, -3.0), Vector2(SLOT + 6.0, SLOT + 6.0)), Color(optic, 0.28), false, 1.0)
			draw_rect(Rect2(origin + Vector2(-3.0, SLOT + 3.0), Vector2(SLOT + 6.0, 2.0)), optic)
		draw_rect(box, line, false, 1.0)
		draw_string(DropUi.FONT_MONO, origin + Vector2(3.0, 10.0), "%d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(DropUi.STEEL, 0.8))
		if i >= items.size():
			continue
		var item: Dictionary = items[i]
		var kind: StringName = item.get("kind", &"misc")
		var count := int(item.get("count", 1))
		var centre := origin + Vector2(SLOT * 0.5, SLOT * 0.5 + 2.0)
		_draw_icon(centre, kind)
		if count > 1:
			draw_string(DropUi.FONT_MONO_BOLD, origin + Vector2(SLOT - 15.0, SLOT - 4.0), "x%d" % count,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DropUi.BONE)


func _draw_icon(centre: Vector2, kind: StringName) -> void:
	var color := optic
	match kind:
		&"medkit":
			draw_rect(Rect2(centre - Vector2(11, 8), Vector2(22, 16)), DropUi.VOID)
			draw_rect(Rect2(centre - Vector2(11, 8), Vector2(22, 16)), color, false, 1.0)
			draw_line(centre + Vector2(-5, 0), centre + Vector2(5, 0), DropUi.ACID, 2.0)
			draw_line(centre + Vector2(0, -5), centre + Vector2(0, 5), DropUi.ACID, 2.0)
		&"id_chip":
			draw_rect(Rect2(centre - Vector2(10, 7), Vector2(20, 14)), Color("#e64367"))
			draw_rect(Rect2(centre - Vector2(7, 4), Vector2(14, 3)), DropUi.VOID)
			for i in 3:
				draw_rect(Rect2(centre + Vector2(-7 + i * 5, 1), Vector2(3, 2)), Color("#ffd97e"))
		&"collectible":
			DropUi.draw_marker(self, centre, &"interact", color, 9.0, false, 2.0)
		&"bomb", &"carry":
			draw_rect(Rect2(centre - Vector2(7, 10), Vector2(14, 20)), Color("#3fc2eb"))
			draw_rect(Rect2(centre - Vector2(9, 3), Vector2(18, 4)), DropUi.HAZARD_YELLOW)
		_:
			draw_rect(Rect2(centre - Vector2(6, 6), Vector2(12, 12)), color, false, 1.0)
