## Shared assembly for the level scenes: terrain, planting, exterior dressing and the facility, so
## the standalone exterior scene, the standalone interior scene and the full slice stay identical.
class_name LevelParts
extends RefCounted

const ENV_EXTERIOR := "res://environments/env_exterior_haze.tres"
const ENV_INTERIOR := "res://environments/env_interior_facility.tres"
const FACILITY_ORIGIN := Vector3(100.0, 18.0, 122.0)

## The lighting preset is the contract: a level takes the preset whole and does not re-tune its fog,
## exposure or grade. Both tables that used to live here (an exterior haze override and an interior
## one) existed because the presets themselves were milky -- the exterior one pushed the fog albedo
## toward teal and the interior one cut the density by two thirds. The presets now ship those values
## (style guide §3), so the override tables are empty and `tune_environment` stays as the hook a level
## would use if it ever needed one for a genuinely different space.
const EXTERIOR_FOG := {}


## Interior overrides: none. See EXTERIOR_FOG.
const INTERIOR_FOG := {}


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
## composition needs. The opening cinematic builds this same world, so the fall and the walk see
## one island.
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
	# No `make_sky` / `tune_sun` here: the sky, the key and the grade belong to the preset (style guide
	# §3). `ExteriorSky` and `tune_sun` stay in the class for a level that needs a one-off, but the island
	# reads the same shader sky as every other level, so the world has exactly one planet.
	return hooks


## Builds the whole works: the four-storey block, the walled compound around it and the two
## sub-levels under it. Each area commits its own merged meshes, so an area can be measured (and
## culled) without the rest, and the hooks from all three are merged into one dictionary.
static func make_facility(host: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "Facility"
	host.add_child(root)
	var builder := RoomBuilder.new(root)
	builder.grid_origin = FACILITY_ORIGIN
	var layout := FacilityLayout.new(builder)
	var hooks := layout.build()
	builder.commit()
	hooks.merge(_area(root, "Compound", CompoundLayout.new(_builder_for(root, "Compound"))), true)
	hooks.merge(_area(root, "SubLevels", DeepLevels.new(_builder_for(root, "SubLevels"))), true)
	hooks["origin"] = FACILITY_ORIGIN
	return hooks


## A named sub-tree of the works, ready for its own builder.
static func _builder_for(root: Node3D, area_name: String) -> RoomBuilder:
	var area := Node3D.new()
	area.name = area_name
	root.add_child(area)
	var builder := RoomBuilder.new(area)
	builder.grid_origin = FACILITY_ORIGIN
	return builder


## One area of the works: its own builder, its own merged geometry and its own anchor hooks.
static func _area(_root: Node3D, _area_name: String, layout: RefCounted) -> Dictionary:
	var builder: RoomBuilder = layout.asm
	var hooks: Dictionary = layout.build()
	builder.commit()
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
