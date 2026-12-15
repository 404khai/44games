## Scale and sky for the island exterior: a banded gas giant low on the horizon, a smaller moon and
## a debris ring, plus megastructure silhouettes two to five kilometres out (a monorail viaduct,
## comms arrays, a far tower). Marathon's world reads enormous because the sky is full of things far
## larger than the ground you are standing on; without them a 800 m island reads as a table-top.
##
## Everything here is unlit-ish and simple on purpose: the haze does the modelling, and silhouette is
## what has to survive at 3 km. Bounds are inside the capture rig's far plane (see LevelParts.SKY_FAR).
class_name ExteriorSky
extends Node3D

const PLANET_RADIUS := 980.0
const MOON_RADIUS := 190.0
const PLANET_SHADER := "res://levels/island/planet.gdshader"

## Direction the sky set sits in: north-west, so the drop view and the ridge pass both catch it
## without it ever sitting behind the facility.
const PLANET_DIR := Vector3(-0.42, 0.13, 0.90)


func build() -> void:
	_planet(PLANET_DIR.normalized() * 5200.0, PLANET_RADIUS, false)
	_planet(Vector3(1900.0, 980.0, 3600.0), MOON_RADIUS, true)
	_megastructures()


func _planet(centre: Vector3, radius: float, moon: bool) -> void:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 48
	ball.rings = 24
	var mi := MeshInstance3D.new()
	mi.mesh = ball
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.extra_cull_margin = 4000.0
	var mat := ShaderMaterial.new()
	mat.shader = load(PLANET_SHADER)
	if moon:
		mat.set_shader_parameter("band_dark", Color("1A1B26"))
		mat.set_shader_parameter("band_mid", Color("3B3E4E"))
		mat.set_shader_parameter("band_light", Color("6E7285"))
		mat.set_shader_parameter("band_count", 3.0)
		mat.set_shader_parameter("turbulence", 0.25)
		mat.set_shader_parameter("crater_scale", 1.0)
		mat.set_shader_parameter("limb_color", Color("59457A"))
		mat.set_shader_parameter("brightness", 0.72)
		mat.set_shader_parameter("limb_strength", 0.22)
		mat.set_shader_parameter("band_light", Color("5A5E70"))
	mi.material_override = mat
	add_child(mi)
	mi.rotation.z = 0.42


## Far silhouettes. Values are deliberately near-black against the pale haze: at 2-5 km only the
## shape survives, which is exactly the read the references use to give the marsh its horizon.
func _megastructures() -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("0E1418")
	dark.roughness = 0.88
	dark.metallic = 0.0
	dark.disable_receive_shadows = true
	# Monorail viaduct: a continuous deck on piers, running across the north horizon.
	_box(Vector3(0.0, 118.0, 3800.0), Vector3(7200.0, 26.0, 44.0), dark, 0.0)
	for i in range(-9, 10):
		var x := float(i) * 380.0
		_box(Vector3(x, 60.0, 3800.0), Vector3(46.0, 120.0, 46.0), dark, 0.0)
	# Comms arrays: three masts with cross beams, stepping down the western horizon.
	for i in 3:
		var base := Vector3(-2200.0 - float(i) * 460.0, 0.0, 2700.0 - float(i) * 220.0)
		var h := 420.0 - float(i) * 60.0
		_box(base + Vector3(0, h * 0.5, 0), Vector3(28.0, h, 28.0), dark, 0.0)
		for k in 3:
			_box(base + Vector3(0, h * (0.45 + 0.22 * float(k)), 0),
					Vector3(150.0 - float(k) * 34.0, 10.0, 12.0), dark, 0.0)
	# The far tower: a stepped brutalist stack on the eastern horizon.
	var tower := Vector3(2700.0, 0.0, 2300.0)
	for k in 5:
		var w := 190.0 - float(k) * 26.0
		var y := 90.0 + float(k) * 150.0
		_box(tower + Vector3(0, y, 0), Vector3(w, 150.0, w * 0.8), dark, 0.0)
	# A second, lower ridge of blocks between the viaduct and the tower: the skyline never gaps.
	for k in 6:
		var x := -900.0 + float(k) * 620.0
		_box(Vector3(x, 46.0, 3100.0), Vector3(300.0, 92.0, 140.0), dark, 0.18 * float(k))


func _box(centre: Vector3, size: Vector3, mat: Material, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = centre
	mi.rotation.y = yaw
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.extra_cull_margin = 4000.0
	add_child(mi)
