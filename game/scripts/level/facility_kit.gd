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
}

## Stair flight geometry: 16 steps of 0.25 rise / 0.40 run, 3.2 m wide, running along +Z.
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
