extends Node

func _ready() -> void:
	var sc := (load("res://scenes/vfx/showcase.tscn") as PackedScene).instantiate()
	add_child(sc)
	await get_tree().process_frame
	print("weapon spawner ", sc._rifle_fx._spawner)
	var fx = sc.spawner.spawn_muzzle_flash(VFX.Weapon.RIFLE, Vector3(0, 1.5, 0), Vector3.FORWARD)
	print("returned ", fx, " counts ", sc.spawner.live_counts())
	await get_tree().process_frame
	print("after frame counts ", sc.spawner.live_counts(), " visible ", fx.visible if fx else null)
	if fx:
		print("flash pos ", fx.global_position, " scale ", fx.scale)
		for c in fx.get_node("Flash").get_children():
			print("   ", c.name, " vis ", (c as Node3D).visible)
		print(" light vis ", (fx.get_node("Light") as OmniLight3D).visible)
	get_tree().quit()
