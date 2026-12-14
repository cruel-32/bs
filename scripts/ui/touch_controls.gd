extends Control
## 터치 조작 (모바일·태블릿·터치 웹): 화면 왼쪽 = 이동 조이스틱, 오른쪽 드래그 = 카메라, 오른쪽 아래 버튼 = 점프
## 조이스틱을 끝까지 밀면 달리기. 점프 왼쪽 위 '회피' 버튼 = 누른 방향으로 짧은 대시(조이스틱 안 밀면 뒤로). 두 손가락을 거의 동시에 대고 벌리거나 오므리면 카메라 줌 (화면 어디든).
## 오른쪽으로 카메라를 돌리던 중 오른쪽에 두 번째 손가락을 대도 줌.
## player.gd 가 터치 화면일 때만 붙인다.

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
var _dodge_id := -1
var _outfit_id := -1
var _pinch_id := -1          # 오른쪽 두 번째 손가락 (줌)
var _pinch_dist := 0.0
var _pinch_other := -1       # 줌 짝 손가락 (_cam_id 또는 조이스틱이던 손가락)
var _pos := {}               # 손가락 index → 현재 위치
var _down := {}              # 손가락 index → [누른 시각(ms), 누른 위치]

const PINCH_WINDOW_MS := 350  # 이 시간 안에 두 번째 손가락이 닿으면 '두 손가락 줌'으로 봄
const PINCH_STILL := 30.0     # 첫 손가락이 이만큼 덜 움직였을 때만


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _jump_rect() -> Rect2:
	var s := get_viewport_rect().size
	var r := 70.0
	return Rect2(s.x - 70.0 - r * 2.0, s.y - 60.0 - r * 2.0, r * 2.0, r * 2.0)


func _dodge_rect() -> Rect2:
	var jr := _jump_rect()
	var r := 48.0
	return Rect2(jr.position.x - r * 2.0 - 30.0, jr.position.y - r * 1.2, r * 2.0, r * 2.0)


## 오른쪽 위 '옷' 버튼 (복장 바꾸기)
func _outfit_rect() -> Rect2:
	var s := get_viewport_rect().size
	return Rect2(s.x - 130.0, 24.0, 106.0, 56.0)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var half := get_viewport_rect().size.x * 0.5
		if event.pressed:
			_pos[event.index] = event.position
			_down[event.index] = [Time.get_ticks_msec(), event.position]
			var on_button := _dodge_rect().grow(16.0).has_point(event.position) or _jump_rect().grow(20.0).has_point(event.position) \
					or _outfit_rect().grow(10.0).has_point(event.position)
			var mate := -1 if on_button else _pinch_mate(event.index)
			if _pinch_id < 0 and mate >= 0:
				_start_pinch(event.index, mate)
			elif _outfit_rect().grow(10.0).has_point(event.position):
				_outfit_id = event.index
				player.sim_outfit = true
			elif _dodge_rect().grow(16.0).has_point(event.position):
				_dodge_id = event.index
				player.sim_dodge = true
			elif _jump_rect().grow(20.0).has_point(event.position):
				_jump_id = event.index
				player.sim_jump = true
			elif event.position.x < half and _stick_id < 0:
				_stick_id = event.index
				_stick_origin = event.position
				_stick_pos = event.position
			elif _cam_id < 0:
				_cam_id = event.index
				_cam_last = event.position
			elif _pinch_id < 0:
				_start_pinch(event.index, _cam_id)
		else:
			_pos.erase(event.index)
			_down.erase(event.index)
			if event.index == _pinch_id or event.index == _pinch_other:
				# 줌 끝: 남은 손가락이 오른쪽이면 카메라 회전을 이어받음
				var left_over := _pinch_other if event.index == _pinch_id else _pinch_id
				_pinch_id = -1
				_pinch_other = -1
				if _cam_id == event.index:
					_cam_id = -1
				if left_over >= 0 and _pos.has(left_over) and _cam_id < 0 and left_over != _stick_id:
					_cam_id = left_over
					_cam_last = _pos[left_over]
			elif event.index == _stick_id:
				_stick_id = -1
				player.sim_move = Vector2.ZERO
				player.sim_run = false
			elif event.index == _cam_id:
				_cam_id = -1
			elif event.index == _jump_id:
				_jump_id = -1
			elif event.index == _dodge_id:
				_dodge_id = -1
			elif event.index == _outfit_id:
				_outfit_id = -1
		queue_redraw()
	elif event is InputEventScreenDrag:
		_pos[event.index] = event.position
		if _pinch_id >= 0 and (event.index == _pinch_id or event.index == _pinch_other):
			if _pos.has(_pinch_id) and _pos.has(_pinch_other):
				var dist: float = _pos[_pinch_id].distance_to(_pos[_pinch_other])
				if _pinch_dist > 10.0 and dist > 10.0:
					player.zoom_camera(_pinch_dist / dist)   # 벌리면 가까이
				_pinch_dist = dist
			if event.index == _cam_id:
				_cam_last = event.position
		elif event.index == _stick_id:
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


## 방금(PINCH_WINDOW_MS 안) 닿고 거의 안 움직인 다른 손가락 하나가 있으면 그 손가락 → 두 손가락 줌
func _pinch_mate(index: int) -> int:
	var now := Time.get_ticks_msec()
	var mate := -1
	for i in _down.keys():
		if i == index or i == _jump_id or i == _dodge_id or i == _outfit_id:
			continue
		var d: Array = _down[i]
		if now - int(d[0]) > PINCH_WINDOW_MS or _pos[i].distance_to(d[1]) > PINCH_STILL:
			return -1
		if mate >= 0:
			return -1          # 세 손가락 이상은 줌으로 보지 않음
		mate = i
	return mate


func _start_pinch(index: int, mate: int) -> void:
	if mate == _stick_id:      # 조이스틱으로 잡혔던 손가락은 이동을 멈추고 줌에 씀
		_stick_id = -1
		player.sim_move = Vector2.ZERO
		player.sim_run = false
	_pinch_id = index
	_pinch_other = mate
	_pinch_dist = _pos[index].distance_to(_pos[mate])


func _draw() -> void:
	var jr := _jump_rect()
	draw_circle(jr.get_center(), jr.size.x * 0.5, Color(1, 1, 1, 0.28 if _jump_id < 0 else 0.5))
	draw_arc(jr.get_center(), jr.size.x * 0.5, 0, TAU, 48, Color(1, 1, 1, 0.7), 3.0)
	var f := get_theme_default_font()
	draw_string(f, jr.get_center() + Vector2(-38, 10), "점프", HORIZONTAL_ALIGNMENT_CENTER, 76, 28, Color(1, 1, 1, 0.9))
	var orr := _outfit_rect()
	draw_rect(orr, Color(1, 1, 1, 0.22 if _outfit_id < 0 else 0.5))
	draw_rect(orr, Color(1, 1, 1, 0.7), false, 2.0)
	draw_string(f, orr.get_center() + Vector2(-40, 9), "옷", HORIZONTAL_ALIGNMENT_CENTER, 80, 26, Color(1, 1, 1, 0.9))
	var dr := _dodge_rect()
	draw_circle(dr.get_center(), dr.size.x * 0.5, Color(1, 1, 1, 0.24 if _dodge_id < 0 else 0.5))
	draw_arc(dr.get_center(), dr.size.x * 0.5, 0, TAU, 40, Color(1, 1, 1, 0.7), 3.0)
	draw_string(f, dr.get_center() + Vector2(-30, 8), "회피", HORIZONTAL_ALIGNMENT_CENTER, 60, 22, Color(1, 1, 1, 0.9))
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
