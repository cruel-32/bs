extends SceneTree

func _initialize() -> void:
	call_deferred("check")


func check() -> void:
	var exploration = load("res://scripts/world/exploration.gd")
	var path := "user://test_atlas_%d.cfg" % Time.get_ticks_usec()
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	var book = exploration.new(path)
	field.meadow.atlas = book
	var bad := []
	for i in book.points.size():
		var p: Vector2 = book.points[i]
		var height: float = field.terrain.get_height(p.x,p.y)
		field.player.global_position = Vector3(p.x,height+1.5,p.y)
		field.player.velocity = Vector3.ZERO
		for frame in 60:
			await physics_frame
		if not book.discovered.has(book.IDS[i]) or not book.visit(p).is_empty():
			bad.append(book.IDS[i])
		if i >= 8 and not field.player.is_on_floor():
			bad.append(p)
	var restored = exploration.new(path)
	if restored.discovered.size() != 12 or restored.discovered != book.discovered:
		bad.append("save")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var hud = field.player.find_children("*","Control",true,false).filter(func(n):return n.has_method("_open_map"))[0]
	hud._btns.map.pressed.emit()
	await process_frame
	var map = hud.get_child(-1)
	if not paused or map.rows.size() != 12 or map.span != 4096:
		bad.append("open")
	map.rows[0].pressed.emit()
	if map.selected != 0 or map.focus != book.points[0] or map.span != 512:
		bad.append("zoom")
	map.overview.pressed.emit()
	map.close()
	await process_frame
	if paused or not hud._top.visible:
		bad.append("resume")
	print("Atlas discoveries ",restored.discovered.size()," errors ",bad)
	quit(0 if bad.is_empty() else 1)
