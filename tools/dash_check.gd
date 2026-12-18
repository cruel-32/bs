extends SceneTree

func _initialize():
	call_deferred("run")


func run():
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	var p = field.player
	var c = p.combat
	var errors := []
	p.cam_yaw.rotation.y = 0
	p.camera.fov = 57.0
	for i in 6:
		p.global_position = Vector3(0,0.1,6)
		p.model.rotation.y = 0
		for j in 130 if i else 12:
			await physics_frame
		if i==2 or i==3:
			c.press_attack()
			await physics_frame
			c.release_attack()
			for j in 5:
				await physics_frame
		var start: Vector3 = p.global_position
		var input: Vector2 = [Vector2.UP,Vector2.ZERO,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN,Vector2.UP][i]
		var clip: String = ["front","back","left","right","front","front"][i]
		if i==0:
			p.model.play_action("glasses")
		c.press_dash(input)
		if p.model.is_playing("glasses") or p.model.is_playing("hair"):
			errors.append(["idle overlap",i])
		if not p.model.is_playing("dodge_"+clip):
			errors.append(["clip",i])
		if i==4:
			c.press_dash(Vector2.LEFT)
		for j in 55:
			await physics_frame
			if i==5 and j==4:
				c.press_guard()
			if p.camera.fov>60.51 or p.camera.fov<56.99:
				errors.append(["lens",i,p.camera.fov])
		var target := Vector3(input.x,0,input.y)*2.5
		if i==1:
			target = Vector3.BACK*2.5
		if i==4:
			target += Vector3.LEFT*2.5
		var offset: Vector3 = p.global_position-start
		print("case ",i," displacement ",offset)
		if (i!=5 and offset.distance_to(target)>0.1) or (i==5 and offset.length()>2):
			errors.append(["distance",i,offset])
		if p.get_node("DashWind").visible or absf(p.camera.fov-57)>0.01 or p.model.is_playing("dodge_"+clip):
			errors.append(["recovery",i])
		c.release_guard()
	print("dash errors ",errors)
	quit(int(not errors.is_empty()))
