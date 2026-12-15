## A magazine in the world: either one placed by the level or one dropped by a WARDEN. It shows the
## magazine its ammunition type actually feeds, states the round count on the prompt, and a dropped
## one expires so a long firefight does not litter the deck with pickups.
class_name MagazinePickup
extends PickupItem

const MODELS := {
	&"heavy": preload("res://assets/props/rifle_mag/rifle_mag.glb"),
	&"light": preload("res://assets/props/pistol_mag/pistol_mag.glb"),
}
const LABELS := {
	&"heavy": "QDC MAG",
	&"light": "V11 MAG",
}
## Ordnance orange, the guide's signal colour for ammunition props; the glint keeps the guide's
## `+` tick and outline and only takes this prop's colour.
const GLINT := Color("#ff6a1a")

## 0 keeps a level's own placed magazine forever; a drop sets this so it can time out.
@export var lifetime := 0.0
@export var fade_seconds := 6.0
## Where it came from, for the debug readout: "placed" or the archetype that dropped it.
@export var source := &"placed"

var _age := 0.0
var _tag: Label3D
var _blinking := false


func _ready() -> void:
	kind = Kind.MAGAZINE
	glint_color = GLINT
	caption = "%s %d" % [LABELS.get(ammo_type, String(ammo_type).to_upper() + " MAG"), count]
	super()
	add_to_group(&"magazine_pickup")
	if source != &"placed":
		add_to_group(&"ammo_drop")
	_build_mesh()
	if lifetime > 0.0:
		_build_tag()


func _process(delta: float) -> void:
	super(delta)
	if lifetime <= 0.0 or not visible:
		return
	_age += delta
	var left := lifetime - _age
	if left <= 0.0:
		queue_free()
		return
	if left <= fade_seconds and not _blinking:
		_blinking = true
		var timer := Timer.new()
		timer.wait_time = 0.22
		timer.autostart = true
		timer.timeout.connect(func() -> void:
			if is_instance_valid(_tag):
				_tag.visible = not _tag.visible
			var model := get_node_or_null(^"Model") as Node3D
			if model:
				model.visible = not model.visible)
		add_child(timer)


func _build_mesh() -> void:
	var model := get_node_or_null(^"Model") as Node3D
	if model == null:
		return
	for child in model.get_children():
		child.queue_free()
	var scene: PackedScene = MODELS.get(ammo_type, MODELS[&"heavy"])
	if scene:
		model.add_child(scene.instantiate())


## A dropped magazine announces itself for the seconds it lives, so a kill's payout is not missed
## in the middle of a firefight.
func _build_tag() -> void:
	_tag = Label3D.new()
	_tag.name = "Tag"
	_tag.text = "%d RDS" % count
	_tag.font_size = 64
	_tag.pixel_size = 0.0026
	_tag.modulate = GLINT
	_tag.outline_size = 12
	_tag.outline_modulate = Color("#0a0b0d")
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.position = Vector3(0.0, 0.95, 0.0)
	add_child(_tag)
	var timer := Timer.new()
	timer.wait_time = 3.0
	timer.one_shot = true
	timer.autostart = true
	timer.timeout.connect(func() -> void:
		if is_instance_valid(_tag):
			_tag.queue_free()
			_tag = null)
	add_child(timer)
