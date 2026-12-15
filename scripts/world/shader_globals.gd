@tool
extends Node
## 셰이더 전역 값 등록 (자동 로드 ShaderGlobals — UpdateBoot 바로 다음)
##
## project.godot 의 [shader_globals] 에 두면 값을 하나 더할 때마다 project.binary 가 바뀌어
## 앱 업데이트가 전체 설치로 넘어간다. 그래서 여기서 실행할 때 등록한다.
## UpdateBoot 가 업데이트 팩을 씌운 뒤에 읽히므로, 이 목록이 바뀌어도 파일 단위 업데이트로 전달된다.
## 에디터에서는 addons/bs_shader_globals 플러그인이 같은 목록을 등록한다 (안 하면 셰이더가 깨져 보임).
## 셰이더는 이 값들이 등록된 뒤(장면을 만들 때) 컴파일돼야 한다.

## 이름: [종류, 기본값]
const GLOBALS := {
	"player_position": [RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO],   # 캐릭터 발 위치 (풀 눕기·시야 가림)
	"camera_position": [RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO],   # 화면 카메라 위치 (시야 가림)
	"shadow_fill": [RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0],               # 그림자 속 채움빛 배율 (동굴 안 0)
}


static func register() -> void:
	# 목록 조회(get_list)는 에디터 전용 함수라 게임에선 한 번만 등록하고 표시만 남김
	var have: Array = RenderingServer.global_shader_parameter_get_list() if Engine.is_editor_hint() else []
	for name_: String in GLOBALS:
		if StringName(name_) in have or Engine.has_meta(&"bs_shader_global_" + name_):
			continue
		Engine.set_meta(&"bs_shader_global_" + name_, true)
		var g: Array = GLOBALS[name_]
		RenderingServer.global_shader_parameter_add(StringName(name_), g[0], g[1])


func _init() -> void:
	if not Engine.is_editor_hint():
		register()
