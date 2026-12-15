extends SceneTree
## 개발용: 걷기·달리기 한 주기를 여러 장 찍어 저장 (모션 확인용, 이어 붙이면 영상)
## 사용: xvfb-run godot --path . -s tools/gait_sheet.gd -- <모델.glb> <저장 폴더> <walk|run> <클립 이름> [장 수=12] [속도 m/s]
## 카메라: CAM 환경변수(front|side|q, 기본 side). 장 수를 크게(예: 120) 하고 속도를 주면 실제 재생 속도 그대로 2초 분량을 찍음

const VrmGirl := preload("res://scripts/character/vrm_girl.gd")

var out_dir: String
var girl: Node3D
var mode := "walk"
var count := 12
var speed := -1.0
var idx := 0
var stage := 0
var period := 1.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[1]
	mode = args[2]
	if args.size() > 4:
		count = int(args[4])
	if args.size() > 5:
		speed = float(args[5])
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.78, 0.92)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.95)
	env.environment.ambient_light_energy = 0.3
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	root.add_child(sun)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(8, 8)
	floor_.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.55, 0.62, 0.5)
	floor_.material_override = fm
	root.add_child(floor_)
	var cam := Camera3D.new()
	cam.fov = 30
	root.add_child(cam)
	var p := {"front": Vector3(0, 1.0, -5.0), "side": Vector3(-5.0, 0.95, 0), "q": Vector3(-2.8, 1.15, -4.0)}
	cam.look_at_from_position(p.get(OS.get_environment("CAM"), p.side), Vector3(0, 0.85, 0))
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(args[0], st)
	girl = VrmGirl.new()
	root.add_child(girl)
	girl.setup(doc.generate_scene(st))
	if mode == "walk":
		girl.gait_walk = args[3]
	else:
		girl.gait_run = args[3]
		girl.gait_walk = args[3]
	if OS.get_environment("NOGAIT") != "":   # 비교용: 예전 코드 걸음
		girl.gait_walk = ""
		girl.gait_run = ""
		args[3] = "runway" if mode == "walk" else "jog"
	var c: Dictionary = VrmGirl._gait_clip(args[3])
	period = float(c.period)
	if speed > 0.0:
		girl.move_speed = speed
		period = float(c.speed) * float(c.period) / speed
	for i in 120:
		_step(1.0 / 60.0)
	girl._gait_phase = 0.0


func _step(dt: float) -> void:
	if OS.get_environment("MEASURE") != "" and speed > 0.0:
		girl.position.z -= speed * dt      # 앞(-Z)으로 실제로 이동시키며 발이 미끄러지는지 잼
	girl.animate(1.0, 1.0 if mode == "run" else 0.0, true, 0.0, dt)


func _process(_d: float) -> bool:
	if idx >= count:
		return true
	if stage == 0:
		var dt := period / count if count <= 24 else 1.0 / 60.0
		_step(dt)
		stage = 1
		return false
	if stage < 3:
		stage += 1
		return false
	if OS.get_environment("MEASURE") != "":
		var sk: Skeleton3D = girl.skel
		var lf := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("J_Bip_L_ToeBase")).origin
		var rf := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("J_Bip_R_ToeBase")).origin
		print("FOOT %d L %.3f %.3f  R %.3f %.3f" % [idx, lf.y, lf.z, rf.y, rf.z])
		stage = 0
		idx += 1
		return false
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("%s/%03d.png" % [out_dir, idx])
	stage = 0
	idx += 1
	return false
