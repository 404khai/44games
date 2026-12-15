## The works' plan as data: every deck, room, gate and vertical link the facility is built from, in
## one place so the HUD map, the tools and the tests read the level rather than re-drawing it.
##
## Contract (docs/facility-map.md): metres, facility-local, +x east, +z south, y = deck elevation
## relative to the pad (`LevelParts.FACILITY_ORIGIN`). Cells are 4 m (`FacilityKit.MODULE`), and
## every rect here is the rect the layouts place their geometry with, so the plan cannot drift from
## the level: the rects are the layouts' own constants, and the `sign` is the board the layout puts
## on that room's wall.
class_name FacilityPlan
extends RefCounted

const M := FacilityKit.MODULE

## The deck stack, top to bottom. `y` is the deck's floor, in metres from the pad surface.
const DECKS: Array[Dictionary] = [
	{"id": &"ground", "code": "00", "name": "GROUND", "y": 0.0},
	{"id": &"l1", "code": "L1", "name": "ADMIN", "y": -8.0},
	{"id": &"l2", "code": "L2", "name": "INDUSTRIAL", "y": -16.0},
	{"id": &"l3", "code": "L3", "name": "CORE", "y": -24.0},
	{"id": &"u1", "code": "U1", "name": "SERVICE", "y": -32.0},
	{"id": &"u2", "code": "U2", "name": "SECURE", "y": -40.0},
]

## Room kinds, as the map draws them: an open yard, a room, a corridor, the stair/shift core, a
## clearance-controlled space, the ordnance chamber and an outbuilding in the yard.
enum Kind { YARD, ROOM, CORRIDOR, CORE, SECURE, CHAMBER, ANNEX }

## Every named space, in the layouts' own cell rects. `sign` is the board the level hangs on it.
## `code` numbers the space *within its deck* (01…08, top to bottom), so a sheet's numbers identify one
## room each; the level's own board numbers live in `sign` and are not renumbered.
const AREAS: Array[Dictionary] = [
	# --- ground: the compound and the works' ground floor ---
	{"id": &"apron", "deck": &"ground", "code": "01", "title": "INSERTION APRON",
		"kind": Kind.YARD, "cells": Rect2i(4, -8, 5, 3), "sign": "LZ // 00"},
	{"id": &"compound", "deck": &"ground", "code": "00", "title": "COMPOUND",
		"kind": Kind.YARD, "cells": Rect2i(-8, -4, 24, 14), "sign": "SECTOR 44 // ORDNANCE WORKS",
		"shell": true},
	{"id": &"gate", "deck": &"ground", "code": "02", "title": "SERVICE GATE",
		"kind": Kind.ANNEX, "cells": Rect2i(1, -5, 3, 2), "sign": "GATE 02 // SERVICE"},
	{"id": &"motor_pool", "deck": &"ground", "code": "03", "title": "MOTOR POOL",
		"kind": Kind.ANNEX, "cells": Rect2i(-8, 0, 5, 5), "sign": "MOTOR POOL // 03"},
	{"id": &"boiler_house", "deck": &"ground", "code": "04", "title": "BOILER HOUSE",
		"kind": Kind.ANNEX, "cells": Rect2i(11, 0, 5, 5), "sign": "BOILER HOUSE // 04"},
	{"id": &"fuel_farm", "deck": &"ground", "code": "05", "title": "FUEL FARM",
		"kind": Kind.ANNEX, "cells": Rect2i(-8, 7, 3, 3), "sign": "FUEL // 05"},
	{"id": &"lift_head", "deck": &"ground", "code": "06", "title": "LIFT HEADFRAME",
		"kind": Kind.CORE, "cells": Rect2i(10, 8, 2, 2), "sign": "SUB // LIFT 02"},
	{"id": &"l0_hall", "deck": &"ground", "code": "07", "title": "ENTRY HALL",
		"kind": Kind.ROOM, "cells": FacilityLayout.L0_HALL, "sign": "SEAL // 01"},
	{"id": &"l0_storage", "deck": &"ground", "code": "08", "title": "STORAGE",
		"kind": Kind.ROOM, "cells": FacilityLayout.L0_STORAGE, "sign": "03"},
	{"id": &"stair_a", "deck": &"ground", "code": "A", "title": "STAIR A",
		"kind": Kind.CORE, "cells": Rect2i(FacilityLayout.STAIR_A_CELL, Vector2i(2, 2)), "sign": "DN L1"},
	{"id": &"stair_b", "deck": &"ground", "code": "B", "title": "STAIR B",
		"kind": Kind.CORE, "cells": Rect2i(FacilityLayout.STAIR_B_CELL, Vector2i(2, 2)), "sign": "DN L2"},
	{"id": &"shaft", "deck": &"ground", "code": "S", "title": "SHAFT",
		"kind": Kind.CORE, "cells": Rect2i(FacilityLayout.SHAFT_CELL, Vector2i(2, 2)), "sign": "UP // EXIT"},

	# --- L1: admin, the clearance gate ---
	{"id": &"l1_admin", "deck": &"l1", "code": "01", "title": "OPS",
		"kind": Kind.ROOM, "cells": FacilityLayout.L1_ADMIN, "sign": "OPS // CLEARANCE"},
	{"id": &"l1_server", "deck": &"l1", "code": "02", "title": "SERVER ROOM",
		"kind": Kind.ROOM, "cells": FacilityLayout.L1_SERVER, "sign": "02"},
	{"id": &"l1_corridor", "deck": &"l1", "code": "03", "title": "SEC-02 CORRIDOR",
		"kind": Kind.CORRIDOR, "cells": FacilityLayout.L1_CORRIDOR, "sign": "SECTOR B // CLEARANCE REQUIRED"},
	{"id": &"l1_mech", "deck": &"l1", "code": "04", "title": "SECTOR B",
		"kind": Kind.SECURE, "cells": FacilityLayout.L1_MECH, "sign": "04"},

	# --- L2: industrial hall ---
	{"id": &"l2_hall", "deck": &"l2", "code": "01", "title": "SECTOR C HALL",
		"kind": Kind.ROOM, "cells": FacilityLayout.L2_HALL, "sign": "SECTOR C // AUX POWER"},
	{"id": &"l2_server", "deck": &"l2", "code": "02", "title": "SERVER HALL",
		"kind": Kind.ROOM, "cells": FacilityLayout.L2_SERVER, "sign": "06"},

	# --- L3: the core chamber ---
	{"id": &"l3_chamber", "deck": &"l3", "code": "01", "title": "ORDNANCE CORE",
		"kind": Kind.CHAMBER, "cells": FacilityLayout.L3_CHAMBER, "sign": "07 // CORE"},
	{"id": &"l3_tunnel", "deck": &"l3", "code": "02", "title": "LIFT TUNNEL",
		"kind": Kind.CORRIDOR, "cells": Rect2i(7, 8, 3, 2), "sign": "LIFT 02 // TO YARD"},

	# --- U1: service and utility ---
	{"id": &"u1_lobby", "deck": &"u1", "code": "01", "title": "SERVICE LOBBY",
		"kind": Kind.ROOM, "cells": Rect2i(9, 6, 2, 2), "sign": "SERVICE DECK // U1"},
	{"id": &"u1_sump", "deck": &"u1", "code": "02", "title": "SUMP",
		"kind": Kind.ROOM, "cells": Rect2i(9, 4, 2, 2), "sign": "SERVICE SHAFT"},
	{"id": &"u1_gallery", "deck": &"u1", "code": "03", "title": "GALLERY",
		"kind": Kind.CORRIDOR, "cells": Rect2i(11, 6, 4, 1), "sign": ""},
	{"id": &"u1_pumps", "deck": &"u1", "code": "04", "title": "PUMP HALL",
		"kind": Kind.ROOM, "cells": Rect2i(11, 4, 2, 2), "sign": "PUMPS // 01"},
	{"id": &"u1_power", "deck": &"u1", "code": "05", "title": "POWER ROOM",
		"kind": Kind.ROOM, "cells": Rect2i(13, 4, 2, 2), "sign": "POWER // 11 kV"},
	{"id": &"u1_lift", "deck": &"u1", "code": "06", "title": "LIFT 02",
		"kind": Kind.CORE, "cells": Rect2i(9, 8, 1, 1), "sign": ""},

	# --- U2: secure ---
	{"id": &"u2_anteroom", "deck": &"u2", "code": "01", "title": "VAULT ANTEROOM",
		"kind": Kind.SECURE, "cells": Rect2i(9, 6, 2, 2), "sign": "VAULT 02 // SECURE"},
	{"id": &"u2_records", "deck": &"u2", "code": "02", "title": "RECORDS",
		"kind": Kind.ROOM, "cells": Rect2i(9, 4, 2, 2), "sign": "RECORDS // U2"},
	{"id": &"u2_containment", "deck": &"u2", "code": "03", "title": "CONTAINMENT",
		"kind": Kind.ROOM, "cells": Rect2i(11, 5, 3, 3), "sign": "CONTAINMENT"},
	{"id": &"u2_chamber", "deck": &"u2", "code": "04", "title": "BOMB CHAMBER",
		"kind": Kind.CHAMBER, "cells": Rect2i(14, 5, 3, 3), "sign": "ORDNANCE // CORE 02"},
]

## The vertical circulation, drawn on the plan so the deck stack reads as one building. `at` is the
## plan position of the connector; `up` says which deck it climbs to.
const LINKS: Array[Dictionary] = [
	{"kind": "stair", "at": Vector2(30.0, 6.0), "decks": [&"ground", &"l1"], "label": "STAIR A"},
	{"kind": "stair", "at": Vector2(30.0, 14.0), "decks": [&"l1", &"l2", &"l3"], "label": "STAIR B"},
	{"kind": "shaft", "at": Vector2(30.0, 22.0), "decks": [&"ground", &"l2"], "label": "SHAFT"},
	{"kind": "tower", "at": Vector2(31.0, 26.0), "decks": [&"l3", &"u1", &"u2"], "label": "TOWER"},
	{"kind": "lift", "at": Vector2(42.0, 34.0), "decks": [&"ground", &"l3", &"u1"], "label": "LIFT 02"},
]

## The clearance gates the mission hands the runner: their live clearance comes from the doors
## themselves (`SectorDoor.required_clearance`), so the map can never claim a level the door does
## not enforce. `anchor` is the level hook the door stands on.
const GATES: Array[Dictionary] = [
	{"id": &"sector_gate", "anchor": "gate_door", "deck": &"l1", "title": "STAIR B LOCK"},
	{"id": &"vault_gate", "anchor": "vault_gate", "deck": &"u2", "title": "VAULT 02"},
]


static func decks() -> Array[Dictionary]:
	return DECKS


static func deck_index(deck_id: StringName) -> int:
	for i in DECKS.size():
		if DECKS[i].id == deck_id:
			return i
	return 0


static func deck(deck_id: StringName) -> Dictionary:
	return DECKS[deck_index(deck_id)]


## The deck a height belongs to: the highest deck whose floor is at or just below the point, so a
## runner standing on the L1 floor reads L1 and not the compound 8 m over his head. The eye is a
## metre above the deck he stands on, hence the allowance.
static func deck_for_y(local_y: float) -> Dictionary:
	var best: Dictionary = DECKS[0]
	var best_floor := -INF
	for entry in DECKS:
		var floor_y: float = entry.y
		if floor_y <= local_y + 1.2 and floor_y > best_floor:
			best_floor = floor_y
			best = entry
	return best


static func areas(deck_id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for area in AREAS:
		if area.deck == deck_id:
			out.append(area)
	return out


## The room that contains a plan-space point on a deck, or {} when the point is off-plan.
static func area_at(plan_point: Vector2, deck_id: StringName) -> Dictionary:
	var cell := Vector2i(floori(plan_point.x / M), floori(plan_point.y / M))
	for area in areas(deck_id):
		if area.get("shell", false):
			continue
		if (area.cells as Rect2i).has_point(cell):
			return area
	return {}


## World-space rect of an area, for a caller holding the facility origin.
static func area_rect(area: Dictionary, origin: Vector3) -> Rect2:
	var cells: Rect2i = area.cells
	return Rect2(Vector2(origin.x + cells.position.x * M, origin.z + cells.position.y * M),
			Vector2(cells.size.x * M, cells.size.y * M))


## The plan's own extent on one deck, in metres (used to fit a deck into the map frame).
static func bounds(deck_id: StringName) -> Rect2:
	var out := Rect2()
	var first := true
	for area in areas(deck_id):
		var rect := area_rect(area, Vector3.ZERO)
		out = rect if first else out.merge(rect)
		first = false
	return out


## Every deck's extent merged: one scale for every deck, so the plans compare to each other.
static func site_bounds() -> Rect2:
	var out := Rect2()
	var first := true
	for entry in DECKS:
		var rect := bounds(entry.id)
		if rect.size == Vector2.ZERO:
			continue
		out = rect if first else out.merge(rect)
		first = false
	return out


static func gate(anchor: String) -> Dictionary:
	for entry in GATES:
		if String(entry.anchor) == anchor:
			return entry
	return {}


## The whole plan as plain JSON-able data: what `tools/export_facility_plan.gd` writes and what any
## other tool (a third-party map viewer, a level editor plugin) reads instead of opening the scene.
static func to_dict() -> Dictionary:
	var deck_rows: Array = []
	for entry in DECKS:
		var areas_out: Array = []
		for area in areas(entry.id):
			areas_out.append({
				"id": String(area.id),
				"code": area.code,
				"title": area.title,
				"kind": Kind.keys()[area.kind].to_lower(),
				"sign": area.sign,
				"cells": [area.cells.position.x, area.cells.position.y, area.cells.size.x,
						area.cells.size.y],
				"metres": [area.cells.position.x * M, area.cells.position.y * M,
						area.cells.size.x * M, area.cells.size.y * M],
			})
		deck_rows.append({
			"id": String(entry.id), "code": entry.code, "name": entry.name, "y": entry.y,
			"areas": areas_out,
		})
	var links_out: Array = []
	for link in LINKS:
		var decks_out: Array = []
		for one in link.decks:
			decks_out.append(String(one))
		links_out.append({"kind": link.kind, "at": [link.at.x, link.at.y], "decks": decks_out,
				"label": link.label})
	var gates_out: Array = []
	for entry in GATES:
		gates_out.append({"id": String(entry.id), "anchor": entry.anchor,
				"deck": String(entry.deck), "title": entry.title})
	return {
		"format": "sector44.facility-plan",
		"version": 1,
		"cell": M,
		"axis": {"x": "east", "z": "south", "y": "up"},
		"origin": "facility-local, relative to LevelParts.FACILITY_ORIGIN",
		"decks": deck_rows,
		"links": links_out,
		"gates": gates_out,
	}
