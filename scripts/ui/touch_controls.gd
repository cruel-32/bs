extends Control
## 터치 조작 (모바일·태블릿·터치 웹): 화면 왼쪽 = 이동 조이스틱, 오른쪽 드래그 = 카메라, 오른쪽 아래 버튼 = 점프
## 조이스틱을 끝까지 밀면 달리기. player.gd 가 터치 화면일 때만 붙인다.

var player: Node

const STICK_R := 90.0       # 조이스틱 반경 (720p 기준)
const RUN_AT := 0.85
const CAM_SENS := 0.005

var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _cam_id := -1
var _cam_last := Vector2.ZERO
var _jump_id := -1


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _jump_rect() -> Rect2:
	var s := get_viewport_rect().size
	var r := 70.0
	return Rect2(s.x - 70.0 - r * 2.0, s.y - 60.0 - r * 2.0, r * 2.0, r * 2.0)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var half := get_viewport_rect().size.x * 0.5
		if event.pressed:
			if _jump_rect().grow(20.0).has_point(event.position):
				_jump_id = event.index
				player.sim_jump = true
			elif event.position.x < half and _stick_id < 0:
				_stick_id = event.index
				_stick_origin = event.position
				_stick_pos = event.position
			elif _cam_id < 0:
				_cam_id = event.index
				_cam_last = event.position
		else:
			if event.index == _stick_id:
				_stick_id = -1
				player.sim_move = Vector2.ZERO
				player.sim_run = false
			elif event.index == _cam_id:
				_cam_id = -1
			elif event.index == _jump_id:
				_jump_id = -1
		queue_redraw()
	elif event is InputEventScreenDrag:
		if event.index == _stick_id:
			_stick_pos = event.position
			var v: Vector2 = (_stick_pos - _stick_origin) / STICK_R
			if v.length() > 1.0:
				v = v.normalized()
			player.sim_move = v if v.length() > 0.12 else Vector2.ZERO
			player.sim_run = v.length() > RUN_AT
			queue_redraw()
		elif event.index == _cam_id:
			var d: Vector2 = event.position - _cam_last
			_cam_last = event.position
			player.rotate_camera(d * CAM_SENS)


func _draw() -> void:
	var jr := _jump_rect()
	draw_circle(jr.get_center(), jr.size.x * 0.5, Color(1, 1, 1, 0.28 if _jump_id < 0 else 0.5))
	draw_arc(jr.get_center(), jr.size.x * 0.5, 0, TAU, 48, Color(1, 1, 1, 0.7), 3.0)
	var f := get_theme_default_font()
	draw_string(f, jr.get_center() + Vector2(-38, 10), "점프", HORIZONTAL_ALIGNMENT_CENTER, 76, 28, Color(1, 1, 1, 0.9))
	if _stick_id >= 0:
		draw_circle(_stick_origin, STICK_R, Color(1, 1, 1, 0.18))
		draw_arc(_stick_origin, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.5), 2.0)
		var k := _stick_origin + (_stick_pos - _stick_origin).limit_length(STICK_R)
		draw_circle(k, 36.0, Color(1, 1, 1, 0.55))
	else:
		var s := get_viewport_rect().size
		var hint := Vector2(70.0 + STICK_R, s.y - 60.0 - STICK_R)
		draw_arc(hint, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.25), 2.0)
		draw_string(f, hint + Vector2(-50, 8), "이동", HORIZONTAL_ALIGNMENT_CENTER, 100, 24, Color(1, 1, 1, 0.5))
