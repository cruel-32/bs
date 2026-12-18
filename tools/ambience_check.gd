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
	fx.set_process(false)
	p.global_position = f.cave.to_global(Vector3(0,1,-14))
	fx._process(0.016)
	if fx.visible:
		errors.append("cave")
	p.global_position = fx.CAMP
	fx._process(0.016)
	if not fx.visible or not fx.groups.Flames.visible or not fx.groups.Sparks.visible:
		errors.append("camp")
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
