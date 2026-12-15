@tool
extends EditorPlugin
## 에디터용: 게임과 같은 셰이더 전역 값을 등록 (project.godot 의 [shader_globals] 대신)

const ShaderGlobals := preload("res://scripts/world/shader_globals.gd")


func _enter_tree() -> void:
	ShaderGlobals.register()
