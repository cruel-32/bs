extends SceneTree

func _initialize() -> void:
	call_deferred("test")


func test() -> void:
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	var p = field.player
	var bag = preload("res://scripts/world/trade.gd").new("")
	field.bag = bag
	var errors := []
	var lake: Node = field.get_node("Meadow/Lakeside")
	for part in ["Water","Bridge","Planks","Reeds"]:
		var visual := lake.get_node(part) as MeshInstance3D
		if visual.mesh.get_surface_count()!=1 or not visual.get_aabb().is_finite():
			errors.append("lake mesh "+part)
	var surface := lake.get_node("Water") as MeshInstance3D
	var bed := surface.mesh.material.get_shader_parameter("bed") as Texture2D
	if bed.get_size()!=Vector2(33,25):
		errors.append("lake depth map")
	if InputMap.has_action("jump"):
		errors.append("jump binding")
	bag.purchase()
	p.combat.hp = 1
	bag.drink(p.combat)
	if bag.gold != 10 or bag.potions != 0 or p.combat.hp != 81:
		errors.append("potion")
	p.global_position = Vector3(58,1,-9)
	for i in 30:
		await physics_frame
	if field.patrols.active.has(0):
		field.patrols.active[0]._die(Vector3.RIGHT)
	if bag.gold != 13:
		errors.append("patrol reward")
	p.cam_yaw.rotation.y = 0
	for direction in [1,-1]:
		p.global_position = Vector3(116-39*direction,1.5,82)
		p.velocity = Vector3.ZERO
		for i in 30:
			await physics_frame
		p.sim_move = Vector2(direction,0)
		for i in 3650:
			await physics_frame
			if absf(p.global_position.x-116)<23 and absf(p.global_position.y-0.655)>0.1:
				errors.append("bridge deck height")
				break
			if (p.global_position.x-116)*direction >= 39:
				break
		p.sim_move = Vector2.ZERO
		print("bridge ",p.global_position)
		if (p.global_position.x-116)*direction < 39:
			errors.append("bridge")
	p.spawn_goblin("ogre")
	await physics_frame
	if not field.has_node("Ogre"):
		errors.append("ogre spawn")
	print("trails ",errors)
	quit(int(not errors.is_empty()))
