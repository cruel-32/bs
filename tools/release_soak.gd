extends SceneTree
## 60Hz 물리 96,000틱. 실제 단말의 프레임 속도나 발열을 측정하지 않는다.
const ROUTE := [Vector2(1152,600),Vector2(-1440,832),Vector2(576,-1344),Vector2(-768,1232)]
const LEG := 6000


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	field.meadow.atlas = preload("res://scripts/world/exploration.gd").new("")
	var player = field.player
	var ground = field.terrain
	var crossings := 0
	var previous := Vector2i.ZERO
	var peak := 0
	var baseline := {}
	var lowest := INF
	var errors := []
	for leg in 16:
		var start: Vector2 = ROUTE[leg%ROUTE.size()]
		player.global_position = Vector3(start.x,ground.get_height(start.x,start.y)+0.5,start.y)
		player.velocity = Vector3.ZERO
		player.cam_yaw.rotation.y = 0
		for tick in LEG:
			player.sim_run = true
			player.sim_move = Vector2.RIGHT if tick%2400 < 1200 else Vector2.LEFT
			await physics_frame
			var pos: Vector3 = player.global_position
			var key := Vector2i(floori(pos.x/64),floori(pos.z/64))
			if tick > 1 and key != previous:
				crossings += 1
			previous = key
			if tick%30 == 0 and tick > 0:
				lowest = minf(lowest,pos.y-ground.get_height(pos.x,pos.z))
				peak = maxi(peak,get_node_count())
				if not pos.is_finite() or lowest < -1.0 or ground.collisions.size()>49 or ground._tiles.size()>144:
					errors.append([leg,tick,pos])
					break
		var route := leg%ROUTE.size()
		if not baseline.has(route):
			baseline[route] = get_node_count()
		elif get_node_count() > baseline[route]+25:
			errors.append(["node growth",route,baseline[route],get_node_count()])
		print("leg ",leg+1," crossings ",crossings," nodes ",get_node_count()," static MiB ",OS.get_static_memory_usage()/1048576.0)
		if not errors.is_empty():
			break
	print("peak nodes ",peak," minimum clearance ",lowest," errors ",errors)
	quit(0 if errors.is_empty() and crossings>100 else 1)
