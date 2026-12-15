## Shared assembly for the level scenes: terrain, planting, exterior dressing and the facility, so
## the standalone exterior scene, the standalone interior scene and the full slice stay identical.
class_name LevelParts
extends RefCounted

const ENV_EXTERIOR := "res://environments/env_exterior_haze.tres"
const ENV_INTERIOR := "res://environments/env_interior_facility.tres"
const FACILITY_ORIGIN := Vector3(100.0, 18.0, 122.0)

## Level tuning of the exterior haze preset. The preset's volumetric fog (density 0.018 over a 96 m
## range with 0.6 GI injection) whites out everything past ~50 m on this island, which loses the
## ridge silhouettes the traverse depends on and costs 30% of the frame. These values keep the
## preset's colour and height structure but put the haze back at the style guide's target
## (30-60% contrast at 40-90 m). Measured numbers are in the CAPY-9 report.
const EXTERIOR_FOG := {
	# Near-ground volume, dark and dense: the marsh swallows its own horizon while the sky stays
	# clear, so distance reads as depth instead of as milk.
	"volumetric_fog_density": 0.0085,
	"volumetric_fog_gi_inject": 0.15,
	"volumetric_fog_ambient_inject": 0.02,
	"volumetric_fog_length": 70.0,
	"volumetric_fog_albedo": Color("5E7F8C"),
	"volumetric_fog_anisotropy": 0.35,
	# Depth fog carries the far silhouettes: dark teal, sparse enough that a 3 km viaduct survives
	# as a shape, and with the sky affect pulled down so the sky stays a painted colour field.
	"fog_enabled": true,
	"fog_light_color": Color("2E4A57"),
	"fog_density": 0.0009,
	"fog_sun_scatter": 0.32,
	"fog_aerial_perspective": 0.22,
	"fog_sky_affect": 0.32,
	"fog_height": 2.4,
	"fog_height_density": 0.09,
	# Grade: AgX contrast up, saturation hard, exposure down. The references are a saturated world,
	# not a bright one.
	"tonemap_exposure": 0.82,
	"tonemap_agx_contrast": 1.55,
	"adjustment_saturation": 1.48,
	"adjustment_contrast": 1.12,
}


## Interior tuning of the facility preset: the preset's fog (density 0.035 over 48 m) turns the
## rooms into flat grey soup. These values keep the hard practicals and the dark voids readable.
const INTERIOR_FOG := {
	"volumetric_fog_density": 0.011,
	"volumetric_fog_length": 70.0,
	"volumetric_fog_ambient_inject": 0.02,
}


## Applies the level's fog tuning to whichever environment the lighting preset brought in.
static func tune_environment(host: Node3D, interior := false) -> Environment:
	for node in host.find_children("*", "WorldEnvironment", true, false):
		var world: WorldEnvironment = node
		if world.environment == null:
			return null
		var env: Environment = world.environment.duplicate()
		var table: Dictionary = INTERIOR_FOG if interior else EXTERIOR_FOG
		for key in table:
			env.set(key, table[key])
		world.environment = env
		return env
	return null


static func make_terrain(host: Node3D) -> IslandTerrain:
	var terrain := IslandTerrain.new()
	terrain.name = "Terrain"
	host.add_child(terrain)
	return terrain


static func make_vegetation(host: Node3D, terrain: IslandTerrain) -> VegetationScatter:
	var veg := VegetationScatter.new()
	veg.name = "Vegetation"
	host.add_child(veg)
	var route := PackedVector2Array()
	for p in terrain.layout.get("route", []):
		route.append(Vector2(float(p["x"]), float(p["z"])))
	veg.build(terrain, route)
	return veg


## Marsh water: the terrain shader paints the flats below the waterline, but without a surface the
## seabed fogs to the same value as the sky and the shoreline disappears. One flat teal plane gives
## the exterior the bright water the marsh references are built on, and the hard land/water edge the
## composition needs. Matches the look the intro drop builds (scripts/cinematic/island_drop.gd).
static func make_water(host: Node3D) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(900.0, 900.0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://levels/island/water.gdshader")
	var water := MeshInstance3D.new()
	water.name = "Marsh"
	water.mesh = plane
	water.position = Vector3(0.0, IslandTerrain.SEA_LEVEL, 0.0)
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	host.add_child(water)
	return water


## Sky and scale: the gas giant, its moon and ring, and the megastructures on the horizon. Kept
## behind a helper so the interior scene never pays for it.
static func make_sky(host: Node3D) -> ExteriorSky:
	var sky := ExteriorSky.new()
	sky.name = "Sky"
	host.add_child(sky)
	sky.build()
	return sky


## One hard key, warmed and pushed: the sun is the rim on every silhouette in the exterior, and the
## preset's 2.8 energy is a daylight value, not a dramatic one.
static func tune_sun(host: Node3D) -> void:
	for node in host.find_children("*", "DirectionalLight3D", true, false):
		var sun := node as DirectionalLight3D
		if sun == null:
			continue
		sun.light_energy *= 1.35
		sun.light_color = Color("FFE7C2")
		sun.light_volumetric_fog_energy = 2.9
		return


static func make_exterior(host: Node3D, terrain: IslandTerrain) -> Dictionary:
	var dressing := ExteriorDressing.new()
	dressing.name = "ExteriorDressing"
	host.add_child(dressing)
	var builder := RoomBuilder.new(dressing)
	dressing.asm = builder
	var hooks := dressing.build(terrain, builder)
	make_water(host)
	make_sky(host)
	tune_sun(host)
	return hooks


## Builds every interior level. Returns the anchor hooks the director uses.
static func make_facility(host: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "Facility"
	host.add_child(root)
	var builder := RoomBuilder.new(root)
	builder.grid_origin = FACILITY_ORIGIN
	var layout := FacilityLayout.new(builder)
	var hooks := layout.build()
	builder.commit()
	hooks["origin"] = FACILITY_ORIGIN
	return hooks


## Objective chain for the slice, built from the anchor hooks so positions can never drift from
## the geometry. Gameplay threads can replace this with serialized LevelObjective resources.
static func objective_chain(hooks: Dictionary) -> Array[LevelObjective]:
	var chain: Array[LevelObjective] = []

	var drop := LevelObjective.new()
	drop.id = &"drop"
	drop.title = "Rally at the drop zone"
	drop.kind = LevelObjective.Kind.REACH
	drop.position = hooks["drop"] + Vector3(0, 1.0, 0)
	drop.radius = 9.0
	drop.zone = "00 // DROP"
	chain.append(drop)

	var traverse := LevelObjective.new()
	traverse.id = &"traverse"
	traverse.title = "Cross the ridge pass"
	traverse.kind = LevelObjective.Kind.REACH
	traverse.position = hooks["marsh"] + Vector3(0, 1.0, 0)
	traverse.radius = 12.0
	traverse.requires = [&"drop"]
	traverse.zone = "RIDGE PASS"
	chain.append(traverse)

	var entry := LevelObjective.new()
	entry.id = &"entry"
	entry.title = "Breach the facility"
	entry.kind = LevelObjective.Kind.REACH
	entry.position = hooks["entrance"] + Vector3(0, 1.0, 0)
	entry.radius = 6.0
	entry.requires = [&"traverse"]
	entry.zone = "L96 // GATE 02"
	chain.append(entry)

	var carrier := LevelObjective.new()
	carrier.id = &"carrier"
	carrier.title = "Take the sector ID"
	carrier.kind = LevelObjective.Kind.CLEARANCE
	carrier.position = hooks["carrier"] + Vector3(0, 1.0, 0)
	carrier.radius = 4.5
	carrier.requires = [&"entry"]
	carrier.clearance = &"ID"
	carrier.zone = "L1 // OPS"
	chain.append(carrier)

	var gate := LevelObjective.new()
	gate.id = &"sector_gate"
	gate.title = "Pass the clearance gate"
	gate.kind = LevelObjective.Kind.GATE
	gate.position = hooks["gate_door"] + Vector3(0, 1.0, 0)
	gate.radius = 4.0
	gate.requires = [&"carrier"]
	gate.zone = "L1 // SECTOR B"
	chain.append(gate)

	var bomb := LevelObjective.new()
	bomb.id = &"bomb"
	bomb.title = "Retrieve the bomb"
	bomb.kind = LevelObjective.Kind.RETRIEVE
	bomb.position = hooks["bomb"] + Vector3(0, 0.8, 0)
	bomb.radius = 4.5
	bomb.requires = [&"sector_gate"]
	bomb.clearance = &"BOMB"
	bomb.zone = "L3 // CORE"
	chain.append(bomb)

	var extract := LevelObjective.new()
	extract.id = &"extract"
	extract.title = "Extract to the shore"
	extract.kind = LevelObjective.Kind.EXTRACT
	extract.position = hooks["extraction"] + Vector3(0, 1.0, 0)
	extract.radius = 6.0
	extract.requires = [&"bomb"]
	extract.zone = "EXT // LZ"
	chain.append(extract)
	return chain
