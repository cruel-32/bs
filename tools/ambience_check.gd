extends SceneTree

func _initialize():
	call_deferred("run")


func run():
	var f = load("res://scenes/main.tscn").instantiate()
	root.add_child(f)
	var fx = f.ambience
	var p = f.player
	var errors := []
	for i in 8:
		await physics_frame
	if fx.groups.Pollen.multimesh.visible_instance_count != [0,0,42,76][f.quality]:
		errors.append("pollen density")
	var start = fx.clock
	paused = true
	await process_frame
	await process_frame
	if fx.clock != start:
		errors.append("pause")
	paused = false
	p.sim_move = Vector2.RIGHT
	var emitted := false
	for i in 90:
		await physics_frame
		emitted = emitted or not fx.prints.is_empty()
	p.sim_move = Vector2.ZERO
	for i in 45:
		await physics_frame
	if not emitted or not fx.prints.is_empty():
		errors.append("step lifetime")
	# 9.4 연속 대시로 16m 풀 청크와 64m 지형 경계(x=0)를 함께 통과한다.
	p.global_position = Vector3(-2,0.1,6)
	p.cam_yaw.rotation.y = 0
	for i in 20:
		await physics_frame
	var origin = p.global_position
	p.combat.press_dash(Vector2.RIGHT)
	p.combat.press_dash(Vector2.RIGHT)
	var wake := false
	for i in 38:
		await physics_frame
		wake = wake or fx.grass.get_shader_parameter("trail").length()>0.5
	if origin.x>=0 or p.global_position.x<=0 or p.global_position.distance_to(origin)<4.5 or not wake or not p.is_on_floor():
		errors.append(["dash crossing",origin,p.global_position,wake])
	for chunk in f.grass.active.values():
		if chunk and chunk.visibility_range_end < f.grass.fade_end + chunk.custom_aabb.size.length()*0.5 - 0.001:
			errors.append("grass culled before fade")
			break
	fx.set_process(false)
	p.global_position = f.cave.to_global(Vector3(0,1,-14))
	fx._process(0.016)
	if fx.visible:
		errors.append("cave")
	p.global_position = fx.CAMP
	fx._process(0.016)
	if not fx.visible or not fx.groups.Flames.visible or not fx.groups.Sparks.visible:
		errors.append("camp")
	for id in ["CampCanvas","CampDetails"]:
		var view = f.meadow.get_node(id)
		if view.mesh.get_surface_count()!=1 or not view.get_aabb().is_finite():
			errors.append(id)
	var midpoint = fx.CAMP.lerp(f.meadow.CENTER,0.5)
	f.meadow.detailed.show()
	fx._hearth(midpoint)
	var strength = fx.groups.Smoke.material_override.get_shader_parameter("strength")
	if not (0 < strength.x and strength.x < strength.y and strength.y < 1):
		errors.append("overlap fade")
	fx._hearth(fx.CAMP+Vector3.RIGHT*86)
	if fx.groups.Flames.visible or fx.groups.Sparks.visible or fx.groups.Smoke.visible:
		errors.append("camp range")
	var count = fx.chimneys.size()
	f.meadow.stream_regions(Vector3(850,0,0))
	fx._hearth(f.meadow.CENTER)
	if fx.groups.Smoke.visible:
		errors.append("unload")
	f.meadow.stream_regions(f.meadow.CENTER)
	f.meadow.detailed.show()
	fx._hearth(f.meadow.CENTER)
	if count==0 or count!=fx.chimneys.size() or fx.groups.Smoke.multimesh.visible_instance_count!=count*[0,3,6,8][f.quality]:
		errors.append("chimney cache")
	if fx.get_child_count()!=8:
		errors.append("pool size")
	print("ambience tier=",f.quality," chimneys=",count," errors=",errors)
	quit(int(not errors.is_empty()))
