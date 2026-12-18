extends SceneTree

func _initialize():
	call_deferred("run")


func run():
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	var line = field.get_node("HeroLineup")
	var errors := []
	for pass_id in 2:
		var deadline := Time.get_ticks_msec()+30000
		while line.cursor<line.MODELS.size() and Time.get_ticks_msec()<deadline:
			await process_frame
			OS.delay_msec(5)
		if line.get_child_count()!=2*line.MODELS.size():
			errors.append("missing models or labels")
		for entry in line.MODELS:
			var model = line.get_node_or_null(entry[0])
			if not model:
				errors.append(entry[0])
				continue
			var body = model.find_children("*","MeshInstance3D",true,false)[0]
			var box: AABB = body.global_transform * body.get_aabb()
			if absf(box.position.y)>0.01 or absf(box.size.y-1.62)>0.01 or not body.material_override.get_shader_parameter("albedo_tex"):
				errors.append(entry[0])
		if pass_id==0:
			field.player.global_position = Vector3(55,0,6)
			for j in 4:
				await process_frame
			if line.get_child_count()!=0:
				errors.append("unload")
			field.player.global_position = Vector3(0,0.1,6)
	print("lineup errors ",errors)
	quit(int(not errors.is_empty()))
