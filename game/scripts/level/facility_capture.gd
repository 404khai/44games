## Capture rig for the works: the same in-engine rig the island uses, with the viewpoints derived
## from the level's own anchors so a still can never drift off the geometry it is meant to show.
##
##   xvfb-run -a godot --path game --resolution 1600x900 res://scenes/levels/facility_capture.tscn \
##       -- --capture --out /tmp/shots
extends "res://scripts/level/level_capture.gd"

const O := LevelParts.FACILITY_ORIGIN


func _ready() -> void:
	settle_frames = 5
	views = route_views() if OS.get_cmdline_user_args().has("--playthrough") else _build_views()
	# Stills are judged on the world, not on the HUD: every interface layer stays out of frame.
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	super()


func _build_views() -> Array[Dictionary]:
	return [
		# The approach: wall, fence, gate posts and the stencilled gate number.
		{"name": "01_approach", "eye": O + Vector3(4.0, 10.0, -52.0),
			"target": O + Vector3(12.0, 2.4, -8.0), "fov": 54.0},
		# The fence close-up: ladder, walkway on gantry feet, angled top, hazard band.
		{"name": "02_fence", "eye": O + Vector3(-4.0, 2.4, -22.0),
			"target": O + Vector3(-9.0, 3.4, -15.0), "fov": 66.0},
		# The yard from the gate: the works, the overhead runs, the lift headframe.
		{"name": "03_yard", "eye": O + Vector3(14.0, 2.2, -13.0),
			"target": O + Vector3(34.0, 6.0, 20.0), "fov": 70.0},
		# The complex from outside the wall, three-quarter aerial.
		{"name": "04_complex", "eye": O + Vector3(-52.0, 30.0, -52.0),
			"target": O + Vector3(20.0, 4.0, 18.0), "fov": 58.0},
		# The yard services: gantries, conveyor, trenches, fuel farm.
		{"name": "05_services", "eye": O + Vector3(20.0, 9.0, 6.0),
			"target": O + Vector3(44.0, 3.0, 30.0), "fov": 68.0},
		# The motor pool annex, seen from the yard.
		{"name": "06_motor_pool", "eye": O + Vector3(-2.0, 4.0, 2.0),
			"target": O + Vector3(-22.0, 2.5, 11.0), "fov": 70.0},
		# The insertion plate: the drop lands here, outside the fence, in the reeds.
		{"name": "13_insertion", "eye": O + Vector3(26.0, 1.9, -24.0),
			"target": O + Vector3(24.0, 3.2, -13.0), "fov": 74.0},
		# The gate line from above the walkway the Wardens are posted on.
		{"name": "07_walkway", "eye": O + Vector3(9.0, 6.4, -14.0),
			"target": O + Vector3(-6.0, 4.2, -16.5), "fov": 72.0},
		# Service deck: the pump hall, water, cable trays and sparks.
		{"name": "08_service", "eye": O + Vector3(46.0, DeepLevels.U1 + 2.2, 22.0),
			"target": O + Vector3(52.0, DeepLevels.U1 + 0.8, 19.0), "fov": 70.0},
		# The gallery: the tight corridor under the trays.
		{"name": "09_gallery", "eye": O + Vector3(45.0, DeepLevels.U1 + 1.8, 26.0),
			"target": O + Vector3(60.0, DeepLevels.U1 + 1.4, 26.0), "fov": 72.0},
		# The secure deck: the vault airlock and the disc standing open behind it.
		{"name": "10_vault", "eye": O + Vector3(37.5, DeepLevels.U2 + 1.8, 31.0),
			"target": O + Vector3(44.0, DeepLevels.U2 + 1.4, 26.0), "fov": 70.0},
		# The bomb chamber: the cradle, the hazard floor, the one warm light.
		{"name": "11_chamber", "eye": O + Vector3(57.0, DeepLevels.U2 + 2.4, 31.0),
			"target": O + Vector3(62.0, DeepLevels.U2 + 0.9, 26.0), "fov": 68.0},
		# The works interior at L1: the same kit and the same practicals the sub-levels use, so a
		# cone or wash change can be judged above ground as well as below it.
		{"name": "14_works_l1", "eye": O + Vector3(5.0, -8.0 + 1.9, 6.5),
			"target": O + Vector3(14.0, -8.0 + 1.5, 2.5), "fov": 74.0},
		# The lift head from the yard: the way down reads from the whole compound.
		{"name": "12_lift_head", "eye": O + Vector3(36.0, 6.0, 18.0),
			"target": O + Vector3(42.0, 8.0, 34.0), "fov": 66.0},
	]


## The descent route, flown in order for the walkthrough recording.
func route_views() -> Array[Dictionary]:
	return [
		{"name": "route_approach", "eye": O + Vector3(10.0, 3.4, -40.0),
			"target": O + Vector3(10.0, 3.0, -16.0), "fov": 64.0},
		{"name": "route_ladder", "eye": O + Vector3(-10.0, 2.0, -21.0),
			"target": O + Vector3(-10.0, 4.0, -16.0), "fov": 64.0},
		{"name": "route_walkway", "eye": O + Vector3(-6.0, 5.4, -14.6),
			"target": O + Vector3(14.0, 2.0, -6.0), "fov": 66.0},
		{"name": "route_yard", "eye": O + Vector3(14.0, 2.4, -10.0),
			"target": O + Vector3(26.0, 4.0, 14.0), "fov": 68.0},
		{"name": "route_stair", "eye": O + Vector3(32.0, -1.0, 26.0),
			"target": O + Vector3(32.0, -12.0, 28.0), "fov": 70.0},
		{"name": "route_service", "eye": O + Vector3(38.0, DeepLevels.U1 + 1.8, 26.0),
			"target": O + Vector3(50.0, DeepLevels.U1 + 1.2, 26.0), "fov": 70.0},
		{"name": "route_secure", "eye": O + Vector3(38.0, DeepLevels.U2 + 1.8, 27.0),
			"target": O + Vector3(46.0, DeepLevels.U2 + 1.2, 29.0), "fov": 70.0},
		{"name": "route_chamber", "eye": O + Vector3(56.0, DeepLevels.U2 + 2.6, 30.0),
			"target": O + Vector3(62.0, DeepLevels.U2 + 0.8, 26.0), "fov": 68.0},
	]
