extends SceneTree
## 개발용 UI 스크린샷: HUD(보구 하단 바 + 통합 메뉴 버튼), 메뉴 팝업, 스킬 트리, 가방 화면을 캡처한다.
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
		18:
			_save("00_hud_bogu")
		20:
			p.hud.open_game_menu()
		26:
			_save("01_menu")
		28:
			p.hud.open_skill_tree()
		34:
			_save("02_skill_tree")
		36:
			p.hud.open_inventory()
		42:
			_save("03_inventory")
		45:
			return true
	return false


func _save(name_: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name_ + ".png"))
	print("[ui_shot] ", name_)
