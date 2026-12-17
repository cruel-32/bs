extends SceneTree
## BS_TOUCH=1 godot --headless --fixed-fps 60 -s tools/release_check.gd

func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	field.meadow.atlas = preload("res://scripts/world/exploration.gd").new("")
	var player = field.player
	var errors := []
	for i in 20:
		await physics_frame
	var touch = player.find_children("*","Control",true,false).filter(func(n):return n.has_method("_stick_home"))[0]
	var hud = touch.hud
	var down := InputEventScreenTouch.new()
	down.pressed = true
	down.position = touch._stick_home()
	touch._input(down)
	var drag := InputEventScreenDrag.new()
	drag.position = down.position+Vector2(90,0)
	touch._input(drag)
	player.press_guard(true)
	if player.sim_move == Vector2.ZERO or not player.combat.guard_held:
		errors.append("touch setup")
	root.propagate_notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	root.propagate_notification(MainLoop.NOTIFICATION_APPLICATION_RESUMED)
	if player.sim_move != Vector2.ZERO or player.combat.guard_held or touch._stick_id != -1:
		errors.append("input stuck on resume")
	player.sim_move = Vector2.ZERO
	player.press_guard(false)
	# 새총 공격 준비 중 지도 일시정지와 먼 지역 이동
	for button in hud.get_children():
		if button is Button and button.text.contains("새총"):
			button.pressed.emit()
	var enemy = get_nodes_in_group("enemy")[0]
	var director = field.get_node("EnemyDirector")
	for i in 240:
		await physics_frame
		if enemy._state == "windup":
			break
	if not director.holds(enemy) or director.used("ranged") != 1:
		errors.append("slinger setup")
	hud._btns.map.pressed.emit()
	var attack_time = enemy._t
	for i in 6:
		await process_frame
	if not paused or enemy._t != attack_time:
		errors.append("map pause")
	hud.get_child(-1).close()
	player.global_position = Vector3(672,0.6,160)
	player.velocity = Vector3.ZERO
	for i in 30:
		await physics_frame
	if director.holds(enemy) or enemy._state == "windup":
		errors.append("distant enemy holds attack")
	player.spawn_goblin("slinger")
	var next = get_nodes_in_group("enemy")[-1]
	player.spawn_goblin()
	var shots := []
	field.child_entered_tree.connect(func(node):
		if node.get_script() == preload("res://scripts/combat/sling_rock.gd"):
			shots.append(node.get_instance_id())
	)
	var acquired := false
	for i in 220:
		await physics_frame
		if director.holds(next):
			acquired = true
		if not shots.is_empty():
			break
	if shots.is_empty():
		errors.append("no projectile")
	if not acquired:
		errors.append("second slinger blocked")
	# 공격 중 실제 64m 경계를 달려서 넘는다.
	player.global_position = Vector3(702,field.terrain.get_height(702,160)+0.2,160)
	player.cam_yaw.rotation.y = 0
	player.velocity = Vector3.ZERO
	for i in 15:
		await physics_frame
	player.spawn_goblin("slinger")
	var attacker = get_nodes_in_group("enemy")[-1]
	for i in 240:
		await physics_frame
		if attacker._state == "windup":
			break
	if attacker._state != "windup":
		errors.append("boundary attack setup")
	player.sim_move = Vector2.RIGHT
	player.sim_run = true
	for i in 75:
		await physics_frame
		if not field.terrain.ground_loaded(player.global_position) or player.global_position.y < field.terrain.get_height(player.global_position.x,player.global_position.z)-0.5:
			errors.append("missing ground")
			break
	if player.global_position.x <= 704:
		errors.append("no crossing")
	# 마지막 공격의 플래시와 투사체가 정상적으로 정리된 뒤 종료한다.
	for enemy_node in get_nodes_in_group("enemy"):
		enemy_node.set_physics_process(false)
	for i in 150:
		await physics_frame
	print("Release check ",errors)
	quit(0 if errors.is_empty() else 1)
