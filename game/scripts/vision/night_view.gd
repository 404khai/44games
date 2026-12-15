## The night-vision post pass, and the gain model behind it.
##
## A `CanvasLayer` at the same depth as the thermal composite with one full-screen shader over the
## graded frame: an image intensifier's automatic brightness control, P43 phosphor, halo, grain,
## barrel and vignette (resources/vision/vision_night.gdshader).
##
## The gain curve lives in `gain_for_luma()` and `intensify()` as well as in the shader, so the
## headless suite can prove the sensor's behaviour without a renderer: a dark room is lifted by
## several stops, a lit room is not blown out.
class_name NightView
extends Node

const SHADER := preload("res://resources/vision/vision_night.gdshader")

## What the tube's brightness control aims the frame at.
const TARGET_LUMA := 0.34
const MAX_GAIN := 9.0
const MIN_GAIN := 1.0
const BLACK_FLOOR := 0.004
## The knee of the gain stage: out = x / (1 + x * KNEE), which approaches 1/KNEE and never clips.
const KNEE := 1.0

var active := false
var layer: CanvasLayer
var rect: ColorRect
var material: ShaderMaterial


func _ready() -> void:
	layer = CanvasLayer.new()
	layer.name = "NightComposite"
	layer.layer = 0
	layer.visible = false
	add_child(layer)
	rect = ColorRect.new()
	rect.name = "Night"
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = ShaderMaterial.new()
	material.shader = SHADER
	rect.material = material
	layer.add_child(rect)


func enable() -> void:
	active = true
	layer.visible = true


func disable() -> void:
	active = false
	layer.visible = false


## The tube's automatic brightness control: it picks a gain from the frame's own mean luminance.
static func gain_for_luma(mean_luma: float) -> float:
	return clampf(TARGET_LUMA / maxf(mean_luma, BLACK_FLOOR), MIN_GAIN, MAX_GAIN)


## The gain stage: one soft knee, no clip. `intensify(0.05, gain_for_luma(0.04))` is the dark
## corridor; `intensify(0.9, gain_for_luma(0.45))` is a lit room.
static func intensify(luma: float, gain: float) -> float:
	var x := luma * gain
	return x / (1.0 + x * KNEE)


## What the frame's mean luminance becomes after the tube — the number the HUD's gain readout shows.
static func output_luma(mean_luma: float) -> float:
	return intensify(mean_luma, gain_for_luma(mean_luma))
