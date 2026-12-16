extends Control
## 전투 화면 표시: 왼쪽 위 HP, 오른쪽 아래 스킬 1~5 칸(커맨드 화살표·쓰고 나면 쿨타임 게이지와 남은 초), 맞으면 화면 가장자리가 잠깐 붉게.
## 터치 화면에선 공격 버튼 위에 둔다. 스킬을 꺼 둔 동안은 숨김.
## 시험용: HP 아래 '고블린 소환' 버튼 (PC 는 G 키, 마우스가 잠겨 있으면 Esc 로 풀고 누름)

var player: Node
var _hurt := 0.0
var _hp := 1.0
var _hp_shown := 1.0
const Moves := preload("res://scripts/combat/moves.gd")
const SKILL_NAME := {"skill_w": "돌진", "skill_s": "찍기", "skill_a": "후리기", "skill_d": "추적", "skill_c": "회오리"}
## 넘패드 번호 → 화살표 방향 (화면 기준, y 아래). 5 = 중립(점)
const NUM_DIR := {"8": Vector2(0, -1), "2": Vector2(0, 1), "4": Vector2(-1, 0), "6": Vector2(1, 0),
	"7": Vector2(-1, -1), "9": Vector2(1, -1), "1": Vector2(-1, 1), "3": Vector2(1, 1)}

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
	var cell := Vector2(62, 62)
	var gap := 6.0
	var n := Moves.SKILLS.size()
	var right := Vector2(s.x - 16, s.y - 16) if not touch else Vector2(s.x - 16, s.y - 300)
	var x0 := right.x - n * cell.x - (n - 1) * gap
	for i in n:
		var sk: Dictionary = Moves.SKILLS[i]
		var rr := Rect2(Vector2(x0 + i * (cell.x + gap), right.y - cell.y), cell)
		var cd: float = player.combat.cooldown_ratio(sk.skill)
		draw_rect(rr, Color(0.08, 0.06, 0.1, 0.65))
		draw_rect(rr, Color(1, 1, 1, 0.55 if cd <= 0.0 else 0.25), false, 2.0)
		draw_string(f, rr.position + Vector2(4, 13), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.6))
		draw_string(f, rr.position + Vector2(0, 26), SKILL_NAME.get(sk.skill, ""), HORIZONTAL_ALIGNMENT_CENTER, cell.x, 13, Color(1, 0.9, 0.7, 0.9))
		_draw_cmd(sk.cmd, rr.position + Vector2(cell.x * 0.5, 45), 0.5 if cd > 0.0 else 1.0)
		if cd > 0.0:
			# 시계 방향 게이지 (남은 시간) + 남은 초
			var c := rr.get_center()
			var pts := PackedVector2Array([c])
			var seg := 24
			for k in seg + 1:
				var a := -PI * 0.5 + TAU * cd * float(k) / seg
				pts.append(c + Vector2(cos(a), sin(a)) * cell.x * 0.48)
			draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
			var left: float = player.combat.cooldowns.get(sk.skill, 0.0)
			draw_string_outline(f, rr.position + Vector2(0, 40), "%.1f" % left if left < 10.0 else "%d" % int(ceil(left)), HORIZONTAL_ALIGNMENT_CENTER, cell.x, 20, 4, Color(0, 0, 0, 0.8))
			draw_string(f, rr.position + Vector2(0, 40), "%.1f" % left if left < 10.0 else "%d" % int(ceil(left)), HORIZONTAL_ALIGNMENT_CENTER, cell.x, 20, Color.WHITE)
	_draw_hurt(s)


## 커맨드를 화살표로 (5 = 점). center 는 줄 가운데
func _draw_cmd(cmd: String, center: Vector2, alpha: float) -> void:
	var w := 15.0
	var x := center.x - w * (cmd.length() - 1) * 0.5
	var col := Color(1, 1, 1, 0.95 * alpha)
	for ch in cmd:
		var p := Vector2(x, center.y)
		if NUM_DIR.has(ch):
			var d: Vector2 = NUM_DIR[ch].normalized()
			var tip := p + d * 6.0
			var tail := p - d * 6.0
			draw_line(tail, tip, col, 2.0, true)
			var side := Vector2(-d.y, d.x)
			draw_colored_polygon(PackedVector2Array([tip + d * 1.5, tip - d * 4.0 + side * 3.5, tip - d * 4.0 - side * 3.5]), col)
		else:
			draw_circle(p, 2.5, col)
		x += w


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
