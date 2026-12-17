extends SceneTree

func _initialize():
	call_deferred("check")

func check():
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	field.meadow.atlas = preload("res://scripts/world/exploration.gd").new("")
	var village = field.get_node("Meadow")
	var player = field.player
	var failures := []
	var cached: Dictionary = village.village_meshes.duplicate()
	if cached.size()!=9:
		failures.append("village mesh count")
	for mesh in cached.values():
		if mesh.get_surface_count()!=1 or not mesh.get_aabb().is_finite():
			failures.append("village surface")
	for label in ["바람꽃 여관","모루 대장간","별빛 잡화점"]:
		var house = village.detailed.get_node_or_null(label)
		if not house or house.get_child_count()!=1 or house.get_child(0).text!=label:
			failures.append(label)
	# 근거리 묶음에서 실제로 도달할 수 있는 원경 메시와 전환 순서를 검사한다.
	var stages := {}
	for item in field.find_children("*", "MultiMeshInstance3D", true, false):
		if item.visibility_parent.is_empty():
			continue
		var parent = item.get_node(item.visibility_parent)
		if parent is MultiMeshInstance3D:
			if parent.visibility_parent.is_empty() or parent.multimesh.instance_count != item.multimesh.instance_count:
				failures.append("pine billboard")
				continue
			var forest = parent.get_node(parent.visibility_parent)
			if forest.visibility_range_begin <= parent.visibility_range_begin:
				failures.append("pine range")
		elif parent is MeshInstance3D:
			stages[int(parent.visibility_range_begin)] = true
			if parent.mesh.get_surface_count() != 1 or parent.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				failures.append("cluster surface")
	for distance in [92,112,355]:
		if not stages.has(distance):
			failures.append(distance)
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
		if key == "리아의 노점":
			var shop = get_first_node_in_group("trade_hud").get_child(-1)
			if not paused or not shop.has_method("close"):
				failures.append("shop")
			else:
				shop.close()
				await process_frame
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
	for key in cached:
		if village.village_meshes.get(key)!=cached[key]:
			failures.append("village mesh rebuilt")
	for part in ["Apothecary","Cart","바람꽃 여관","모루 대장간","별빛 잡화점"]:
		if not village.detailed.has_node(part):
			failures.append("missing after return "+part)
	print("Failures ",failures)
	quit(0 if failures.is_empty() else 1)
