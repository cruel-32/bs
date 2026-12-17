extends SceneTree
## godot --headless --fixed-fps 60 -s tools/regions_check.gd
func _initialize() -> void:
	call_deferred("check")


func check() -> void:
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	field.meadow.atlas = preload("res://scripts/world/exploration.gd").new("")
	var terrain = field.terrain
	var meadow = field.meadow
	var player = field.player
	var errors := []
	var counts := []
	meadow._light(false)
	field.spawn_goblin(Vector3(6,0,6))
	var goblin = get_nodes_in_group("enemy")[0]
	for lap in 2:
		for p in [Vector2(672,160),Vector2(224,-736),Vector2(-704,-224),Vector2(-160,704),Vector2(896,0),Vector2(-896,0),Vector2(1900,0),Vector2(-1900,0),Vector2(-46,0)]:
			var height: float = terrain.get_height(p.x,p.y)
			player.velocity = Vector3.ZERO
			player.global_position = Vector3(p.x,height+0.6,p.y)
			for i in 98:
				await physics_frame
			if not player.is_on_floor() or absf(player.global_position.y-height)>0.5 or not terrain.ground_loaded(player.global_position):
				errors.append(["ground",p,player.global_position])
			if terrain.collisions.size()>49 or terrain.collisions.size()!=terrain.near_tiles.size() or meadow.forest.active.size()>110:
				errors.append(["limits",p])
			for origin in terrain.blocks:
				var whole: bool = terrain.blocks[origin].visible
				for z in terrain.GROUP:
					for x in terrain.GROUP:
						var key: Vector2i = origin+Vector2i(x,z)
						if whole == terrain._tiles.has(key) or (whole and terrain.near_tiles.has(key)):
							errors.append(["coverage",key])
			if terrain.at_post(p,1) and not meadow.buildings.has(p):
				errors.append(["post",p])
			if p.x == -46:
				if not meadow.buildings.is_empty() or meadow.detailed == null or meadow.lamp.visible or meadow.nearest != "우물물 마시기":
					errors.append("village")
				counts.append(get_node_count())
			elif meadow.detailed != null or goblin.global_position.y < -1:
				errors.append(["unload",p])
			print(p," ground ",terrain.collisions.size()," forest ",meadow.forest.active.size())
	if counts[1] > counts[0]+5:
		errors.append("node growth")
	print("Return node counts ",counts," errors ",errors)
	quit(0 if errors.is_empty() else 1)
