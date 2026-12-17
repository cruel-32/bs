extends SceneTree

func _initialize():
	call_deferred("check")

func check():
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	var village = field.get_node("Meadow")
	var player = field.player
	var failures := []
	if village.distant.mesh.get_surface_count() != 1:
		failures.append("village batch")
	for pair in [[94,false],[102,false],[111,true],[102,true],[94,false]]:
		village.update_village_lod(village.CENTER + Vector3.RIGHT * pair[0])
		if village.distant.visible != pair[1] or village.detailed.visible == pair[1]:
			failures.append(pair)
	for key in village.spots:
		player.global_position = village.spots[key] + Vector3(0,0.2,2)
		for i in 25:
			await physics_frame
		if village.nearest != key or not village.prompt.visible:
			failures.append(key)
		player.combat.hp = 10
		village.prompt.pressed.emit()
		if key == "우물물 마시기" and player.combat.hp != player.combat.MAX_HP:
			failures.append("heal")
		if key == "마법등 전환" and village.lamp.visible:
			failures.append("lamp")
	for p in [Vector2(63.9,32), Vector2(64.1,32), Vector2(116,82), Vector2(-302,120), Vector2(305,-190), Vector2.ZERO]:
		var y = 0.655 if p.x == 116 else field.terrain.get_height(p.x,p.y)
		player.global_position = Vector3(p.x,y+0.4,p.y)
		player.velocity = Vector3.ZERO
		for i in 60:
			await physics_frame
		print(p, " expected ", y, " actual ",player.global_position, " tiles ",field.terrain.near_tiles.size())
		if not player.is_on_floor() or abs(player.global_position.y-y)>0.4 or field.terrain.near_tiles.size()>49 or not field.terrain.near_tiles.has(Vector2i((p/64).floor())):
			failures.append(p)
	print("Failures ",failures)
	quit(0 if failures.is_empty() else 1)
