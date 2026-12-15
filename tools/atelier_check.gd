extends SceneTree
## Atelier 캐릭터 문제 확인용 근접 사진: 팔 든 자세(겨드랑이), 걷는 발, 레깅스 허리, 치마 밑단.
## 사용: xvfb-run godot --path . -s tools/atelier_check.gd -- <GLB 폴더 절대경로 또는 res://…> <저장 폴더>

const VrmGirl := preload("res://scripts/character/vrm_girl.gd")
const AtelierGirl := preload("res://scripts/character/atelier_girl.gd")
const DT := 1.0 / 30.0

var out_dir := "/tmp/shots"
var girl: Node3D
var at: AtelierGirl
var cam: Camera3D
var frame := 0
var step := 0
var t := 0.0
## [이름, 복장, 동작("joy"/"walk"/""), 찍을 시각(초), 카메라 위치, 바라볼 점]
var shots := [
	["arm_base_front", 0, "joy", 0.5, Vector3(0.0, 1.3, -1.6), Vector3(0, 1.25, 0)],
	["arm_base_pit", 0, "joy", 0.5, Vector3(-0.75, 1.3, -0.8), Vector3(-0.1, 1.25, 0)],
	["arm_office_pit", 1, "joy", 0.5, Vector3(-0.75, 1.3, -0.8), Vector3(-0.1, 1.25, 0)],
	["arm_active_pit", 3, "joy", 0.5, Vector3(-0.75, 1.3, -0.8), Vector3(-0.1, 1.25, 0)],
	["feet_active_walk", 3, "walk", 1.3, Vector3(0.0, 0.25, -1.0), Vector3(0, 0.12, 0)],
	["feet_active_walk_side", 3, "walk", 1.6, Vector3(-1.0, 0.25, -0.3), Vector3(0, 0.12, 0)],
	["feet_active_idle", 3, "", 0.5, Vector3(0.0, 0.2, -0.7), Vector3(0, 0.1, 0)],
	["waist_active", 3, "", 0.5, Vector3(0.0, 0.98, -0.6), Vector3(0, 0.95, 0)],
	["waist_active_side", 3, "", 0.5, Vector3(-0.45, 0.98, -0.45), Vector3(0, 0.95, 0)],
	["skirt_office_front", 1, "", 0.5, Vector3(0.0, 0.75, -0.65), Vector3(0, 0.72, 0)],
	["skirt_office_walk", 1, "walk", 1.3, Vector3(0.0, 0.75, -0.8), Vector3(0, 0.72, 0)],
]


func _initialize() -> void:
	if OS.get_environment("BS_NO_OUTLINE") != "":
		preload("res://scripts/world/toon.gd").outline_enabled = false
	var args := OS.get_cmdline_user_args()
	at = AtelierGirl.new()
	if args.size() > 0:
		at.dir = args[0]
	if args.size() > 1:
		out_dir = args[1]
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
	sun.rotation_degrees = Vector3(-40, 160, 0)
	sun.shadow_enabled = OS.get_environment("BS_NO_SHADOW") == ""
	root.add_child(sun)
	girl = VrmGirl.new()
	girl.setup(at.build())
	girl.leg_spread = AtelierGirl.LEG_SPREAD
	root.add_child(girl)
	cam = Camera3D.new()
	cam.fov = 30
	root.add_child(cam)
	_start()


func _start() -> void:
	var s: Array = shots[step]
	at.outfit = s[1]
	at.apply()
	# 디버그: BS_HIDE="Body_Lower,Body_Upper" 처럼 주면 그 메시를 숨김
	var hide := OS.get_environment("BS_HIDE").split(",", false)
	if not hide.is_empty():
		for m in girl.find_children("*", "MeshInstance3D", true, false):
			if String(m.name) in hide:
				m.visible = false
	t = 0.0
	if s[2] == "joy":
		girl.play_action("joy")
	cam.look_at_from_position(s[4], s[5])


func _process(_d: float) -> bool:
	frame += 1
	var s: Array = shots[step]
	var mv := 1.0 if s[2] == "walk" else 0.0
	girl.animate(mv, 0.0, true, 0.0, DT)
	t += DT
	if t >= float(s[3]) + DT * 0.5:
		root.get_texture().get_image().save_png(out_dir.path_join(String(s[0]) + ".png"))
		step += 1
		if step >= shots.size():
			return true
		# 다음 장면 전에 동작 초기화
		girl.queue_free()
		girl = VrmGirl.new()
		var d := at.dir
		at = AtelierGirl.new()
		at.dir = d
		girl.setup(at.build())
		girl.leg_spread = AtelierGirl.LEG_SPREAD
		root.add_child(girl)
		_start()
	return false
