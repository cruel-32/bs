extends SceneTree
## 개발용 전투 시험: 고블린 앞에서 평타 4타 · 홀드 링크 · 가드를 자동으로 넣고 스크린샷·로그를 남긴다.
## 사용: xvfb-run godot --path . -s tools/combat_shot.gd -- <저장 폴더>   (SHOTS=0 이면 로그만)
## 각 줄: [프레임, 할 일]. 할 일 = attack/release/guard/unguard/cmd:W/shot:이름/log

var out_dir := "user://combat_shots"
var frame := 0
var field: Node
var plan := [
	[40, "setup"],
	[60, "attack"], [62, "release"], [72, "attack"], [74, "release"], [84, "attack"], [86, "release"], [96, "attack"], [98, "release"],
	[66, "shot:c1"], [80, "shot:c2"], [92, "shot:c3"], [108, "shot:c4"], [130, "log"],
	[160, "attack"], [168, "cmd:S"], [172, "release"], [176, "shot:s"], [190, "shot:s2"], [210, "log"],
	[240, "attack"], [246, "cmd:A"], [250, "release"], [262, "shot:a"], [290, "log"],
	[320, "attack"], [400, "release"], [370, "shot:charge"], [420, "log"],
	[440, "guard"], [500, "shot:guard"], [560, "unguard"], [562, "guard"], [565, "unguard"], [567, "guard"], [575, "shot:gjump"], [600, "unguard"],
	[640, "log"], [700, "end"],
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
	for step in plan:
		if step[0] != frame:
			continue
		var what: String = step[1]
		if what == "setup":
			var gs := root.get_tree().get_nodes_in_group("enemy")
			var g: Node3D = gs[1]
			var d: Vector3 = g.global_position - p.global_position
			d.y = 0
			p.global_position = g.global_position - d.normalized() * 1.3 + Vector3.UP * 0.2
			p.model.rotation.y = atan2(-d.x, -d.z)
			p.cam_yaw.rotation.y = atan2(d.x, d.z) + PI + 0.9
			for o in gs:
				if o != g:
					o.set_physics_process(false)
		elif what == "attack":
			p.press_attack()
		elif what == "release":
			p.release_attack()
		elif what == "guard":
			p.press_guard(true)
		elif what == "unguard":
			p.press_guard(false)
		elif what.begins_with("cmd:"):
			p.press_dir(what.substr(4))
		elif what.begins_with("shot:") and OS.get_environment("SHOTS") != "0":
			root.get_texture().get_image().save_png(out_dir.path_join(what.substr(5) + ".png"))
		elif what == "log":
			var line := "[combat] f%d hp=%d" % [frame, int(p.combat.hp)]
			for g in root.get_tree().get_nodes_in_group("enemy"):
				line += " goblin(hp=%d %s)" % [int(g.hp), g._state]
			line += " cd=" + str(p.combat.cooldowns)
			print(line)
		elif what == "end":
			return true
	return false
