extends SceneTree
## 개발용: 캐릭터 모델만 띄워 앞·옆·뒤·얼굴 사진을 찍는다 (필드 없이 빠르게 모양 확인).
## 사용: xvfb-run godot --path . -s tools/model_shot.gd -- <모델.glb 절대경로> <저장 폴더> [걷기 0~1]

const VrmGirl := preload("res://scripts/character/vrm_girl.gd")

var out_dir := "/tmp/shots"
var girl: Node3D
var cam: Camera3D
var frame := 0
var move := 0.0
var shots := [
	["front", Vector3(0.3, 0.9, -3.4), Vector3(0, 0.8, 0)],
	["side", Vector3(-2.6, 0.95, 0), Vector3(0, 0.85, 0)],
	["back", Vector3(0.9, 1.1, 2.4), Vector3(0, 0.85, 0)],
	["face", Vector3(0.0, 1.45, -0.55), Vector3(0, 1.44, 0)],
	["head_back", Vector3(-0.55, 1.6, 0.55), Vector3(0, 1.48, 0)],
	["low", Vector3(0.7, 0.3, -1.1), Vector3(0, 0.2, 0)],
	["feet_back", Vector3(0.25, 0.25, 0.6), Vector3(0, 0.08, 0)],
	["feet_side", Vector3(0.8, 0.15, 0.0), Vector3(0, 0.08, 0)],
	["hand", Vector3(-0.55, 0.75, -0.25), Vector3(-0.22, 0.72, 0)],
	["hand_out", Vector3(-0.75, 0.72, 0.05), Vector3(-0.22, 0.72, 0)],
	["hand_front", Vector3(-0.25, 0.76, -0.45), Vector3(-0.24, 0.76, 0)],
	["hand_in", Vector3(0.1, 0.74, -0.35), Vector3(-0.24, 0.76, 0)],
	["lips", Vector3(0.0, 1.43, -0.3), Vector3(0, 1.43, 0)],
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path: String = args[0]
	if args.size() > 1:
		out_dir = args[1]
	if args.size() > 2:
		move = float(args[2])
	DirAccess.make_dir_recursive_absolute(out_dir)

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.78, 0.92)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.95)
	env.environment.ambient_light_energy = 0.3
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6, 6)
	floor_.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.55, 0.72, 0.45)
	floor_.material_override = fm
	root.add_child(floor_)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		push_error("glTF 읽기 실패: %d" % err)
		quit(1)
		return
	var scene := doc.generate_scene(state)
	girl = VrmGirl.new()
	root.add_child(girl)
	girl.setup(scene)
	if OS.has_environment("OUTFIT"):
		girl.set_outfit(OS.get_environment("OUTFIT"))
	if OS.has_environment("NOHIDE") and girl._body:   # 몸 숨김 끄고 비교
		girl._body.mesh = girl._body_full
	if OS.has_environment("NOOUTFIT"):
		for k in girl._outfit_nodes:
			girl._outfit_nodes[k].visible = false
	print("[model_shot] 옷: ", girl.outfits, " 입음: ", girl.outfit, " 굽 ", girl._heel_pitch, " / ", girl._heel_lift)

	cam = Camera3D.new()
	cam.fov = 30
	root.add_child(cam)


func _process(delta: float) -> bool:
	frame += 1
	if OS.has_environment("GRIP"):
		girl.grip_override = float(OS.get_environment("GRIP"))
	girl.animate(move, 0.0, true, 0.0, 1.0 / 60.0)
	if OS.has_environment("BLINK"):   # 눈 감은 얼굴 확인용
		for e in girl._blink_shapes:
			e[0].set_blend_shape_value(e[1], float(OS.get_environment("BLINK")))
	var i := frame / 20
	if i >= shots.size():
		return true
	var s = shots[i]
	cam.look_at_from_position(s[1], s[2])
	if frame % 20 == 19:
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [out_dir, s[0]])
	return false
