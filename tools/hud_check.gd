extends SceneTree
## godot --headless --fixed-fps 60 -s tools/hud_check.gd
## BS_TOUCH=1 환경에서도 같은 시나리오로 검증한다.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	await process_frame
	await process_frame
	var hud: Control
	for control in field.player.find_children("*", "Control", true, false):
		if control.has_method("_open_guide"):
			hud = control
			break
	assert(hud != null)
	var meadow = field.get_node("Meadow")
	hud._btns.menu.pressed.emit()
	assert(meadow.stats.visible and meadow.record_button.visible)
	hud._btns.menu.pressed.emit()
	assert(not meadow.stats.visible and not meadow.record_button.visible)
	var pop := preload("res://scripts/ui/damage_pop.gd").new()
	field.add_child(pop)
	pop.show_hit(field.player.global_position + Vector3.UP, 16, Color.WHITE, true)
	var initial := get_nodes_in_group("enemy").size()
	for step in ["skip", "cancel", "escape", "accept"]:
		hud._open_guide()
		await process_frame
		var guide = hud.get_child(-1)
		assert(paused and not hud._top.visible)
		assert(not pop.visible)
		guide._line.visible_ratio = 1.0
		assert(guide._line.get_line_count() == 2)
		assert(guide._line.get_rect().end.y < 330)
		assert(guide._panel.global_position.is_equal_approx(hud.get_global_rect().get_center()))
		if step != "skip":
			guide._forward.pressed.emit()
			assert(guide._confirming and paused)
		match step:
			"accept":
				guide._forward.pressed.emit()
			"escape":
				var event := InputEventAction.new()
				event.action = "ui_cancel"
				event.pressed = true
				guide._input(event)
			_:
				guide._back.pressed.emit()
		await process_frame
		assert(not paused and hud._top.visible)
		assert(get_nodes_in_group("enemy").size() == initial + int(step == "accept"))
	print("HUD checks passed")
	quit()
