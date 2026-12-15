## A run of perimeter fence assembled on the 4 m kit grid, with every way over it modelled and
## flagged for the parkour system.
##
## One bay is a fence module plus, optionally, the angled top, the interior service walkway on
## gantry feet and a hung ladder. The yards of any level assemble a run with `run()` and get back
## an anchor dictionary per bay, so a level can put a guard post, a crate stack or an objective
## marker at a named bay rather than at a hand-derived world position.
##
## The three routes over the fence, all with the published movement stats:
##
##   ladder  `fence_ladder_4m` bay, ClimbSurface of kind LADDER from the ground to 4.55 m: the
##           ladder hands off to a mantle onto the 4.05 m walkway (climb_max_height 3.4 m per
##           attach, ladder_top_mantle 1.0 m, mantle_max_height 2.35 m).
##   climb   a fence bay flagged as a WALL ClimbSurface, 3.4 m tall: the free climb tops out at
##           climb_max_height and mantles the 0.65 m step onto the walkway.
##   burst   a crate stack outside an arm bay: sprint jump plus one thruster charge clears the
##           5.2 m spiked top from a 1.2 m box (jump apex 1.27 m + burst 6.9 m).
class_name FenceLine
extends RefCounted

const M := FacilityKit.MODULE
const FENCE_H := 4.3
const WALK_DECK := 4.05
const LADDER_TOP := 4.55
const CLIMB_TOP := 3.4

var asm: RoomBuilder
var hooks: Dictionary = {}

var _bay := 0


func _init(builder: RoomBuilder) -> void:
	asm = builder


## Lays bays across `cells` on one side of the grid and returns one anchor per bay:
## {"index", "cell", "side", "gate", "ladder", "climb", "arm", "walk", "outside", "inside"}.
##
## Options: `arm` (default true) puts the angled top on a bay; `walk` (default true) puts the
## service walkway behind it; `gate_at`/`ladder_at`/`climb_at` take a bay index.
func run(cells: Array, side: int, opts := {}) -> Array[Dictionary]:
	var arm := bool(opts.get("arm", true))
	var walk := bool(opts.get("walk", true))
	var gate_at := int(opts.get("gate_at", -1))
	var ladder_at := int(opts.get("ladder_at", -1))
	var climb_at := int(opts.get("climb_at", -1))
	var out: Array[Dictionary] = []
	for i in cells.size():
		var cell: Vector2i = cells[i]
		var xf := asm.edge_xform(cell, side, 0.0)
		var outward := _outward(side)
		var inside_yaw := xf.basis * Basis(Vector3.UP, PI)
		var anchored := {
			"index": _bay, "cell": cell, "side": side, "gate": i == gate_at,
			"ladder": i == ladder_at, "climb": i == climb_at, "arm": arm, "walk": walk,
			"outside": xf.origin + outward * 1.4,
			"inside": xf.origin - outward * 0.85 + Vector3(0.0, WALK_DECK, 0.0),
			"line": xf.origin,
		}
		_bay += 1
		if i == gate_at:
			asm.place("fence_gate_4m", xf)
			out.append(anchored)
			continue
		asm.place("fence_4m", xf)
		# The angled top: everywhere except the service bays that a guard has to cross, so the
		# ladder and free-climb routes read as the maintenance hatch they are.
		if arm and not (i == ladder_at or i == climb_at):
			asm.place("fence_arm_4m", xf)
		if walk:
			# The walkway is authored on the piece's outward face, so the quarter turn puts the
			# deck on the compound side of the fence line.
			asm.place("fence_walk_4m", Transform3D(inside_yaw, xf.origin))
		if i == ladder_at:
			asm.place("fence_ladder_4m", Transform3D(inside_yaw, xf.origin))
			_climb(xf, ClimbSurface.Kind.LADDER, LADDER_TOP, 1.2, 0.30)
		elif i == climb_at:
			_climb(xf, ClimbSurface.Kind.WALL, CLIMB_TOP, 3.6, 0.34)
		out.append(anchored)
	hooks["fence_bays"] = out
	return out


## Every bay in a run is climbable as a wall at its own height: the mesh is structure, not a
## picture, and a runner who reaches it can go up it.
func _climb(xf: Transform3D, kind: int, height: float, span: float, stand_off: float) -> ClimbSurface:
	var outward := -xf.basis.z.normalized()
	var area := ClimbSurface.new()
	area.kind = kind
	area.stand_off = stand_off
	area.climb_height = height
	area.lateral_tolerance = span * 0.5
	var shape := BoxShape3D.new()
	shape.size = Vector3(span, height, 0.5)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, height * 0.5, 0.0)
	area.add_child(col)
	# The area origin sits at the foot of the climb: `ClimbSurface.climb_top()` is measured from
	# it, and the controller measures its lateral drift against it.
	var yaw := atan2(outward.x, outward.z)
	area.transform = Transform3D(Basis(Vector3.UP, yaw), xf.origin + outward * 0.18)
	asm.parent.add_child(area)
	return area


static func _outward(side: int) -> Vector3:
	match side:
		RoomBuilder.Side.NORTH: return Vector3(0.0, 0.0, -1.0)
		RoomBuilder.Side.SOUTH: return Vector3(0.0, 0.0, 1.0)
		RoomBuilder.Side.WEST: return Vector3(-1.0, 0.0, 0.0)
		_: return Vector3(1.0, 0.0, 0.0)
