## Loads the Blender-authored structure kits and holds the per-piece tables the builder needs.
##
## Four kits ship with the game (CAPY-20), each a strict module grid so its pieces assemble into
## real interiors instead of shells:
##
##   oil       4.0 m deck module, 3.6 m deck to deck   rusted platform on steel lattice
##   derelict  6.0 m bay,        3.6 m floor to floor abandoned brutalist tower
##   facility  6.0 m bay,        4.5 m floor to floor Wardens facility tower
##   future    8.0 m span                              free-span structures and skybridges
##
## Source: `art/blender/environment/structures/build_*_kit.py`, exported to
## `game/assets/environment/structures/<kit>/<kit>_kit.glb`. Every piece has a box collider table
## entry here, so physics never touches a chamfer, and pieces whose name starts with one of
## DYNAMIC_PREFIXES are kept out of the merge so a door can swing and a light can be driven.
class_name StructureKit
extends RefCounted

const ROOT := "res://assets/environment/structures/"

const KITS := {
	"oil": {"glb": "oil_platform/oil_platform_kit.glb", "module": 4.0, "level": 3.6,
		"height": 3.0, "wall": 0.12},
	"derelict": {"glb": "derelict_tower/derelict_tower_kit.glb", "module": 6.0, "level": 3.6,
		"height": 3.3, "wall": 0.20},
	"facility": {"glb": "facility_tower/facility_tower_kit.glb", "module": 6.0, "level": 4.5,
		"height": 4.0, "wall": 0.25},
	"future": {"glb": "future_structures/future_structures_kit.glb", "module": 8.0, "level": 4.5,
		"height": 4.0, "wall": 0.20},
	"electric": {"glb": "electric/electric_props.glb", "module": 2.0, "level": 3.0,
		"height": 2.0, "wall": 0.10},
}

## Pieces the builder must keep as their own nodes: door leaves hinge, luminaires, clearance
## readers and beacons are driven by scripts at runtime.
const DYNAMIC_PREFIXES := ["door_leaf", "light_", "reader_", "beacon_"]

## Colliders per piece: [size: Vector3, centre: Vector3] in the piece's local space (glTF axes, so
## Blender's +Y is -Z here). Floors and other walkable plates are generous: the collider is the
## surface the runner stands on, never a chamfer. Stair flights carry no entry -- `STEP_PIECES` get
## one collider per step from `StructureBuilder.step_colliders()` at build time, because a flight's
## silhouette cannot be a box.
const COLLIDERS := {
	"oil": {
		"deck_4x4": [[Vector3(4.0, 4.0, 0.26), Vector3(0, -0.13, 0)],
			[Vector3(4.0, 0.42, 0.22), Vector3(0, -0.55, 1.82)],
			[Vector3(4.0, 0.42, 0.22), Vector3(0, -0.55, -1.82)]],
		"deck_4x4_grate": [[Vector3(4.0, 4.0, 0.16), Vector3(0, -0.08, 0)]],
		"deck_4x4_hazard": [[Vector3(4.0, 4.0, 0.26), Vector3(0, -0.13, 0)]],
		"deck_4x4_hatch": [[Vector3(4.0, 4.0, 0.26), Vector3(0, -0.13, 0)]],
		"lattice_column_3m6": [[Vector3(1.3, 3.6, 1.3), Vector3(0, 1.8, 0)]],
		"lattice_frame_4x4": [[Vector3(4.0, 0.9, 4.0), Vector3(0, -0.55, 0)]],
		"wall_cabin_4x4": [[Vector3(4.0, 2.9, 0.12), Vector3(0, 1.45, 0)]],
		"wall_cabin_4x4_bulkhead": [[Vector3(4.0, 2.9, 0.12), Vector3(0, 1.45, 0)]],
		"wall_cabin_4x4_window": [[Vector3(4.0, 2.9, 0.12), Vector3(0, 1.45, 0)]],
		"wall_cabin_door_4x4": [
			[Vector3(1.1, 2.9, 0.12), Vector3(-1.72, 1.45, 0)],
			[Vector3(1.1, 2.9, 0.12), Vector3(1.72, 1.45, 0)],
			[Vector3(1.0, 0.75, 0.12), Vector3(0, 2.52, 0)],
		],
		"door_leaf_cabin": [[Vector3(1.05, 2.12, 0.05), Vector3(0.525, 1.06, 0)]],
		"cabin_roof_4x4": [[Vector3(4.0, 0.16, 4.0), Vector3(0, 0.08, 0)]],
		"ceiling_cabin_4x4": [[Vector3(4.0, 0.1, 4.0), Vector3(0, 0.05, 0)]],
		"floor_cabin_4x4": [[Vector3(4.0, 0.06, 4.0), Vector3(0, 0.03, 0)]],
		"pipe_run_4m": [[Vector3(4.0, 1.7, 3.2), Vector3(0, 0.85, 0)]],
		"pipe_riser_3m6": [[Vector3(0.5, 3.6, 0.5), Vector3(0, 1.8, 0)]],
		"ladder_caged_3m6": [[Vector3(1.0, 4.5, 0.9), Vector3(0, 2.25, 0.2)]],
		"catwalk_4m": [[Vector3(4.0, 0.1, 1.2), Vector3(0, 0, 0)],
			[Vector3(4.0, 1.05, 0.08), Vector3(0, 0.55, -0.55)],
			[Vector3(4.0, 1.05, 0.08), Vector3(0, 0.55, 0.55)]],
		"gangway_6m": [[Vector3(6.0, 0.1, 1.6), Vector3(0, 0, 0)],
			[Vector3(6.0, 1.1, 0.08), Vector3(0, 0.57, -0.75)],
			[Vector3(6.0, 1.1, 0.08), Vector3(0, 0.57, 0.75)]],
		"rail_4m": [[Vector3(4.0, 1.1, 0.08), Vector3(0, 0.55, 0)]],
		"stairs_3m6": [],
		"pump_jack": [[Vector3(1.9, 3.4, 3.6), Vector3(0, 1.7, 0)]],
		"storage_tank": [[Vector3(6.1, 7.2, 6.1), Vector3(0, 3.6, 0)]],
		"derrick_section_4m": [[Vector3(3.1, 4.0, 3.1), Vector3(0, 2.0, 0)]],
		"derrick_crown_4m": [[Vector3(2.3, 3.8, 2.3), Vector3(0, 1.9, 0)]],
		"control_console": [[Vector3(2.2, 1.45, 0.8), Vector3(0, 0.72, 0)]],
		"bunk_unit": [[Vector3(2.1, 1.85, 0.95), Vector3(0, 0.92, 0)]],
		"valve_manifold": [[Vector3(2.2, 1.05, 0.9), Vector3(0, 0.52, 0)]],
		"skid_pump": [[Vector3(2.4, 1.2, 1.2), Vector3(0, 0.6, 0)]],
		"crate_1_2": [[Vector3(1.2, 1.2, 1.2), Vector3(0, 0.6, 0)]],
		"barrel_0_6": [[Vector3(0.64, 0.9, 0.64), Vector3(0, 0.45, 0)]],
	},
	"derelict": {
		"slab_6x6": [[Vector3(6.0, 0.34, 6.0), Vector3(0, -0.17, 0)]],
		"slab_6x6_hazard": [[Vector3(6.0, 0.34, 6.0), Vector3(0, -0.17, 0)]],
		"slab_6x6_broken": [
			[Vector3(3.6, 0.34, 6.0), Vector3(-1.2, -0.17, 0)],
			[Vector3(2.4, 0.34, 3.6), Vector3(1.8, -0.17, 1.2)],
		],
		"slab_6x3": [[Vector3(6.0, 0.34, 3.0), Vector3(0, -0.17, 0)]],
		"column_3m6": [[Vector3(0.86, 3.26, 0.86), Vector3(0, 1.63, 0)]],
		"wall_6x3_3": [[Vector3(6.0, 3.26, 0.2), Vector3(0, 1.63, 0)]],
		"wall_6x3_3_damaged": [[Vector3(6.0, 3.26, 0.2), Vector3(0, 1.63, 0)]],
		"window_wall_6x3_3": [[Vector3(6.0, 3.26, 0.2), Vector3(0, 1.63, 0)]],
		"window_wall_6x3_3_lit": [[Vector3(6.0, 3.26, 0.2), Vector3(0, 1.63, 0)]],
		"door_frame_6x3_3": [
			[Vector3(1.6, 3.26, 0.2), Vector3(-2.2, 1.63, 0)],
			[Vector3(1.6, 3.26, 0.2), Vector3(2.2, 1.63, 0)],
			[Vector3(2.8, 0.76, 0.2), Vector3(0, 2.88, 0)],
		],
		"door_leaf_derelict": [[Vector3(1.55, 2.46, 0.06), Vector3(0.775, 1.23, 0)]],
		"stair_core_flight": [],
		"stair_core_landing": [[Vector3(6.0, 0.34, 3.0), Vector3(0, -0.17, 0)]],
		"service_shaft_6x6": [
			[Vector3(6.0, 0.34, 0.4), Vector3(0, -0.17, 2.8)],
			[Vector3(0.4, 0.34, 6.0), Vector3(-2.8, -0.17, 0)],
			[Vector3(6.0, 3.26, 0.2), Vector3(0, 1.63, -2.9)],
			[Vector3(6.0, 3.26, 0.2), Vector3(0, 1.63, 2.9)],
			[Vector3(0.2, 3.26, 6.0), Vector3(-2.9, 1.63, 0)],
		],
		"joist_6m": [[Vector3(0.3, 0.45, 6.0), Vector3(0, 0, 0)]],
		"parapet_6m": [[Vector3(6.0, 1.26, 0.3), Vector3(0, 0.63, 0)]],
		"parapet_corner": [
			[Vector3(3.0, 1.26, 0.3), Vector3(-1.5, 0.63, 0)],
			[Vector3(0.3, 1.26, 3.0), Vector3(0, 0.63, 0)],
		],
		"roof_slab_6x6": [[Vector3(6.0, 0.34, 6.0), Vector3(0, -0.17, 0)]],
		"roof_plant_room": [
			[Vector3(6.0, 0.18, 4.0), Vector3(0, 0.09, -1.0)],
			[Vector3(6.0, 0.18, 4.0), Vector3(0, 3.05, -1.0)],
			[Vector3(6.0, 3.0, 0.2), Vector3(0, 1.5, -2.0)],
			[Vector3(0.2, 3.0, 4.0), Vector3(-2.9, 1.5, -1.0)],
			[Vector3(0.2, 3.0, 4.0), Vector3(2.9, 1.5, -1.0)],
			[Vector3(0.55, 3.0, 0.2), Vector3(-2.72, 1.5, 0)],
			[Vector3(5.3, 3.0, 0.2), Vector3(0.35, 1.5, 0)],
			[Vector3(0.9, 1.0, 0.2), Vector3(-2.0, 2.5, 0)],
		],
		"roof_ac_unit": [[Vector3(2.0, 1.2, 1.4), Vector3(0, 0.6, 0)]],
		"roof_water_tank": [[Vector3(2.2, 2.8, 2.2), Vector3(0, 1.4, 0)]],
		"balcony_6x2": [
			[Vector3(6.0, 0.24, 2.0), Vector3(0, -0.12, 1.0)],
			[Vector3(6.0, 1.1, 0.16), Vector3(0, 0.55, 1.95)],
			[Vector3(0.16, 1.1, 2.0), Vector3(-2.92, 0.55, 1.0)],
			[Vector3(0.16, 1.1, 2.0), Vector3(2.92, 0.55, 1.0)],
		],
		"ledge_6m": [[Vector3(6.0, 1.15, 0.5), Vector3(0, 0.57, 0)]],
		"rail_6m": [[Vector3(6.0, 1.05, 0.08), Vector3(0, 0.52, 0)]],
		"debris_pile": [[Vector3(2.6, 0.6, 2.2), Vector3(0, 0.3, 0)]],
		"cover_low": [[Vector3(2.4, 1.0, 0.9), Vector3(0, 0.5, 0)]],
		"cover_high": [[Vector3(2.4, 1.6, 0.9), Vector3(0, 0.8, 0)]],
		"crate_1_2": [[Vector3(1.2, 1.2, 1.2), Vector3(0, 0.6, 0)]],
		"barrel_0_6": [[Vector3(0.64, 0.9, 0.64), Vector3(0, 0.45, 0)]],
	},
	"facility": {
		"floor_6x6": [[Vector3(6.0, 0.3, 6.0), Vector3(0, -0.15, 0)]],
		"floor_6x6_cobalt": [[Vector3(6.0, 0.3, 6.0), Vector3(0, -0.15, 0)]],
		"floor_6x6_grated": [[Vector3(6.0, 0.3, 6.0), Vector3(0, -0.15, 0)]],
		"ceiling_6x6": [[Vector3(6.0, 0.2, 6.0), Vector3(0, 0.1, 0)]],
		"ceiling_6x6_plain": [[Vector3(6.0, 0.2, 6.0), Vector3(0, 0.1, 0)]],
		"wall_6x4": [[Vector3(6.0, 4.2, 0.25), Vector3(0, 2.1, 0)]],
		"wall_6x4_cobalt": [[Vector3(6.0, 4.2, 0.25), Vector3(0, 2.1, 0)]],
		"wall_6x4_teal": [[Vector3(6.0, 4.2, 0.25), Vector3(0, 2.1, 0)]],
		"wall_6x4_wardens": [[Vector3(6.0, 4.2, 0.25), Vector3(0, 2.1, 0)]],
		"wall_antechamber_6x4": [
			[Vector3(1.2, 4.2, 0.25), Vector3(-2.4, 2.1, 0)],
			[Vector3(1.2, 4.2, 0.25), Vector3(2.4, 2.1, 0)],
			[Vector3(3.6, 0.7, 0.25), Vector3(0, 3.85, 0)],
		],
		"door_leaf_facility": [[Vector3(3.4, 3.3, 0.14), Vector3(1.7, 1.65, 0)]],
		"column_4x4": [[Vector3(1.0, 4.2, 1.0), Vector3(0, 2.1, 0)]],
		"beam_6m": [[Vector3(6.0, 0.6, 0.44), Vector3(0, 0.3, 0)]],
		"server_rack": [[Vector3(1.24, 2.3, 0.94), Vector3(0, 1.15, 0)]],
		"server_pod": [[Vector3(2.6, 2.86, 2.6), Vector3(0, 1.43, 0)]],
		"control_console_wide": [[Vector3(3.2, 1.5, 0.9), Vector3(0, 0.75, 0)]],
		"shaft_wall_6x4": [[Vector3(6.0, 4.2, 0.25), Vector3(0, 2.1, 0)]],
		"shaft_ladder_4m5": [[Vector3(1.0, 5.1, 0.9), Vector3(0, 2.55, 0.2)]],
		"shaft_platform_6x6": [
			[Vector3(6.0, 0.3, 6.0), Vector3(0, -0.15, 0)],
			[Vector3(3.4, 0.06, 3.4), Vector3(0, 0.03, 0)],
		],
		"observation_deck_6x6": [
			[Vector3(6.0, 0.3, 6.0), Vector3(0, -0.15, 0)],
			[Vector3(6.0, 4.2, 0.25), Vector3(0, 2.1, -2.9)],
		],
		"gantry_6m": [[Vector3(6.0, 0.1, 1.6), Vector3(0, 0, 0)],
			[Vector3(6.0, 1.1, 0.08), Vector3(0, 0.57, -0.75)],
			[Vector3(6.0, 1.1, 0.08), Vector3(0, 0.57, 0.75)]],
		"gantry_stair_4m5": [],
		"duct_6m": [[Vector3(6.0, 0.9, 1.0), Vector3(0, 0.45, 0)]],
		"conduit_6m": [[Vector3(6.0, 0.5, 0.3), Vector3(0, 0.25, 0)]],
		"reader_clearance": [[Vector3(0.34, 0.55, 0.12), Vector3(0, 0.28, 0)]],
		"terminal_6m": [[Vector3(0.9, 1.5, 0.62), Vector3(0, 0.75, 0)]],
		"cov_low": [[Vector3(3.0, 1.0, 0.9), Vector3(0, 0.5, 0)]],
		"cov_high": [[Vector3(3.0, 1.6, 0.9), Vector3(0, 0.8, 0)]],
		"crate_1_2": [[Vector3(1.2, 1.2, 1.2), Vector3(0, 0.6, 0)]],
		"barrel_0_6": [[Vector3(0.64, 0.9, 0.64), Vector3(0, 0.45, 0)]],
		"rail_6m": [[Vector3(6.0, 1.1, 0.08), Vector3(0, 0.55, 0)]],
	},
	"future": {
		"tower_truss_8m": [[Vector3(4.1, 8.0, 4.1), Vector3(0, 4.0, 0)]],
		"mast_section_8m": [[Vector3(1.4, 8.0, 1.4), Vector3(0, 4.0, 0)]],
		"antenna_array": [[Vector3(2.4, 3.2, 2.4), Vector3(0, 1.6, 0)]],
		"dish_mast_6m": [[Vector3(2.8, 6.0, 2.8), Vector3(0, 3.0, 0)]],
		"skybridge_8m": [
			[Vector3(8.0, 0.3, 2.6), Vector3(0, -0.15, 0)],
			[Vector3(8.0, 0.3, 2.8), Vector3(0, 1.9, 0)],
		],
		"skybridge_8m_open": [
			[Vector3(8.0, 0.3, 2.6), Vector3(0, -0.15, 0)],
			[Vector3(8.0, 1.1, 0.08), Vector3(0, 0.75, 1.25)],
			[Vector3(8.0, 1.1, 0.08), Vector3(0, 0.75, -1.25)],
		],
		"walkway_suspended_8m": [[Vector3(8.0, 0.22, 1.8), Vector3(0, -0.11, 0)],
			[Vector3(8.0, 1.1, 0.08), Vector3(0, 0.55, -0.85)],
			[Vector3(8.0, 1.1, 0.08), Vector3(0, 0.55, 0.85)]],
		"uplink_floor_8x8": [[Vector3(8.0, 0.3, 8.0), Vector3(0, -0.15, 0)]],
		"uplink_wall_8x4": [[Vector3(8.0, 4.0, 0.2), Vector3(0, 2.0, 0)]],
		"uplink_window_8x4": [[Vector3(8.0, 4.0, 0.2), Vector3(0, 2.0, 0)]],
		"uplink_ceiling_8x8": [[Vector3(8.0, 0.26, 8.0), Vector3(0, 0.13, 0)]],
		"uplink_door_8x4": [
			[Vector3(2.2, 4.0, 0.2), Vector3(-2.9, 2.0, 0)],
			[Vector3(2.2, 4.0, 0.2), Vector3(2.9, 2.0, 0)],
			[Vector3(3.6, 0.6, 0.2), Vector3(0, 3.7, 0)],
		],
		"door_leaf_future": [[Vector3(3.4, 3.3, 0.16), Vector3(1.7, 1.65, 0)]],
		"uplink_console": [[Vector3(2.6, 1.3, 1.0), Vector3(0, 0.65, 0)]],
		"uplink_ring_8x8": [[Vector3(8.0, 0.4, 8.0), Vector3(0, 0.2, 0)]],
		"uplink_core_8x8": [[Vector3(1.6, 3.3, 1.6), Vector3(0, 1.65, 0)]],
		"pylon_fin_8m": [[Vector3(0.6, 8.0, 2.3), Vector3(0, 4.0, 0)]],
		"arch_span_8m": [[Vector3(8.0, 4.0, 2.4), Vector3(0, 2.0, 0)]],
		"cantilever_8m": [
			[Vector3(8.0, 0.3, 3.0), Vector3(0, -0.15, 1.5)],
			[Vector3(8.0, 1.15, 0.16), Vector3(0, 0.57, 2.95)],
			[Vector3(0.16, 1.15, 3.0), Vector3(-3.92, 0.57, 1.5)],
			[Vector3(0.16, 1.15, 3.0), Vector3(3.92, 0.57, 1.5)],
		],
		"parapet_glass_8m": [[Vector3(8.0, 1.38, 0.16), Vector3(0, 0.69, 0)]],
		"stair_future_4m5": [],
		"cable_stay_12m": [[Vector3(0.14, 12.0, 0.14), Vector3(0, 6.0, 0)]],
	},
	"electric": {
		"conduit_junction_box": [[Vector3(0.68, 0.9, 0.3), Vector3(0, 0.45, 0)]],
		"cable_run_torn": [[Vector3(2.0, 0.3, 0.26), Vector3(0, 0.15, 0)]],
		"transformer_broken": [[Vector3(1.6, 1.7, 1.0), Vector3(0, 0.85, 0)]],
		"ceiling_panel_damaged": [[Vector3(1.8, 0.24, 1.8), Vector3(0, 0.12, 0)]],
		"conduit_pipe_2m": [[Vector3(2.0, 0.4, 0.34), Vector3(0, 0.2, 0)]],
		"distribution_board": [[Vector3(1.0, 1.4, 0.3), Vector3(0, 0.7, 0)]],
	},
}

## Pieces whose collision comes from a step-by-step ramp, not from the table above.
const STEP_PIECES := ["stairs_3m6", "stair_core_flight", "gantry_stair_4m5", "stair_future_4m5"]

static var _meshes: Dictionary = {}


static func info(kit: String) -> Dictionary:
	return KITS.get(kit, KITS["oil"])


static func meshes(kit: String) -> Dictionary:
	if _meshes.has(kit):
		return _meshes[kit]
	var out := {}
	var path: String = ROOT + String(KITS[kit]["glb"])
	_meshes[kit] = out
	if not ResourceLoader.exists(path):
		push_warning("structure kit not built yet: " + path)
		return out
	var packed: PackedScene = load(path)
	if packed == null:
		push_warning("structure kit failed to load: " + path)
		return out
	var root := packed.instantiate()
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh != null:
			out[mi.name] = mi.mesh
	root.free()
	return out


static func has_piece(kit: String, piece: String) -> bool:
	return meshes(kit).has(piece)


static func colliders(kit: String, piece: String) -> Array:
	var table: Dictionary = COLLIDERS.get(kit, {})
	return table.get(piece, [])


static func is_dynamic(piece: String) -> bool:
	for prefix in DYNAMIC_PREFIXES:
		if piece.begins_with(prefix):
			return true
	return false


## Every piece name in a kit, sorted: the smoke suite walks this to prove the GLB matches the tables.
static func piece_names(kit: String) -> PackedStringArray:
	var names := PackedStringArray()
	for name in meshes(kit).keys():
		names.append(String(name))
	names.sort()
	return names
