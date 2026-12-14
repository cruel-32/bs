@tool
extends EditorPlugin
## .vrm 파일을 glTF 로 가져오는 아주 작은 플러그인 (VRM 은 glTF 바이너리에 확장을 더한 형식)

var _importer: EditorSceneFormatImporter


func _enter_tree() -> void:
	_importer = preload("res://addons/vrm_import/vrm_importer.gd").new()
	add_scene_format_importer_plugin(_importer)


func _exit_tree() -> void:
	remove_scene_format_importer_plugin(_importer)
	_importer = null
