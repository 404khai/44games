## The runner's own light: a suit lamp on the chest and a visor fill at the head.
##
## The landing rig lights the ground; this is what the runner carries with them once they walk off
## it. It is deliberately modest — a 26 m cone at 2.6 energy and a 3.4 m fill — because it is the
## fallback for the dark between pools of light, not a floodlight that flattens the night. On a night
## drop the lamp is the difference between "I cannot see my feet" and "I can see where I am walking".
##
## Mounted under `ModelRoot`, so it turns with the body and the shoulder camera looks over it: the
## cone lands where the runner is facing and the visor fill picks the shoulders and the chest plate
## out of the black.
##
## **It is off until a night scene turns it on.** A lit runner in the character stage, the movement
## gym or a showcase would be a second key on a stage that builds its own (§3.2), so `on` defaults to
## false and `CampaignLevel` / `IntroCinematic` call `set_on(true)` when the runner is on the island.
class_name SuitLamp
extends Node3D

@export var on := false

## The chest lamp: forward and a little down, so the pool starts about 2 m out and the frame's
## bottom third — where the ground is — is always lit.
const LAMP_ENERGY := 2.6
const LAMP_RANGE := 26.0
const LAMP_ANGLE := 42.0
## The visor fill: a short-range omni in front of the head. It lights the shoulders, the chest, the
## hands and the ground at the feet, which is what makes the runner a body in a dark frame rather
## than a silhouette.
const VISOR_ENERGY := 0.45
const VISOR_RANGE := 3.6

var lamp: SpotLight3D
var visor: OmniLight3D


func _ready() -> void:
	lamp = SpotLight3D.new()
	lamp.name = "ChestLamp"
	lamp.position = Vector3(0.18, 1.28, -0.16)
	lamp.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	lamp.light_color = Color("D8E6F2")
	lamp.light_energy = LAMP_ENERGY
	lamp.spot_range = LAMP_RANGE
	lamp.spot_angle = LAMP_ANGLE
	lamp.spot_angle_attenuation = 0.7
	lamp.spot_attenuation = 0.9
	lamp.light_volumetric_fog_energy = 0.9
	# Shadowed: the lamp is what puts the runner's shadow on the ground in front of them, and that
	# contact shadow is most of why a lit figure reads as standing on something.
	lamp.shadow_enabled = true
	lamp.shadow_bias = 0.06
	add_child(lamp)

	visor = OmniLight3D.new()
	visor.name = "VisorFill"
	visor.position = Vector3(0.0, 1.72, -0.22)
	visor.light_color = Color("CFE6F0")
	visor.light_energy = VISOR_ENERGY
	visor.omni_range = VISOR_RANGE
	visor.omni_attenuation = 1.4
	visor.light_volumetric_fog_energy = 0.2
	visor.shadow_enabled = false
	add_child(visor)
	set_on(on)


## The lamp follows the runner's state: off while the visor is down in the airship, on from the
## flare onwards, and steady on the ground.
func set_on(value: bool) -> void:
	if lamp:
		lamp.visible = value
	if visor:
		visor.visible = value
