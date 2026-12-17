extends SceneTree
## 개발용 전투 시험: 고블린 앞에서 평타 4타 · 홀드 링크 · 가드를 자동으로 넣고 스크린샷·로그를 남긴다.
## 사용: xvfb-run godot --path . -s tools/combat_shot.gd -- <저장 폴더>   (SHOTS=0 이면 로그만)
## 각 줄: [프레임, 할 일]. 할 일 = attack/release/guard/unguard/jump/dir:x,y(공격 버튼 끌기 방향)/shot:이름/log

var out_dir := "user://combat_shots"
var frame := 0
var field: Node
var _prev_hips := Vector3.ZERO
var plan := [
	[20, "guard"], [23, "unguard"], [30, "jump"], [36, "shot:gjump0"], [44, "log"],
	[50, "setup"], [70, "face"],
	[100, "attack"], [102, "release"], [124, "attack"], [126, "release"], [150, "attack"], [152, "release"], [178, "attack"], [180, "release"],
	[108, "shot:c1"], [134, "shot:c2"], [160, "shot:c3"], [195, "shot:c4"], [235, "log"],
	[258, "log"], [260, "dir:1,0"], [262, "attack"], [264, "release"], [266, "dir:0,0"], [300, "log"],
	[330, "attack"], [336, "dir:0,-1"], [340, "dir:0,0"], [344, "dir:0,-1"], [348, "dir:0,0"], [352, "release"], [356, "shot:skill1"],
	[430, "attack"], [433, "dir:0,1"], [437, "dir:1,1"], [441, "dir:1,0"], [446, "dir:0,0"], [450, "release"], [462, "shot:skill5"], [500, "log"],
	[560, "guard"], [566, "shot:guard"], [568, "unguard"], [587, "shot:guard_out"],
	[600, "guard"], [604, "unguard"], [610, "jump"], [618, "shot:gjump"], [626, "log"],
	[628, "attack"], [630, "release"], [636, "shot:air_kick"], [640, "log"], [680, "log"],
	[690, "end"],
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)


func _process(_delta: float) -> bool:
	frame += 1
	var p = field.get("player")
	if p == null:
		return false
	# 순간이동 검사: 골반이 한 프레임에 크게 튀면 알림
	var hb = p.model.bone_world("hips") if p.model.has_method("bone_world") else null
	if hb != null:
		if frame > 60 and (hb - _prev_hips).length() > 0.15:
			print("[teleport] f%d hips moved %.2f" % [frame, (hb - _prev_hips).length()])
		_prev_hips = hb
	for step in plan:
		if step[0] != frame:
			continue
		var what: String = step[1]
		if what == "setup":
			p.spawn_goblin()
		elif what == "face":
			var g: Node3D = root.get_tree().get_nodes_in_group("enemy")[0]
			var d: Vector3 = g.global_position - p.global_position
			d.y = 0
			p.model.rotation.y = atan2(-d.x, -d.z)
			p.cam_yaw.rotation.y = atan2(d.x, d.z) + PI + 0.9
		elif what == "attack":
			p.press_attack()
		elif what == "release":
			p.release_attack()
		elif what == "guard":
			p.press_guard(true)
		elif what == "unguard":
			p.press_guard(false)
		elif what == "jump":
			p.press_jump()
		elif what.begins_with("dir:"):
			var xy := what.substr(4).split(",")
			p.cmd_drag = Vector2(float(xy[0]), float(xy[1]))
		elif what.begins_with("shot:") and OS.get_environment("SHOTS") != "0":
			root.get_texture().get_image().save_png(out_dir.path_join(what.substr(5) + ".png"))
		elif what == "log":
			var line := "[combat] f%d hp=%d y=%.2f rot=%.0f" % [frame, int(p.combat.hp), p.global_position.y, rad_to_deg(p.model.rotation.y)]
			for g in root.get_tree().get_nodes_in_group("enemy"):
				line += " goblin(hp=%d %s)" % [int(g.hp), g._state]
			line += " cd=" + str(p.combat.cooldowns)
			print(line)
		elif what == "end":
			return true
	return false
