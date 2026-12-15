## Places the electricity feature around a structure interior.
##
## The four spark props (`scenes/vfx/spark_junction.tscn`, `spark_conduit`, `spark_transformer`,
## `spark_ceiling_panel`) are reusable scenes; this spawner is how a level uses them: it instances a
## prop at a point in the world, offsets its start delay so a bank never fires in unison, and keeps
## the list so tests and scripted set pieces can find and fire them.
##
##   var sparks := SparkSpawner.new()
##   add_child(sparks)
##   sparks.spawn("junction", Transform3D(Basis(), anchor))
class_name SparkSpawner
extends Node3D

const SCENES := {
	"junction": preload("res://scenes/vfx/spark_junction.tscn"),
	"conduit": preload("res://scenes/vfx/spark_conduit.tscn"),
	"transformer": preload("res://scenes/vfx/spark_transformer.tscn"),
	"ceiling": preload("res://scenes/vfx/spark_ceiling_panel.tscn"),
}

## Seconds spread of start delays across every prop this spawner adds.
@export var stagger := 4.5
@export var seed_value := 1344

var props: Array[SparkProp] = []
var _count := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = seed_value


## Adds one prop of `kind` ("junction", "conduit", "transformer", "ceiling") at `xform`.
func spawn(kind: String, xform: Transform3D, opts := {}) -> SparkProp:
	var packed: PackedScene = SCENES.get(kind)
	if packed == null:
		push_warning("unknown spark prop: " + kind)
		return null
	var prop := packed.instantiate() as SparkProp
	if prop == null:
		return null
	prop.name = "Spark_%s_%02d" % [kind, _count]
	_count += 1
	prop.transform = xform
	if opts.has("tint"):
		prop.tint = opts["tint"]
	if opts.has("light_energy"):
		prop.light_energy = float(opts["light_energy"])
	if opts.has("interval"):
		prop.interval = opts["interval"]
	if opts.has("scale"):
		prop.prop_scale = float(opts["scale"])
	var slot := float(_count - 1) / maxf(1.0, float(_count))
	prop.start_delay = Vector2(_rng.randf_range(0.0, maxf(stagger, 0.01)) + slot * 0.3,
			stagger + 1.5)
	add_child(prop)
	props.append(prop)
	return prop


## Places a batch: each entry is [kind: String, xform: Transform3D] or a Dictionary with those keys.
func spawn_batch(entries: Array) -> void:
	for entry in entries:
		if entry is Dictionary:
			spawn(String(entry.get("kind", "junction")), entry.get("xform", Transform3D.IDENTITY),
					entry.get("opts", {}))
		else:
			spawn(String(entry[0]), entry[1])


func count() -> int:
	return props.size()


func fire_all() -> void:
	for prop in props:
		prop.fire()
