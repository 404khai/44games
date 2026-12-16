## The light census: what lights a scene contains, which of them cast shadows, and how many of those
## the player's view actually pays for.
##
## One walk of the tree produces the rows; `in_view()` answers the question a frame budget cares about,
## which is not "how many lights does the level have" but "how many shadow maps is this view paying
## for". The view frustum is built from the camera pose by hand instead of read off a `Camera3D`:
## a headless run has no viewport to take an aspect ratio from, and the guard has to test exactly the
## views a player stands in.
##
## `tools/light_census.gd` measures with this; `tests/shadow_budget_test.tscn` fails the build with it.
class_name LightCensus
extends RefCounted

## The views every shadow-budget number is quoted from: the drop zone, the compound, the yard, an
## interior room, a combat encounter on the yard, and the bomb chamber. Each one is a point relative to
## a level anchor hook plus what it looks at, so a view stays on its beat when the level moves under it.
const VIEWS: Array[Dictionary] = [
	{"name": "drop", "anchor": "drop", "eye": Vector3(0.0, 1.7, 0.0), "look": "compound_gate"},
	{"name": "compound", "anchor": "compound", "eye": Vector3(0.0, 1.7, 0.0),
		"look_at": Vector3(0.0, 9.0, 26.0)},
	{"name": "yard", "anchor": "yard", "eye": Vector3(0.0, 1.7, 0.0),
		"look_at": Vector3(4.0, 4.0, 12.0)},
	{"name": "interior", "anchor": "facility_l0", "eye": Vector3(0.0, 1.6, 0.0),
		"look_at": Vector3(0.0, 1.2, -12.0)},
	{"name": "combat", "anchor": "yard", "eye": Vector3(-2.0, 1.7, -6.0),
		"look_at": Vector3(3.0, 1.4, 2.0)},
	{"name": "chamber", "anchor": "chamber", "eye": Vector3(0.0, 1.6, 0.0),
		"look_at": Vector3(-6.0, 1.0, -3.0)},
]

const FOV := 74.0
const ASPECT := 16.0 / 9.0


## One row per light: what it is, what it throws, and what it was authored to do. The shape is the
## contract between the census, the budget and the guard, so every one of them reads the same numbers
## through this function instead of building its own dictionary.
static func row(light: Light3D) -> Dictionary:
	var kind := "other"
	var range := 0.0
	if light is SpotLight3D:
		kind = "spot"
		range = (light as SpotLight3D).spot_range
	elif light is OmniLight3D:
		kind = "omni"
		range = (light as OmniLight3D).omni_range
	elif light is DirectionalLight3D:
		kind = "directional"
		range = 600.0
	# `casting` is what the light was *authored* to do, not what it is doing this frame: the shadow
	# budget turns shadows off at runtime, and a census of a running frame would only ever report the
	# budget's own output. The authored flag is recorded by the budget runner the first time it sees a
	# light; a scene no runner has touched reports its own `shadow_enabled`.
	var authored := light.shadow_enabled
	if light.has_meta(ShadowBudget.AUTHORED_META):
		authored = bool(light.get_meta(ShadowBudget.AUTHORED_META))
	return {
		"light": light, "name": String(light.name), "kind": kind,
		"position": light.global_position, "range": range,
		"energy": light.light_energy, "casting": authored, "shadow": light.shadow_enabled,
	}


## Every light in the tree, with the numbers that decide whether its shadow can be seen.
static func scan(root: Node) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for node in root.find_children("*", "Light3D", true, false):
		var entry := row(node as Light3D)
		entry["path"] = String(root.get_path_to(node))
		rows.append(entry)
	return rows


static func totals(rows: Array[Dictionary]) -> Dictionary:
	var counts := {"lights": rows.size(), "directional": 0, "omni": 0, "spot": 0, "other": 0,
			"casting": 0, "casting_spots": 0, "casting_omnis": 0, "casting_directional": 0,
			"casting_live": 0}
	for row in rows:
		counts[row["kind"]] += 1
		if row["shadow"]:
			counts["casting_live"] += 1
		if row["casting"]:
			counts["casting"] += 1
			if row["kind"] == "spot":
				counts["casting_spots"] += 1
			elif row["kind"] == "omni":
				counts["casting_omnis"] += 1
			elif row["kind"] == "directional":
				counts["casting_directional"] += 1
	return counts


## Where a named view stands and what it looks at, resolved against the level's own anchor hooks.
static func place(view: Dictionary, hooks: Dictionary) -> Dictionary:
	var base: Variant = hooks.get(view["anchor"])
	if not (base is Vector3):
		return {}
	var eye: Vector3 = (base as Vector3) + (view["eye"] as Vector3)
	if view.has("look"):
		var target: Variant = hooks.get(view["look"])
		if not (target is Vector3):
			return {}
		return {"eye": eye, "look": (target as Vector3) + Vector3(0.0, 1.4, 0.0)}
	return {"eye": eye, "look": eye + (view["look_at"] as Vector3)}


## Lights the view is paying for: those whose influence sphere touches the frustum, and of those, how
## many cast shadows (each of those is an extra pass over the world) and how many sit inside the
## shadow budget's key radius.
static func in_view(rows: Array[Dictionary], eye: Vector3, look: Vector3,
		radius := ShadowBudget.KEY_RADIUS) -> Dictionary:
	var planes := frustum_planes(eye, look, FOV, ASPECT)
	var total := 0
	var casting := 0
	var casting_near := 0
	for row in rows:
		var centre: Vector3 = row["position"]
		if not sphere_in_frustum(planes, centre, maxf(float(row["range"]), 1.0)):
			continue
		total += 1
		if not row["casting"]:
			continue
		casting += 1
		if centre.distance_to(eye) <= radius:
			casting_near += 1
	return {"lights": total, "casting": casting, "casting_near": casting_near}


## The view frustum from a camera pose. `d` is the plane's own normal dotted with a point on it, which
## is what `Plane.distance_to()` measures against.
static func frustum_planes(eye: Vector3, look: Vector3, fov: float, aspect: float) -> Array[Plane]:
	var forward := (look - eye).normalized()
	if forward.length_squared() < 0.5:
		forward = Vector3.FORWARD
	var right := forward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.5:
		right = Vector3.RIGHT
	var up := right.cross(forward).normalized()
	var half_v := deg_to_rad(fov) * 0.5
	var half_h := atan(tan(half_v) * aspect)
	var left := (forward * sin(half_h) + right * cos(half_h)).normalized()
	var right_plane := (forward * sin(half_h) - right * cos(half_h)).normalized()
	var top := (forward * sin(half_v) - up * cos(half_v)).normalized()
	var bottom := (forward * sin(half_v) + up * cos(half_v)).normalized()
	return [
		Plane(left, left.dot(eye)),
		Plane(right_plane, right_plane.dot(eye)),
		Plane(top, top.dot(eye)),
		Plane(bottom, bottom.dot(eye)),
		Plane(forward, forward.dot(eye + forward * 0.05)),
		Plane(-forward, -forward.dot(eye + forward * 600.0)),
	]


static func sphere_in_frustum(planes: Array[Plane], centre: Vector3, radius: float) -> bool:
	for plane in planes:
		if plane.distance_to(centre) < -radius:
			return false
	return true
