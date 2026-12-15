## The insertion apron's own light: what makes the touchdown readable without turning the night into
## daylight.
##
## The apron sits outside the north fence, and everything the compound already owns points the other
## way — the yard masts stand inside the wall and the six wall lamps along the north edge aim down
## into the yard, so the slab the runner comes down on gets none of it. That is the defect this rig
## answers: a dark frame on touchdown is a lighting gap, not an exposure problem.
##
## What it builds, all of it physical and all of it inside the style guide's caps (a light's energy
## ≤ 6.0, signal emissives ≤ 3.0):
##
##   mast floods        three, standing on the plate's own corners: two warm floods across the slab
##                      with shadows on (each pool has a terminator, and the runner casts a shadow on
##                      the concrete they are standing on) and one shadowless lamp reaching in from
##                      the approach side.
##   gate marker        a lamp over the service gate and a lit hazard bar on the boom, so "the way
##                      forward" is a bright thing at the end of a short walk rather than a guess.
##   route bollards     four low amber bollards between the plate and the gate: the path at knee
##                      height, which is what the eye reads when it cannot see the ground.
##   the works beyond   two wall-packs on the *outside* of the block's north face, 8.2 m up — above
##                      the 4.3 m fence — aimed down into the gate yard, so the compound reads as
##                      something glowing through the fog past the wall.
##
## `install()` returns the anchors it used (`apron`, `apron_gate`) and the lights it made
## (`apron_lights`), so a mission can hang a marker on the gate and the landing guard can check the
## rig rather than "any light within thirty metres".
class_name LandingLights
extends RefCounted

const WARM := Color("FFE7C4")
const SODIUM := Color("FFB25C")
const COLD := Color("D3E7F0")
const ACID := Color("C8FF1E")

var asm: RoomBuilder
## Every light this rig made, for the guard and for a level that wants to dim the apron.
var lights: Array[Light3D] = []
## The mast heads and lamp bodies, so a capture can find the practicals in frame.
var bodies: Array[MeshInstance3D] = []


func _init(builder: RoomBuilder) -> void:
	asm = builder


## `centre` is the middle of the poured plate in the builder's own coordinates; `gate` is the
## outside face of the service gate. Both come from the layout, so the rig can never drift from the
## slab it lights.
func install(centre: Vector3, gate: Vector3) -> Dictionary:
	# On the slab, not off its edge: the plate is 20 x 12 m, so a mast inside its corner stands on
	# poured concrete instead of hanging 5 m over the marsh on nothing.
	var corners := [
		centre + Vector3(-8.5, 0.0, -4.6),
		centre + Vector3(8.5, 0.0, -4.6),
	]
	for at in corners:
		_mast_flood(at, centre, 4.2, true)
	_mast_flood(centre + Vector3(-8.5, 0.0, 4.6), centre + Vector3(6.0, 0.0, 0.0), 3.6, false)
	_gate_marker(gate)
	_fence_line(centre)
	_route(centre, gate)
	_works_wall(centre)
	return {
		"apron": asm.grid_origin + centre,
		"apron_gate": asm.grid_origin + gate + Vector3(0.0, 0.0, -1.6),
		"apron_lights": lights,
	}


## A flood mast: the kit's own mast, a lamp head that reads as a source, and a cone that lands on
## the plate. Shadows are on for the two that paint the slab, off for the one that reaches in from
## the side, because the shadow atlas is shared with the whole works.
func _mast_flood(at: Vector3, aim: Vector3, energy: float, shadows: bool) -> void:
	asm.prop("floodlight_mast", at, 0.0)
	var head := Vector3(at.x, 8.6, at.z)
	var lamp := SpotLight3D.new()
	lamp.position = asm.grid_origin + head
	asm.parent.add_child(lamp)
	lamp.look_at(asm.grid_origin + Vector3(aim.x, 0.0, aim.z), Vector3.UP)
	lamp.light_color = WARM
	lamp.light_energy = energy
	lamp.spot_range = 34.0
	lamp.spot_angle = 54.0
	lamp.spot_angle_attenuation = 0.9
	lamp.spot_attenuation = 0.8
	lamp.light_volumetric_fog_energy = 1.4
	lamp.shadow_enabled = shadows
	lamp.shadow_bias = 0.08
	lights.append(lamp)
	# The fixture: a plate under the mast head with an emissive face, so the frame has a bright
	# practical at the top of each pool rather than light arriving from nowhere.
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 0.34, 0.5)
	plate.mesh = box
	plate.material_override = _signal(WARM, 2.6)
	plate.position = asm.grid_origin + head
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bodies.append(plate)
	asm.parent.add_child(plate)
	plate.look_at(asm.grid_origin + Vector3(aim.x, 0.0, aim.z), Vector3.UP)


## The gate: a lamp over the boom aimed down the lane, and the boom's own hazard bar lit, so the
## gate reads at 20 m through the fog as the one lit doorway on the fence line.
func _gate_marker(gate: Vector3) -> void:
	var lamp := SpotLight3D.new()
	lamp.position = asm.grid_origin + gate + Vector3(0.0, 4.9, -1.4)
	asm.parent.add_child(lamp)
	lamp.look_at(asm.grid_origin + gate + Vector3(0.0, 0.0, -3.4), Vector3.UP)
	lamp.light_color = COLD
	lamp.light_energy = 3.6
	lamp.spot_range = 18.0
	lamp.spot_angle = 62.0
	lamp.spot_angle_attenuation = 0.7
	lamp.light_volumetric_fog_energy = 2.2
	lamp.shadow_enabled = false
	lights.append(lamp)
	var bar := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(4.4, 0.16, 0.16)
	bar.mesh = box
	bar.material_override = _signal(Color("FFD21F"), 2.4)
	bar.position = asm.grid_origin + gate + Vector3(0.0, 1.05, 0.0)
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bodies.append(bar)
	asm.parent.add_child(bar)
	asm.sign("GATE // ENTRY", gate + Vector3(0.0, 2.5, -1.2), PI, 78, ACID, true)


## The strip between the slab and the fence: the compound's six north-wall lamps are on the *inside*
## face, so a runner who walks up to the wire stands in the black with the lit yard in front of them.
## A perimeter is lit outward — four hooded lamps on the outside of the fence, aimed down the
## approach, which is what a real perimeter does and what the walk to the gate needs.
func _fence_line(centre: Vector3) -> void:
	for i in 4:
		var x := lerpf(centre.x - 14.0, centre.x + 10.0, float(i) / 3.0)
		var at := Vector3(x, 3.4, -16.9)
		var lamp := SpotLight3D.new()
		lamp.position = asm.grid_origin + at
		asm.parent.add_child(lamp)
		lamp.look_at(asm.grid_origin + Vector3(x, 0.0, at.z - 5.0), Vector3.UP)
		lamp.light_color = SODIUM
		lamp.light_energy = 3.0
		lamp.spot_range = 15.0
		lamp.spot_angle = 66.0
		lamp.spot_angle_attenuation = 0.75
		lamp.light_volumetric_fog_energy = 1.1
		lamp.shadow_enabled = false
		lights.append(lamp)
		var hood := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.5, 0.22, 0.3)
		hood.mesh = box
		hood.material_override = _signal(SODIUM, 2.4)
		hood.position = asm.grid_origin + at
		hood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bodies.append(hood)
		asm.parent.add_child(hood)
		# The foot light: a runner who walks up to the wire stands under the hood and in its shadow,
		# so the ground at the base of the fence gets its own low wash. This is what a perimeter does
		# for its patrol lane, and it is the difference between "I am standing here" and a silhouette
		# against a lit yard.
		var foot := OmniLight3D.new()
		foot.position = asm.grid_origin + Vector3(x, 0.9, at.z - 1.4)
		foot.light_color = SODIUM
		foot.light_energy = 0.9
		foot.omni_range = 6.5
		foot.omni_attenuation = 1.2
		foot.light_volumetric_fog_energy = 0.2
		foot.shadow_enabled = false
		lights.append(foot)
		asm.parent.add_child(foot)


## Bollards: the route at knee height. Four in a line from the plate's edge to the gate lane, each a
## post with an amber pip and a small omni so the ground between them is visible rather than lit.
func _route(centre: Vector3, gate: Vector3) -> void:
	var from := centre + Vector3(-7.0, 0.0, 3.6)
	var to := gate + Vector3(0.0, 0.0, -2.4)
	for i in 4:
		var at: Vector3 = from.lerp(to, float(i) / 3.0)
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.07
		cyl.bottom_radius = 0.09
		cyl.height = 0.95
		cyl.radial_segments = 8
		post.mesh = cyl
		post.material_override = _paint(Color("34383D"))
		post.position = asm.grid_origin + at + Vector3(0.0, 0.48, 0.0)
		asm.parent.add_child(post)
		var pip := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(0.14, 0.14, 0.14)
		pip.mesh = cube
		pip.material_override = _signal(SODIUM, 2.8)
		pip.position = asm.grid_origin + at + Vector3(0.0, 0.98, 0.0)
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bodies.append(pip)
		asm.parent.add_child(pip)
		var glow := OmniLight3D.new()
		glow.position = asm.grid_origin + at + Vector3(0.0, 1.0, 0.0)
		glow.light_color = SODIUM
		glow.light_energy = 1.5
		glow.omni_range = 7.0
		glow.omni_attenuation = 1.1
		glow.light_volumetric_fog_energy = 0.35
		glow.shadow_enabled = false
		lights.append(glow)
		asm.parent.add_child(glow)


## The works, seen over the wall: two wall-packs bolted to the *outside* of the block's north face,
## 8.2 m up — above the 4.3 m fence — aimed down at the gate yard. From the apron this is the
## compound "glowing through the fog": the read that says the facility is there and lit, without
## lighting the marsh between it and the runner.
func _works_wall(centre: Vector3) -> void:
	# The works' north wall is the plane z = 0 in the compound's grid, and the apron is at z ≈ −26,
	# so the posts hang at z = −0.6 and point away from the building, never into it.
	for entry in [[centre.x - 10.0, WARM], [centre.x + 4.0, COLD]]:
		var at := Vector3(float(entry[0]), 8.2, -0.6)
		var lamp := SpotLight3D.new()
		lamp.position = asm.grid_origin + at
		asm.parent.add_child(lamp)
		lamp.look_at(asm.grid_origin + Vector3(float(entry[0]), 0.0, -9.0), Vector3.UP)
		lamp.light_color = entry[1]
		lamp.light_energy = 4.4
		lamp.spot_range = 30.0
		lamp.spot_angle = 58.0
		lamp.spot_angle_attenuation = 0.8
		lamp.light_volumetric_fog_energy = 1.8
		lamp.shadow_enabled = false
		lights.append(lamp)
		var body := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.2, 0.5, 0.42)
		body.mesh = box
		body.material_override = _signal(entry[1], 2.2)
		body.position = asm.grid_origin + at + Vector3(0.0, 0.0, -0.25)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bodies.append(body)
		asm.parent.add_child(body)


func _signal(colour: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = energy
	return material


func _paint(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.45
	material.metallic = 0.2
	return material
