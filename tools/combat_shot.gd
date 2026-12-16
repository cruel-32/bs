extends SceneTree
## 개발용 전투 시험: 고블린 앞에서 평타 4타 · 홀드 링크 · 가드를 자동으로 넣고 스크린샷·로그를 남긴다.
## 사용: xvfb-run godot --path . -s tools/combat_shot.gd -- <저장 폴더>   (SHOTS=0 이면 로그만)
## 각 줄: [프레임, 할 일]. 할 일 = attack/release/guard/unguard/cmd:W/shot:이름/log

var out_dir := "user://combat_shots"
var frame := 0
var field: Node
var plan := [
	[20, "guard"], [23, "unguard"], [30, "guard"], [33, "unguard"], [36, "shot:gjump0"], [44, "log"],
	[50, "setup"], [70, "face"],
	[90, "attack"], [92, "release"], [108, "attack"], [110, "release"], [127, "attack"], [129, "release"], [148, "attack"], [150, "release"],
	[96, "shot:c1"], [114, "shot:c2"], [134, "shot:c3"], [162, "shot:c4"], [200, "log"],
	[240, "attack"], [242, "release"], [300, "attack"], [302, "release"], [330, "log"],
	[360, "guard"], [364, "shot:guard"], [366, "unguard"], [420, "guard"], [424, "unguard"], [430, "guard"], [438, "shot:gjump"], [446, "log"], [440, "unguard"],
	[640, "log"], [470, "end"],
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
		elif what.begins_with("cmd:"):
			p.press_dir(what.substr(4))
		elif what.begins_with("shot:") and OS.get_environment("SHOTS") != "0":
			root.get_texture().get_image().save_png(out_dir.path_join(what.substr(5) + ".png"))
		elif what == "log":
			var line := "[combat] f%d hp=%d y=%.2f" % [frame, int(p.combat.hp), p.global_position.y]
			for g in root.get_tree().get_nodes_in_group("enemy"):
				line += " goblin(hp=%d %s)" % [int(g.hp), g._state]
			line += " cd=" + str(p.combat.cooldowns)
			print(line)
		elif what == "end":
			return true
	return false
