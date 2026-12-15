extends SceneTree
## 복장 패널 스크린샷: 복장 4벌 정면, 옷만 보기, 파츠 목록 펼침, 걷기 옆모습을 찍는다.
## 사용: xvfb-run godot --path . -s tools/wardrobe_shot.gd -- <저장 폴더>

var out_dir := "user://shots"
var frame := 0
var field: Node
var step := 0
## [이름, 할 일]
var steps := [
	["w1_base", func(p): p.set_outfit(0)],
	["w2_office", func(p): p.set_outfit(1)],
	["w3_sport", func(p): p.set_outfit(2)],
	["w4_active", func(p): p.set_outfit(3)],
	["w5_office_clothes_only", func(p): p.set_outfit(1); p._wardrobe._set_clothes_only(true)],
	["w6_parts_panel", func(p): p._wardrobe._set_clothes_only(false); p._wardrobe._toggle_parts(); p.atelier.hidden["Hair_Bun"] = true; p.atelier.hidden["Office_Blouse"] = true; p.atelier.apply(); p._wardrobe.refresh()],
	["w7_face", func(p): p.atelier.hidden.clear(); p.atelier.apply(); p._wardrobe._toggle_parts(); p.spring.spring_length = 1.2; p.cam_distance = 1.2],
	["w9_tpose", func(p): p.spring.spring_length = 3.0; p.cam_distance = 3.0; p.set_outfit(0); p._wardrobe._set_pose("T")],
	["w10_apose", func(p): p._wardrobe._set_pose("A")],
	["w8_walk_side", func(p): p._wardrobe._set_pose(""); p.spring.spring_length = 3.4; p.cam_distance = 3.4; p.cam_yaw.rotation.y = PI * 0.5; p.sim_move = Vector2(1, 0)],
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
	if p == null or frame < 20:
		return false
	if frame == 20:
		# 정면에서 전신
		p.model.rotation.y = 0.0
		p.cam_yaw.rotation.y = PI
		p.cam_pitch.rotation.x = deg_to_rad(-6.0)
		p.spring.spring_length = 3.0
		p.cam_distance = 3.0
	if step >= steps.size():
		return true
	var local := (frame - 21) % 40
	if local == 0:
		(steps[step][1] as Callable).call(p)
	elif local == 39:
		root.get_texture().get_image().save_png(out_dir.path_join(String(steps[step][0]) + ".png"))
		print("[wardrobe_shot] ", steps[step][0])
		step += 1
	return false
