extends Control
## 전투 화면 표시: 왼쪽 위 HP, 오른쪽 아래 W·A·S·D 십자 쿨타임 (기획서 5.3), 맞으면 화면 가장자리가 잠깐 붉게.
## 터치 화면에선 십자를 공격 버튼 위에 둔다. 스킬을 꺼 둔 동안은 십자를 숨김.
## 시험용: HP 아래 '고블린 소환' 버튼 (PC 는 G 키, 마우스가 잠겨 있으면 Esc 로 풀고 누름)

var player: Node
var _hurt := 0.0
var _hp := 1.0
var _hp_shown := 1.0
const SLOT_POS := {"W": Vector2(0, -1), "S": Vector2(0, 1), "A": Vector2(-1, 0), "D": Vector2(1, 0), "C": Vector2(0, 0)}
const SLOT_NAME := {"W": "돌진", "S": "찍기", "A": "후리기", "D": "추적", "C": "회오리"}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c: Node = player.combat
	c.hp_changed.connect(func(hp: float, mx: float): _hp = hp / mx)
	c.hurt.connect(func(strong: bool): _hurt = 1.0 if strong else 0.6)
	var b := Button.new()
	b.text = "고블린 소환 (G)"
	b.position = Vector2(16, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(func(): player.spawn_goblin())
	add_child(b)


func _process(delta: float) -> void:
	_hurt = maxf(0.0, _hurt - delta * 2.5)
	_hp_shown = lerpf(_hp_shown, _hp, 1.0 - exp(-4.0 * delta))
	queue_redraw()


func _draw() -> void:
	var s := get_viewport_rect().size
	var f := get_theme_default_font()
	# HP
	var r := Rect2(16, 16, 260, 18)
	draw_rect(r.grow(2), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(r.position, Vector2(r.size.x * _hp_shown, r.size.y)), Color(1, 0.85, 0.85, 0.9))
	draw_rect(Rect2(r.position, Vector2(r.size.x * _hp, r.size.y)), Color(0.85, 0.15, 0.2))
	draw_string(f, r.position + Vector2(6, 15), "HP %d / %d" % [int(player.combat.hp), int(player.combat.MAX_HP)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	# 쿨타임 십자
	if not player.combat.SKILLS_ENABLED:
		_draw_hurt(s)
		return
	var touch := DisplayServer.is_touchscreen_available()
	var center := Vector2(s.x - 120, s.y - 130) if not touch else Vector2(s.x - 210, s.y - 330)
	var cell := 44.0
	for slot in SLOT_POS:
		var p: Vector2 = center + SLOT_POS[slot] * (cell + 6)
		var rr := Rect2(p - Vector2(cell, cell) * 0.5, Vector2(cell, cell))
		var cd: float = player.combat.cooldown_ratio(slot)
		draw_rect(rr, Color(0.08, 0.06, 0.1, 0.65))
		draw_rect(rr, Color(1, 1, 1, 0.55 if cd <= 0.0 else 0.25), false, 2.0)
		if cd > 0.0:
			# 시계 방향 게이지 (남은 시간)
			var pts := PackedVector2Array([rr.get_center()])
			var n := 24
			for i in n + 1:
				var a := -PI * 0.5 + TAU * cd * float(i) / n
				pts.append(rr.get_center() + Vector2(cos(a), sin(a)) * cell * 0.72)
			draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
		var key: String = slot if slot != "C" else "차지"
		draw_string(f, rr.position + Vector2(0, 17), key, HORIZONTAL_ALIGNMENT_CENTER, cell, 14, Color(1, 1, 1, 0.9))
		draw_string(f, rr.position + Vector2(0, 36), SLOT_NAME[slot], HORIZONTAL_ALIGNMENT_CENTER, cell, 11, Color(1, 0.9, 0.7, 0.85))
	_draw_hurt(s)


## 맞았을 때 화면 가장자리 붉게
func _draw_hurt(s: Vector2) -> void:
	if _hurt > 0.0:
		var c := Color(0.85, 0.05, 0.05, 0.45 * _hurt)
		var w := 70.0
		for i in 6:
			var k := float(i) / 6.0
			var cc := Color(c.r, c.g, c.b, c.a * (1.0 - k))
			var o := w * k
			draw_rect(Rect2(o, o, s.x - o * 2, w / 6.0), cc)
			draw_rect(Rect2(o, s.y - o - w / 6.0, s.x - o * 2, w / 6.0), cc)
			draw_rect(Rect2(o, o, w / 6.0, s.y - o * 2), cc)
			draw_rect(Rect2(s.x - o - w / 6.0, o, w / 6.0, s.y - o * 2), cc)
