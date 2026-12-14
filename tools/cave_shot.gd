extends SceneTree
## 동굴 스크린샷: 동굴 앞·입구(햇빛 구간)·깜깜한 통로·등불 방을 차례로 찍는다.
## 사용: xvfb-run godot --path . -s tools/cave_shot.gd -- <저장 폴더>

var out_dir := "user://shots"
var frame := 0
var field: Node
var step := 0

## [이름, 플레이어 위치, 카메라 yaw(도), pitch(도), 카메라 거리]
var shots := [
	["cave_1_outside_wide", Vector3(7.0, 0.0, -2.0), 20.0, -10.0, 14.0],
	["cave_2_entrance", Vector3(0.0, 0.0, -16.0), 0.0, -6.0, 4.2],
	["cave_3_light_zone", Vector3(2.0, 0.0, -41.0), -22.6, -8.0, 4.2],
	["cave_4_light_zone_look_out", Vector3(1.0, 0.0, -39.0), 157.4, -6.0, 4.2],
	["cave_5_dark_tunnel", Vector3(0.5, 0.0, -54.0), 32.7, -8.0, 4.2],
	["cave_6_lamp_room", Vector3(0.0, 0.0, -71.5), 0.0, -10.0, 4.2],
	["cave_7_lamp_room_back", Vector3(0.5, 0.0, -78.0), 180.0, -8.0, 4.2],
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
	if step >= shots.size():
		print("[cave_shot] done")
		return true
	var s: Array = shots[step]
	var local := (frame - 20) % 60
	if local == 0:
		var pos: Vector3 = s[1]
		pos.y = field.terrain.get_height(pos.x, pos.z) + 0.1
		p.global_position = pos
		p.velocity = Vector3.ZERO
		p.model.rotation.y = deg_to_rad(s[2])
		p.cam_yaw.rotation.y = deg_to_rad(s[2])
		p.cam_pitch.rotation.x = deg_to_rad(s[3])
		p.cam_distance = s[4]
		p.spring.spring_length = s[4]
	elif local == 59:
		var img := root.get_texture().get_image()
		img.save_png(out_dir.path_join(String(s[0]) + ".png"))
		print("[cave_shot] ", s[0], " darkness=", field._darkness, " pos=", p.global_position)
		step += 1
	return false
