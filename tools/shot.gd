extends SceneTree
## 개발용 스크린샷: 필드를 띄우고 캐릭터를 잠깐 걷게 한 뒤 화면을 저장한다.
## 사용: godot --path . -s tools/shot.gd -- <저장 폴더>
## (렌더링이 필요하므로 --headless 로는 안 됨. 리눅스 서버에선 xvfb-run 으로)

var out_dir := "user://shots"
var frame := 0
var field: Node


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
	match frame:
		30:
			_save("01_idle_back")
		31:
			# 해를 향해 돌려 세우고 정면에서 얼굴 보기
			var sz: Vector3 = field.get_node("Sun").global_basis.z
			var f := Vector3(sz.x, 0.0, sz.z).normalized()
			p.model.rotation.y = atan2(-f.x, -f.z)
			p.cam_yaw.rotation.y = atan2(f.x, f.z)
			p.cam_pitch.rotation.x = deg_to_rad(-4.0)
			p.spring.spring_length = 1.5
			p.camera.position.z = 1.5
		55:
			p.cam_height = 1.15
		60:
			_save("02_face_front")
		61:
			p.cam_height = 1.25
			p.cam_yaw.rotation.y = PI * 0.6
			p.spring.spring_length = 3.2
			p.camera.position.z = 3.2
			p.sim_move = Vector2(-1, 0)
		90:
			_save("03_walk_side")
		91:
			p.sim_run = true
		120:
			_save("04_run_side")
		121:
			p.sim_move = Vector2.ZERO
			p.sim_run = false
			p.cam_yaw.rotation.y = 0.4
			p.cam_pitch.rotation.x = deg_to_rad(-10.0)
			p.spring.spring_length = 9.0
			p.camera.position.z = 9.0
		170:
			_save("05_field_wide")
		171:
			p.sim_jump = true
		180:
			_save("06_jump")
		190:
			print("[shot] player pos=", p.global_position, " on_floor=", p.is_on_floor())
			return true
	return false


func _save(name_: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name_ + ".png"))
	print("[shot] ", name_)
