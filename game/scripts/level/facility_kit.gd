## Loads the Blender-authored facility kit and assembles rooms from it on the 4 m module grid.
##
## Kit pieces live in `game/assets/environment/facility/facility_kit.glb` (built by
## `art/blender/environment/facility/build_facility_kit.py`).  Every piece has a collider table
## entry here, so physics stays box-based and clean while the render side is merged by material.
##
## Module grid: cell (i, j) covers x in [i*4, (i+1)*4] and z in [j*4, (j+1)*4]. A wall module on a
## north or south edge faces z; on an east or west edge it is rotated a quarter turn.
class_name FacilityKit
extends RefCounted

const MODULE := 4.0
const KIT_PATH := "res://assets/environment/facility/facility_kit.glb"

## Colliders per piece: [size: Vector3, centre: Vector3] in the piece's local space.
const COLLIDERS := {
	"floor_4x4": [[Vector3(4.0, 0.30, 4.0), Vector3(0, -0.15, 0)]],
	"floor_4x4_hazard": [[Vector3(4.0, 0.30, 4.0), Vector3(0, -0.15, 0)]],
	"wall_4x4": [[Vector3(4.0, 4.0, 0.25), Vector3(0, 2.0, 0)]],
	"wall_4x4_cobalt": [[Vector3(4.0, 4.0, 0.25), Vector3(0, 2.0, 0)]],
	"wall_4x4_teal": [[Vector3(4.0, 4.0, 0.25), Vector3(0, 2.0, 0)]],
	"wall_4x4_orange": [[Vector3(4.0, 4.0, 0.25), Vector3(0, 2.0, 0)]],
	"wall_door_4x4": [
		[Vector3(0.7, 4.0, 0.25), Vector3(-1.65, 2.0, 0)],
		[Vector3(0.7, 4.0, 0.25), Vector3(1.65, 2.0, 0)],
		[Vector3(2.6, 1.0, 0.25), Vector3(0, 3.5, 0)],
	],
	"door_leaf": [[Vector3(2.56, 2.94, 0.12), Vector3(0, 1.47, 0)]],
	"ceiling_4x4": [[Vector3(4.0, 0.26, 4.0), Vector3(0, 0.13, 0)]],
	"ceiling_4x4_warm": [[Vector3(4.0, 0.26, 4.0), Vector3(0, 0.13, 0)]],
	"stair_flight": [],  # built from the ramp boxes below
	"catwalk_4m": [
		[Vector3(4.0, 0.2, 1.2), Vector3(0, 0.05, 0)],
		[Vector3(4.0, 1.1, 0.08), Vector3(0, 0.65, 0.55)],
	],
	"rail_4m": [[Vector3(4.0, 1.1, 0.08), Vector3(0, 0.55, 0)]],
	"column_4m": [[Vector3(0.5, 4.0, 0.5), Vector3(0, 2.0, 0)]],
	"beam_4m": [[Vector3(4.0, 0.5, 0.4), Vector3(0, 0.23, 0)]],
	"shaft_wall_4x4": [[Vector3(4.0, 4.0, 0.25), Vector3(0, 2.0, 0)]],
	"rack_industrial": [[Vector3(1.04, 2.18, 0.94), Vector3(0, 1.09, 0)]],
	"pipe_bundle_4m": [[Vector3(4.0, 0.72, 0.6), Vector3(0, 0.36, 0)]],
	"crate_1_2": [[Vector3(1.2, 1.26, 1.2), Vector3(0, 0.63, 0)]],
	"barrel": [[Vector3(0.64, 0.9, 0.64), Vector3(0, 0.45, 0)]],
	"emplacement": [
		[Vector3(7.0, 3.4, 5.0), Vector3(0, 1.7, 0)],
		[Vector3(7.6, 0.35, 5.6), Vector3(0, 3.55, 0)],
		[Vector3(7.8, 0.8, 1.6), Vector3(0, 0.4, 2.4)],
	],
	"spur_rusted": [
		[Vector3(0.4, 5.4, 0.4), Vector3(-1.6, 2.7, 0)],
		[Vector3(0.4, 5.4, 0.4), Vector3(1.6, 2.7, 0)],
		[Vector3(3.4, 0.2, 1.6), Vector3(0, 3.45, 0.4)],
		[Vector3(3.8, 0.3, 0.5), Vector3(0, 5.2, 0)],
	],
	"cover_low": [[Vector3(2.4, 1.0, 0.9), Vector3(0, 0.5, 0)]],
	"cover_high": [[Vector3(2.4, 1.6, 0.9), Vector3(0, 0.8, 0)]],
	"terminal_console": [[Vector3(1.5, 1.2, 0.72), Vector3(0, 0.6, 0)]],
	# --- compound -------------------------------------------------------------------------------
	"perimeter_wall_4x4": [[Vector3(4.0, 5.3, 0.66), Vector3(0, 2.55, 0)]],
	"perimeter_footing_4x4": [],
	# The panel collides to 3.9 m: the walkway deck at 4.05 is where a climb tops out, so the
	# mantle has to be able to pass over the panel it just climbed.
	"fence_4m": [[Vector3(4.0, 3.9, 0.14), Vector3(0, 1.95, 0)]],
	# The outrigger is three wires and a spike comb in the air, so it is picture, not collision:
	# a mid-air collider there caught a thruster burst that had already cleared the fence.
	"fence_arm_4m": [],
	"fence_walk_4m": [
		[Vector3(4.0, 0.12, 2.05), Vector3(0, 4.04, -1.02)],
		[Vector3(4.0, 1.1, 0.08), Vector3(0, 4.6, -2.05)],
	],
	"fence_ladder_4m": [],
	"fence_gate_4m": [
		[Vector3(1.9, 2.4, 0.12), Vector3(-0.95, 1.2, 0)],
		[Vector3(0.12, 2.4, 1.9), Vector3(1.86, 1.2, 1.0)],
		[Vector3(0.3, 1.3, 0.3), Vector3(-1.55, 0.65, 0.42)],
	],
	"guard_post": [[Vector3(1.32, 2.55, 1.32), Vector3(0, 1.27, 0)]],
	"cable_trench_4m": [[Vector3(4.0, 0.28, 1.24), Vector3(0, 0.14, 0)]],
	"road_4x4": [],
	"floodlight_mast": [[Vector3(0.42, 9.4, 0.42), Vector3(0, 4.7, 0)]],
	"gantry_4m": [
		[Vector3(0.2, 6.0, 0.2), Vector3(-1.7, 3.0, 0)],
		[Vector3(0.2, 6.0, 0.2), Vector3(1.7, 3.0, 0)],
		[Vector3(4.0, 0.4, 0.4), Vector3(0, 5.8, 0)],
	],
	"conveyor_4m": [[Vector3(4.0, 0.9, 1.1), Vector3(0, 0.45, 0)]],
	# --- underground ----------------------------------------------------------------------------
	"wall_4x4_low": [[Vector3(4.0, 3.0, 0.25), Vector3(0, 1.5, 0)]],
	"wall_low_door_4x4": [
		[Vector3(0.7, 3.0, 0.25), Vector3(-1.65, 1.5, 0)],
		[Vector3(0.7, 3.0, 0.25), Vector3(1.65, 1.5, 0)],
		[Vector3(2.6, 0.55, 0.25), Vector3(0, 2.72, 0)],
	],
	"ceiling_low_4x4": [[Vector3(4.0, 0.22, 4.0), Vector3(0, 0.11, 0)]],
	"stair_flight_3m": [],
	"duct_4m": [[Vector3(4.0, 0.7, 1.06), Vector3(0, 0.35, 0)]],
	"cable_tray_4m": [],
	"pump_skid": [[Vector3(2.0, 1.5, 1.16), Vector3(0, 0.75, 0)]],
	"vault_door": [
		[Vector3(0.46, 3.4, 0.72), Vector3(-1.72, 1.7, 0)],
		[Vector3(0.46, 3.4, 0.72), Vector3(1.72, 1.7, 0)],
		[Vector3(4.0, 0.44, 0.72), Vector3(0, 3.15, 0)],
		[Vector3(0.5, 2.9, 2.9), Vector3(2.94, 1.5, 0.1)],
	],
	"containment_cell_4m": [[Vector3(4.04, 3.0, 0.26), Vector3(0, 1.5, 0)]],
	"lift_cage": [
		[Vector3(2.6, 0.16, 2.6), Vector3(0, 0.08, 0)],
		[Vector3(2.7, 0.16, 2.7), Vector3(0, 2.92, 0)],
		[Vector3(0.12, 2.8, 0.12), Vector3(-1.26, 1.5, -1.26)],
	],
}

## Stair flight geometry: 16 steps of 0.25 rise / 0.40 run, 3.2 m wide, running along +Z.
const LOW_CEILING := 3.0

const STAIR_RISE := 0.25
const STAIR_RUN := 0.40
const STAIR_STEPS := 16
const STAIR_WIDTH := 3.2

static var _meshes: Dictionary = {}


static func meshes() -> Dictionary:
	if not _meshes.is_empty():
		return _meshes
	if not ResourceLoader.exists(KIT_PATH):
		push_warning("facility kit not built yet: " + KIT_PATH)
		return _meshes
	var packed: PackedScene = load(KIT_PATH)
	if packed == null:
		return _meshes
	var root := packed.instantiate()
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh != null:
			_meshes[mi.name] = mi.mesh
	root.free()
	return _meshes


static func has_piece(name: String) -> bool:
	return meshes().has(name)
