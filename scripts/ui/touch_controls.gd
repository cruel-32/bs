extends Control
## 터치 조작 (모바일·태블릿·터치 웹): 왼쪽 아래 '이동' 원 근처 = 이동 조이스틱, 나머지 화면 드래그 = 카메라, 오른쪽 아래 큰 버튼 = 공격
## 조이스틱을 끝까지 밀면 달리기. 공격 왼쪽 위 '방어' 버튼 = 누르고 있으면 가드
## 공격 연타 = 킥 4연속 콤보. 공격 버튼을 누른 채 위·아래·왼쪽·오른쪽으로 40px 밀면 홀드 링크 기술(PC 의 W·S·A·D),
## 밀지 않고 0.6초 누르면 차지 기술. 방어 버튼을 누른 채 밀면 그쪽(카메라 기준)으로 돌진. 두 손가락을 거의 동시에 대고 벌리거나 오므리면 카메라 줌 (화면 어디든).
## 오른쪽으로 카메라를 돌리던 중 오른쪽에 두 번째 손가락을 대도 줌.
## player.gd 가 터치 화면일 때만 붙인다.

var player: Node
var hud: Control

const STICK_R := 90.0       # 조이스틱 반경 (720p 기준)
const STICK_ZONE := 170.0   # 조이스틱 자리(왼쪽 아래 '이동' 원) 중심에서 이 안을 눌러야 조이스틱. 나머지는 카메라
const RUN_AT := 0.85
const CAM_SENS := 0.005

var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _cam_id := -1
var _cam_last := Vector2.ZERO
var _attack_id := -1
var _guard_id := -1
var _dash_id := -1
var _pinch_id := -1          # 오른쪽 두 번째 손가락 (줌)
var _pinch_dist := 0.0
var _pinch_other := -1       # 줌 짝 손가락 (_cam_id 또는 조이스틱이던 손가락)
var _drag_slot := {}         ## 손가락 index → 지금 밀고 있는 방향 칸 ("" = 가운데)
const DRAG_CMD := 40.0
var _pos := {}               # 손가락 index → 현재 위치
var _down := {}              # 손가락 index → [누른 시각(ms), 누른 위치]

const PINCH_WINDOW_MS := 350  # 이 시간 안에 두 번째 손가락이 닿으면 '두 손가락 줌'으로 봄
const PINCH_STILL := 30.0     # 첫 손가락이 이만큼 덜 움직였을 때만


func _process(_d: float) -> void:
	if player and float(player.combat.cooldowns.get("dash", 0.0)) > 0.0:
		queue_redraw()   # 대시 쿨타임 숫자


func _ready() -> void:
	add_to_group("battle_overlay")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _notification(what: int) -> void:
	if what not in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		return
	# 운영체제가 손을 뗀 이벤트를 전달하지 않아도 복귀 시 새 입력을 받는다.
	_stick_id = -1
	_cam_id = -1
	_attack_id = -1
	_guard_id = -1
	_dash_id = -1
	_pinch_id = -1
	_pinch_other = -1
	_drag_slot.clear()
	_pos.clear()
	_down.clear()
	queue_redraw()


func _attack_rect() -> Rect2:
	var s := Toon.safe_rect(get_viewport()).end
	var r := 70.0
	return Rect2(s.x - 70.0 - r * 2.0, s.y - 60.0 - r * 2.0, r * 2.0, r * 2.0)


func _stick_home() -> Vector2:
	var s := Toon.safe_rect(get_viewport()).end
	return Vector2(Toon.safe_rect(get_viewport()).position.x + 70.0 + STICK_R, s.y - 36.0 - STICK_R)


## 대시 버튼: 공격 버튼 바로 위 (예전 점프 버튼 자리·아이콘, 기획서 9.4)
func _dash_rect() -> Rect2:
	var r := 44.0
	var c := _attack_rect().get_center() + Vector2(-2.0, -171.0)
	return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)


func _guard_rect() -> Rect2:
	# 공격 버튼 왼쪽 위에 붙여 둔다 (두 그림 테두리 사이 약 10px)
	var jr := _attack_rect()
	var r := 48.0
	var c := jr.get_center() + Vector2(-145.0, -68.0)
	return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)


func _input(event: InputEvent) -> void:
	# 안내창을 열기 전에 누른 버튼도 손을 떼면 해제한다.
	if get_tree().paused and not (event is InputEventScreenTouch and not event.pressed and _pos.has(event.index)):
		return
	if not get_tree().paused and hud.handle_card_touch(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_pos[event.index] = event.position
			_down[event.index] = [Time.get_ticks_msec(), event.position]
			var on_button := _guard_rect().grow(16.0).has_point(event.position) or _attack_rect().grow(20.0).has_point(event.position) \
				or _dash_rect().grow(12.0).has_point(event.position)
			var mate := -1 if on_button else _pinch_mate(event.index)
			if _pinch_id < 0 and mate >= 0:
				_start_pinch(event.index, mate)
			elif _dash_rect().grow(12.0).has_point(event.position):
				_dash_id = event.index
				player.press_dash()
			elif _guard_rect().grow(16.0).has_point(event.position):
				_guard_id = event.index
				_drag_slot[event.index] = ""
				player.press_guard(true)
			elif _attack_rect().grow(20.0).has_point(event.position):
				_attack_id = event.index
				_drag_slot[event.index] = ""
				player.press_attack()
			elif _stick_id < 0 and event.position.distance_to(_stick_home()) < STICK_ZONE:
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
			elif event.index == _dash_id:
				_dash_id = -1
			elif event.index == _attack_id:
				_attack_id = -1
				player.cmd_drag = Vector2.ZERO
				player.release_attack()
			elif event.index == _guard_id:
				_guard_id = -1
				player.press_guard(false)
		queue_redraw()
	elif event is InputEventScreenDrag:
		_pos[event.index] = event.position
		if event.index == _attack_id or event.index == _guard_id:
			_drag_command(event.index, event.position)
			return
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


## 공격 버튼을 누른 채 끌기 = 방향 입력 (홀드 링크 커맨드). 누른 곳에서 40px 안 = 중립(5), 밖 = 8방향.
## 위로 끌었다 가운데로 돌아와 다시 위 = 858 같은 식
func _drag_command(index: int, p: Vector2) -> void:
	if index != _attack_id:
		return
	var start: Vector2 = _down[index][1] if _down.has(index) else p
	var d := p - start
	player.cmd_drag = d.normalized() if d.length() > DRAG_CMD else Vector2.ZERO
	_drag_slot[index] = "" if d.length() <= DRAG_CMD else "dir"
	queue_redraw()


## 방금(PINCH_WINDOW_MS 안) 닿고 거의 안 움직인 다른 손가락 하나가 있으면 그 손가락 → 두 손가락 줌
func _pinch_mate(index: int) -> int:
	var now := Time.get_ticks_msec()
	var mate := -1
	for i in _down.keys():
		if i == index or i == _attack_id or i == _guard_id:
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


const Toon := preload("res://scripts/ui/toon.gd")


const ATTACK := preload("res://assets/ui/toon/hud_btn_attack_burst.png")
const DEFEND := preload("res://assets/ui/toon/hud_btn_defense.png")
const DASH := preload("res://assets/ui/toon/hud_btn_jump.png")
const BASE := preload("res://assets/ui/toon/hud_joystick_base.png")
const KNOB := preload("res://assets/ui/toon/hud_joystick_knob.png")


func _action(rect: Rect2, title: String, art: Texture2D, down: bool) -> void:
	var center := rect.get_center() + (Vector2(2, 4) if down else Vector2.ZERO)
	var extent := Vector2(258, 222) if art == ATTACK else Vector2(128, 128)
	if down:
		extent *= 0.93
	draw_texture_rect(art, Rect2(center - extent * 0.5, extent), false, Color.WHITE.darkened(0.18) if down else Color.WHITE)
	var fs := 36 if art == ATTACK else 28
	var at := center + Vector2(-70, extent.y * 0.44)
	Toon.lettering(self, Toon.headline, at, title, fs, Toon.PAPER, 10, HORIZONTAL_ALIGNMENT_CENTER, 140)


func _draw() -> void:
	var corner := get_viewport_rect().size
	draw_colored_polygon(PackedVector2Array([corner, corner - Vector2(268, 0), corner - Vector2(0, 181)]), Toon.GOLD)
	draw_line(corner - Vector2(268, 0), corner - Vector2(0, 181), Toon.INK, 20, true)
	draw_line(corner - Vector2(268, 0), corner - Vector2(0, 181), Toon.PAPER, 9, true)
	_action(_attack_rect(), "공격", ATTACK, _attack_id >= 0)
	_action(_guard_rect(), "방어", DEFEND, _guard_id >= 0)
	_action(_dash_rect(), "대시", DASH, _dash_id >= 0)
	var cd: float = player.combat.cooldowns.get("dash", 0.0)
	if cd >= 0.05 and not player.combat.dash_ready():   # 0.0 으로 보일 만큼 남았으면 그냥 켠 상태로
		# 쿨타임: 어둡게 덮고 남은 초 (두 번째 대시를 쓸 수 있는 동안은 안 덮음)
		var dc := _dash_rect().get_center()
		draw_circle(dc, 40.0, Color(0.05, 0.05, 0.12, 0.55))
		Toon.lettering(self, Toon.headline, dc + Vector2(-40, 10), "%.1f" % (ceilf(cd * 10.0) / 10.0), 26, Toon.PAPER, 6, HORIZONTAL_ALIGNMENT_CENTER, 80)
	var base := _stick_origin if _stick_id >= 0 else _stick_home()
	draw_texture_rect(BASE, Rect2(base - Vector2(100, 100), Vector2(200, 200)), false)
	if _stick_id >= 0:
		# 원화 중앙의 고정 손잡이를 가리고 실제 드래그 위치에 손잡이를 그린다.
		draw_circle(base, 44, Color("#556139"))
		var knob := base + (_stick_pos - base).limit_length(STICK_R)
		draw_texture_rect(KNOB, Rect2(knob - Vector2(48, 48), Vector2(96, 96)), false)
