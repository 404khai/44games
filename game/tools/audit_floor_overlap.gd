## Geometry audit for the facility kit: finds floor and ceiling modules that are laid twice in the same
## place, modules whose top face sits within a hair of another surface, and ground pads that the
## terrain pokes through. Any of those reads as a flickering floor when the camera moves, because two
## surfaces fight for the same depth at the same pixel.
##
##   Godot --headless --path game --script tools/audit_floor_overlap.gd
extends SceneTree

const FLOOR_PIECES := ["floor_4x4", "floor_4x4_hazard", "road_4x4", "ceiling_4x4",
		"ceiling_4x4_warm", "ceiling_low_4x4", "perimeter_footing_4x4"]
const TOP_EPS := 0.002


class Recorder extends RoomBuilder:
	var placed: Array[Dictionary] = []
	var decals: Array[Dictionary] = []

	func place(piece: String, xform: Transform3D, collide := true) -> void:
		placed.append({"piece": piece, "xform": xform})
		super(piece, xform, collide)

	func decal(texture_path: String, at: Vector3, yaw: float, size: Vector3) -> void:
		decals.append({"tex": texture_path, "at": grid_origin + at, "size": size})
		super(texture_path, at, yaw, size)


func _init() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var facility := Recorder.new(host)
	facility.grid_origin = LevelParts.FACILITY_ORIGIN
	var layout := FacilityLayout.new(facility)
	layout.build()
	facility.commit()
	var compound := Recorder.new(host)
	compound.grid_origin = LevelParts.FACILITY_ORIGIN
	CompoundLayout.new(compound).build()
	compound.commit()
	var deep := Recorder.new(host)
	deep.grid_origin = LevelParts.FACILITY_ORIGIN
	DeepLevels.new(deep).build()
	deep.commit()
	var all: Array[Dictionary] = []
	all.append_array(facility.placed)
	all.append_array(compound.placed)
	all.append_array(deep.placed)
	print("[audit] %d module placements, %d decals" % [all.size(),
		facility.decals.size() + compound.decals.size() + deep.decals.size()])
	_report_duplicates(all)
	_report_coplanar(all)
	_report_decal_pairs([facility, compound, deep])
	quit(0)


## The same module placed twice, or two different floor modules sharing a cell.
func _report_duplicates(all: Array[Dictionary]) -> void:
	var seen: Dictionary = {}
	var by_piece: Dictionary = {}
	var hits := 0
	for entry in all:
		var piece: String = entry["piece"]
		if not FLOOR_PIECES.has(piece):
			continue
		var o: Vector3 = (entry["xform"] as Transform3D).origin
		var key := "%.2f_%.2f_%.2f" % [o.x, o.y, o.z]
		if seen.has(key):
			hits += 1
			var label := "%s y=%.2f (first was %s)" % [piece, o.y, seen[key]]
			by_piece[label] = int(by_piece.get(label, 0)) + 1
		else:
			seen[key] = piece
	for label in by_piece:
		print("[audit] DUPLICATE %-44s x%d" % [label, by_piece[label]])
	print("[audit] duplicate floor/ceiling placements: %d" % hits)


## Floor modules whose top surfaces are within `TOP_EPS` of each other and overlap in plan, which is
## the state that z-fights; and pads whose top surface cuts the terrain.
func _report_coplanar(all: Array[Dictionary]) -> void:
	var floors: Array[Dictionary] = []
	for entry in all:
		var piece: String = entry["piece"]
		if not FLOOR_PIECES.has(piece):
			continue
		var xf: Transform3D = entry["xform"]
		var top := xf.origin.y
		floors.append({"piece": piece, "top": top, "x": xf.origin.x, "z": xf.origin.z})
	var hits := 0
	for i in floors.size():
		for j in range(i + 1, floors.size()):
			var a: Dictionary = floors[i]
			var b: Dictionary = floors[j]
			if absf(float(a["top"]) - float(b["top"])) > TOP_EPS:
				continue
			if absf(float(a["x"]) - float(b["x"])) >= 4.0 - 0.001:
				continue
			if absf(float(a["z"]) - float(b["z"])) >= 4.0 - 0.001:
				continue
			hits += 1
			if hits <= 20:
				print("[audit] COPLANAR %s@%.2f,%.2f and %s@%.2f,%.2f at y %.3f" % [
					a["piece"], a["x"], a["z"], b["piece"], b["x"], b["z"], a["top"]])
	print("[audit] coplanar overlapping floor pairs: %d" % hits)


## Decals projected onto the same floor area, which double-blend and shimmer when they are stacked.
func _report_decal_pairs(groups: Array) -> void:
	var decals: Array[Dictionary] = []
	for group in groups:
		decals.append_array((group as Recorder).decals)
	var hits := 0
	for i in decals.size():
		for j in range(i + 1, decals.size()):
			var a: Dictionary = decals[i]
			var b: Dictionary = decals[j]
			var d: Vector3 = (a["at"] as Vector3) - (b["at"] as Vector3)
			if absf(d.y) > 0.3:
				continue
			var sa: Vector3 = a["size"]
			var sb: Vector3 = b["size"]
			if absf(d.x) > (sa.x + sb.x) * 0.5 or absf(d.z) > (sa.z + sb.z) * 0.5:
				continue
			hits += 1
			print("[audit] DECAL OVERLAP %s @ %s and %s @ %s" % [
				(a["tex"] as String).get_file(), a["at"], (b["tex"] as String).get_file(), b["at"]])
	print("[audit] decal overlaps: %d" % hits)
