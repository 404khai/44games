## A runner's HUD skin. Both runners share the same layout and signal contract (docs/style-guide.md
## §6.2) but not the same optics: Killshot reads through hard ice-blue box optics, Sentinel through
## an arched lens with a red face glyph. Skins only change colour, frame construction and glyph.
class_name HudSkin
extends Resource

@export var id: StringName = &"killshot"
@export var label := "KILLSHOT OPTICS"
## Optic colour: frames, ticks, the runner chip and secondary readouts.
@export var accent := Color("#8dc1ec")
@export var accent_dim := Color(0.55, 0.76, 0.93, 0.35)
## Armour segment fill; health stays acid and shield stays cyan in both skins for legibility.
@export var armour := Color("#8dc1ec")
@export var frame_cut := 14
## &"optics_box" (four hard corner brackets) or &"arched_lens" (a continuous upper arc).
@export var lens: StringName = &"optics_box"
@export var lens_height := 44.0
## Holographic face glyph; the style guide gives Sentinel a red 丰 projection, Killshot none.
@export var glyph := ""
@export var glyph_color := Color("#e02a33")
## Scan-plate motif: Killshot's perforated blue plate vs Sentinel's cape lettering.
@export var plate_pattern: StringName = &"perforated"
## &"magazines" (Killshot, Sentinel) or &"bandwidth" (Neuromancer's deck).
@export var resource_mode: StringName = &"magazines"
@export var resource_label := "AMMO"


static func for_runner(runner_id: StringName) -> HudSkin:
	var path := "res://ui/hud/skins/skin_%s.tres" % runner_id
	if ResourceLoader.exists(path):
		return load(path)
	return load("res://ui/hud/skins/skin_killshot.tres")
