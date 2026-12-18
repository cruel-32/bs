extends SceneTree
## 환경 비교용 고정 시점. 6번은 플레이어 카메라.
func _initialize():
	call_deferred("run")


func run():
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	var cam := Camera3D.new()
	field.add_child(cam)
	var prefix := OS.get_environment("SHOT_PREFIX")
	if prefix.is_empty():
		prefix = "user://grove-"
	var views := [
		[0,2,12,10,3,-15],[-16,2.2,0,-46,2,0],[-39,2,3,-54,1,0],
		[19,1.8,-12,27,2.6,-21],[81,2,82,130,1,82],[145,4,-295,0,0,0],[0,0,6,0,0,0]]
	var order := [6,0,1,2,3,4,5]
	var lake := "--lake" in OS.get_cmdline_user_args()
	var village := "--village" in OS.get_cmdline_user_args()
	if lake:
		views = [[81,2,82,130,1,82],[97,2.3,65,115,0.3,80],[112,16,54,116,0,82],[4,2,3,30,0,11]]
		order = [0,1,2,3]
	if village:
		views = [[-18,2.2,0,-46,2,0],[-40,2,3,-54,1.8,0],[-41,2,-2,-43,3.7,-12],[-48,2.1,3,-55,1.6,1],[-41,2,0,-44,3,10],[-49,2,2,-54,2.3,12]]
		order = [0,1,2,3,4,5]
	var horizon := "--horizon" in OS.get_cmdline_user_args()
	if horizon:
		views = [[0,3,6,0,4,-75],[520,14,160,672,10,160],[-594,12,-224,-704,9,-224],[224,9,-650,224,8,-736],[-160,12,588,-160,9,704],[145,5,-295,620,23,160]]
		order = [0,1,2,3,4,5]
		cam.far = field.player.camera.far
	var air := "--air" in OS.get_cmdline_user_args()
	if air:
		views = [[0,1.7,9,1,1.2,-4],[19,1.8,-12,27,2.6,-21],[-39,6,4,-47,7,-11],[92,1.7,-67,92,0.9,-73],[0,2,8,4,5,-12]]
		order = [0,1,2,3,4]
	if "--grass" in OS.get_cmdline_user_args():
		# 이전 시야에 남은 청크까지 포함해 돌아본 상황을 재현한다.
		for point in [Vector3(0,0,-32),Vector3(0,0,6)]:
			field.grass.stream(point)
			while not field.grass.pending.is_empty():
				field.grass.stream(point)
		views = [[0,1.7,9,1,1.2,-4],[0,5,9,0,0,-24]]
		order = [0,1]
		air = true
	if "--camp" in OS.get_cmdline_user_args():
		views = [[92,1.7,-67,92,0.9,-73],[85,3,-64,92,1.3,-75],[92,7,-4,92,2,-75],[92,7,10,92,2,-75]]
		order = [0,1,2,3]
		air = true
	for i in order:
		var v = views[i]
		var y = field.terrain.get_height(v[0],v[2])
		if i!=6 and (i>0 or lake or village or horizon or air):
			field.player.global_position = Vector3(v[0],y+0.2,v[2])
			if air:
				field.player.global_position += Vector3.BACK*2
		cam.global_position = Vector3(v[0],y+v[1],v[2])
		if i==6:
			field.player.camera.current = true
		else:
			cam.current = true
			cam.look_at(Vector3(v[3],v[4],v[5]))
		for frame in (5 if horizon else 3):
			await process_frame
		await RenderingServer.frame_post_draw
		print(i," calls/prim/mem/fps ",root.get_render_info(0,2)," ",root.get_render_info(0,1)," ",OS.get_static_memory_usage()," ",Engine.get_frames_per_second())
		root.get_texture().get_image().save_png(prefix+str(i)+".png")
	quit()
