extends SceneTree
## 개발용: 동작 클립·걷기 자세를 여러 순간 찍어 한 폴더에 저장 (모양 확인용).
## 사용: xvfb-run godot --path . -s tools/motion_sheet.gd -- <모델.glb> <저장 폴더> <장면;장면;...>
## 장면은 ; 로 구분, 이름@시각  예) wave@0.9;joy@0.45;walk@0.3;run@0.2;idle@3;air_up;dodge_left@0.15;talk@1.0
## pose{"rla_x":1.2} 처럼 채널 값을 바로 넣어 볼 수도 있음
## 카메라 각도는 CAM 환경변수(front|side|q, 기본 q = 앞 비스듬히)

const VrmGirl := preload("res://scripts/character/vrm_girl.gd")

var out_dir := "/tmp/motion"
var scenes: PackedStringArray
var girl: Node3D
var cam: Camera3D
var model_scene: Node
var idx := 0
var stage := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[1]
	scenes = args[2].split(";")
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
	pm.size = Vector2(6, 6)
	floor_.mesh = pm
	root.add_child(floor_)
	cam = Camera3D.new()
	cam.fov = 30
	root.add_child(cam)
	var p := {"front": Vector3(0, 1.0, -4.6), "side": Vector3(-4.6, 1.0, 0), "q": Vector3(-2.6, 1.15, -3.8)}
	cam.look_at_from_position(p.get(OS.get_environment("CAM"), p.q), Vector3(0, 0.88, 0))
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(args[0], st)
	model_scene = doc.generate_scene(st)


func _new_girl() -> void:
	if girl:
		girl.queue_free()
	girl = VrmGirl.new()
	root.add_child(girl)
	girl.setup(model_scene.duplicate())
	if OS.get_environment("OUTFIT") != "":
		girl.set_outfit(OS.get_environment("OUTFIT"))


func _process(_d: float) -> bool:
	if idx >= scenes.size():
		return true
	if stage == 0:
		_new_girl()
		var at := scenes[idx].rfind("@")
		var name_ := scenes[idx] if at < 0 else scenes[idx].substr(0, at)
		var t := 0.5 if at < 0 else float(scenes[idx].substr(at + 1))
		var move := 0.0
		var run := 0.0
		var floor_ := true
		var vy := 0.0
		match name_:
			"walk": move = 1.0
			"run": move = 1.0; run = 1.0
			"air_up": floor_ = false; vy = 4.5
			"air_down": floor_ = false; vy = -5.0
			"idle", "rest": pass
			_:
				if name_.begins_with("dodge_"):
					girl.dodge({"dodge_front": Vector2(0, 1), "dodge_back": Vector2(0, -1),
						"dodge_left": Vector2(-1, 0), "dodge_right": Vector2(1, 0)}[name_])
				elif name_ == "talk":
					girl.talking = true
				elif name_ == "land":
					girl.land(1.0)
				elif name_ == "jump_squat":
					girl.jump_start()
				elif name_.begins_with("pose"):
					# pose{"rla_x":1.2} 처럼 채널을 바로 넣어 보기
					var d = JSON.parse_string(name_.substr(4))
					girl.extra_clips["dbg"] = {"len": 99.0, "fade": 0.01, "cancel_on_move": false, "keys": [[0.0, d], [99.0, d]]}
					girl.play_action("dbg")
				else:
					girl.play_action(name_)
		var dt := 1.0 / 60.0
		var steps := int(t / dt) + 1
		if name_ in ["walk", "run"]:
			steps += 60          # 걸음이 자리잡게
		for i in steps:
			girl.animate(move, run, floor_, vy, dt)
		stage = 1
		return false
	if stage < 4:            # 몇 프레임 그린 뒤 저장
		stage += 1
		return false
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("%s/%02d_%s.png" % [out_dir, idx, scenes[idx].left(40).validate_filename()])
	stage = 0
	idx += 1
	return false
