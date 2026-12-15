## One piece of sparking facility hardware: the electric prop mesh plus its arc emitters.
##
## Used by the four `scenes/vfx/spark_*.tscn` scenes and by `SparkSpawner`. The prop meshes come from
## `art/blender/environment/structures/build_electric_props.py` (`game/assets/environment/structures/
## electric/electric_props.glb`), so the emitter always sits on the hardware that would really arc:
## a junction box's terminals, the torn ends of a cable run, a transformer's blown bushings, or the
## conduit above a dropped ceiling panel.
class_name SparkProp
extends Node3D

@export_enum("conduit_junction_box", "cable_run_torn", "transformer_broken",
		"ceiling_panel_damaged", "conduit_pipe_2m", "distribution_board")
var piece := "conduit_junction_box"
## Local positions of the arc origins.
@export var emitter_points := PackedVector3Array([0.0, 0.5, -0.12])
## Seconds between bursts, low to high.
@export var interval := Vector2(2.4, 7.0)
@export var tint := Color("22E0D6")
@export var light_energy := 6.0
@export var light_range := 7.0
@export var arc_width := 0.028
@export var intensity := 4.5
@export var spark_count := 12
@export var collide := true
@export var prop_scale := 1.0
@export var prop_yaw_deg := 0.0
## Start delay spread, so a bank of props never fires on the same frame.
@export var start_delay := Vector2(0.0, 4.0)

var emitters: Array[SparkEmitter] = []


func _ready() -> void:
	_build_prop()
	_build_collision()
	for point in emitter_points:
		var emitter := SparkEmitter.new()
		emitter.name = "Emitter_%d" % emitters.size()
		emitter.position = point
		emitter.interval = interval
		emitter.tint = tint
		emitter.arc_width = arc_width
		emitter.intensity = intensity
		emitter.light_energy = light_energy
		emitter.light_range = light_range
		emitter.spark_count = spark_count
		emitter.flicker_radius = light_range + 1.0
		emitter.start_delay = start_delay
		emitter.rotation.y = rotation.y
		add_child(emitter)
		emitters.append(emitter)


func _build_prop() -> void:
	var mesh: Mesh = StructureKit.meshes("electric").get(piece)
	if mesh == null:
		push_warning("electric prop missing: " + piece)
		return
	var node := MeshInstance3D.new()
	node.name = "Prop"
	node.mesh = mesh
	node.rotation.y = deg_to_rad(prop_yaw_deg)
	node.scale = Vector3.ONE * prop_scale
	add_child(node)


func _build_collision() -> void:
	if not collide:
		return
	var body := StaticBody3D.new()
	body.name = "PropBody"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	for entry in StructureKit.colliders("electric", piece):
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = entry[0]
		cs.shape = shape
		cs.position = entry[1]
		body.add_child(cs)


## Fires every emitter at once; used by the smoke suite and by scripted set pieces.
func fire() -> void:
	for emitter in emitters:
		emitter.fire()


func set_power(on: bool) -> void:
	for emitter in emitters:
		emitter.set_process(on)
