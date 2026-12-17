extends SceneTree
## 개발용 UI 스크린샷: 스킬 트리 및 가방 골격 화면을 열어 캡처한다.
## 사용: godot --path . --resolution 1280x720 -s tools/ui_shot.gd -- <저장 폴더>

var out_dir := "user://ui_shots"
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
	if p == null or p.get("hud") == null:
		return false
	match frame:
		20:
			p.hud.open_skill_tree()
		28:
			_save("01_skill_tree")
		30:
			p.hud.open_inventory()
		38:
			_save("02_inventory")
		40:
			return true
	return false


func _save(name_: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name_ + ".png"))
	print("[ui_shot] ", name_)
