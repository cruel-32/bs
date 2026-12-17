extends SceneTree
## XDG_DATA_HOME을 비어 있는 임시 디렉터리로 지정하고 두 프로세스에서 -- write, -- read 순으로 실행한다.
func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0] not in ["write","read"] or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	var book = field.meadow.atlas
	if args[0] == "write":
		if FileAccess.file_exists(book.save_path):
			quit(2)
			return
		field.player.global_position = Vector3(-46,0.3,0)
		for frame in 20:
			await physics_frame
	print(args[0]," ",book.discovered)
	quit(0 if book.discovered == {"village":true} and not book.save_failed else 1)
