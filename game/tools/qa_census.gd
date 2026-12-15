## Release-QA census of a level: what the shipped scene actually contains at runtime, without a GPU.
## Counts the light rig, the drawn meshes and their triangles, the VFX emitters and the pickups, and
## lists the assets the level references, so a report can quote the scene rather than the docs.
##
##   godot --headless --path game res://tools/qa_census.tscn -- --scene=res://scenes/levels/campaign.tscn
extends Node

const DEFAULT_SCENE := "res://scenes/levels/campaign.tscn"

var _scene_path := DEFAULT_SCENE


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--scene="):
			_scene_path = String(arg).trim_prefix("--scene=")
	call_deferred(&"_run")


func _run() -> void:
	var packed := load(_scene_path) as PackedScene
	if packed == null:
		print("[census] cannot load " + _scene_path)
		get_tree().quit(1)
		return
	var root := packed.instantiate()
	add_child(root)
	for i in 8:
		await get_tree().process_frame
	var lights := {"directional": 0, "omni": 0, "spot": 0, "other": 0}
	var meshes := 0
	var triangles := 0
	var surfaces := 0
	var particles := 0
	var label3d := 0
	var bodies := 0
	var areas := 0
	var materials := {}
	var assets := {}
	# One pass over the whole tree, so every number below comes from the same walk.
	for node in root.find_children("*", "", true, false):
		if node is DirectionalLight3D:
			lights["directional"] += 1
		elif node is OmniLight3D:
			lights["omni"] += 1
		elif node is SpotLight3D:
			lights["spot"] += 1
		elif node is Light3D:
			lights["other"] += 1
		if node is MeshInstance3D:
			meshes += 1
			var mesh := (node as MeshInstance3D).mesh
			if mesh:
				for s in mesh.get_surface_count():
					surfaces += 1
					var arrays := mesh.surface_get_arrays(s)
					var indices: Variant = arrays[Mesh.ARRAY_INDEX]
					var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
					if indices is PackedInt32Array and (indices as PackedInt32Array).size() > 0:
						triangles += (indices as PackedInt32Array).size() / 3
					elif verts is PackedVector3Array:
						triangles += (verts as PackedVector3Array).size() / 3
			var mat := (node as MeshInstance3D).material_override
			if mat:
				materials[mat.resource_name] = true
		if node is GPUParticles3D:
			particles += 1
		if node is Label3D:
			label3d += 1
		if node is CollisionObject3D:
			if node is Area3D:
				areas += 1
			else:
				bodies += 1
		var file := String(node.scene_file_path)
		if file != "":
			assets[file] = true
	var light_total: int = lights["directional"] + lights["omni"] + lights["spot"] + lights["other"]
	print("[census] scene %s" % _scene_path)
	print("[census] lights total %d  directional %d  omni %d  spot %d  other %d" % [
		light_total, lights["directional"], lights["omni"], lights["spot"], lights["other"]])
	print("[census] mesh instances %d  surfaces %d  triangles %d" % [meshes, surfaces, triangles])
	print("[census] particles %d  label3d %d  bodies %d  areas %d  materials %d  instanced scenes %d"
			% [particles, label3d, bodies, areas, materials.size(), assets.size()])
	print("[census-json] {\"scene\":\"%s\",\"lights\":%d,\"directional\":%d,\"omni\":%d,\"spot\":%d,"
			% [_scene_path, light_total, lights["directional"], lights["omni"], lights["spot"]]
			+ "\"meshes\":%d,\"surfaces\":%d,\"triangles\":%d,\"particles\":%d,\"bodies\":%d,\"areas\":%d}"
			% [meshes, surfaces, triangles, particles, bodies, areas])
	var names := assets.keys()
	names.sort()
	for path in names:
		print("[asset] " + String(path))
	get_tree().quit(0)
