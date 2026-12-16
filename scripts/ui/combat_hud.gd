extends Control
## 게임 화면 HUD (12-16 사용자 시안 hud_mockup_2560x1440 기준, 1280×720 좌표). 그림은 assets/ui/hud/ (사용자 제공 부품).
## 왼쪽 위: 초상화·이름·HP·SP·EXP·레벨 / 그 아래: 퀘스트 판(지금은 시험 전투 처치 수), 전투 기록 창
## 오른쪽 위: 업데이트·메뉴·줌 +/-·지도 버튼, 미니맵(위에서 본 실제 화면), 지역 이름·좌표
## 가운데 아래: 스킬 1~5 카드(아이콘·커맨드 화살표·쿨타임) / 왼쪽: 아이템 칸 3개(1~3 키, 아직 아이템 없음)
## 머리 위: 주인공 상태 아이콘, 적 이름·레벨·HP·CC 남은 시간. 맞으면 화면 가장자리 붉게.
## 아직 없는 시스템(SP·경험치·레벨·아이템·메뉴·지도)은 빈 막대·잠긴 버튼으로 둠

const Moves := preload("res://scripts/combat/moves.gd")
const UI := "res://assets/ui/hud/"
const HERO_NAME := "김진아"
const HERO_TITLE := "검은 비단의 구원자"
const AREA_NAME := "신전 초원"

## 스킬 → 카드 아이콘·이름
const SKILL_ICON := {"skill_w": "icon_skill_dash", "skill_s": "icon_skill_stomp", "skill_a": "icon_skill_slash",
	"skill_d": "icon_skill_kick", "skill_c": "icon_skill_tornado"}
const SKILL_NAME := {"skill_w": "돌진", "skill_s": "내려찍기", "skill_a": "후리기", "skill_d": "추적", "skill_c": "회오리"}
const ITEMS := [["icon_item_hp_potion", "회복"], ["icon_item_sp_potion", "SP 회복"], ["icon_item_scroll", "특수"]]
## 넘패드 번호 → 화살표 방향 (화면 기준, y 아래). 5 = 중립(점)
const NUM_DIR := {"8": Vector2(0, -1), "2": Vector2(0, 1), "4": Vector2(-1, 0), "6": Vector2(1, 0),
	"7": Vector2(-1, -1), "9": Vector2(1, -1), "1": Vector2(-1, 1), "3": Vector2(1, 1)}

const GOLD := Color(0.96, 0.82, 0.45)
const LOG_LINES := 4
const LOG_LIFE := 9.0
const FRAME_SCALE := 0.55
const MAP_SIZE := 150.0
const MAP_RANGE := 36.0     ## 미니맵 반지름이 나타내는 거리(m)

var player: Node
var _hurt := 0.0
var _hp := 1.0
var _hp_shown := 1.0
var _tex := {}
var _font: Font
var _log: Array = []          ## [글, 색, 시각]
var _now := 0.0
var _portrait: TextureRect
var _map_rect: TextureRect
var _map_vp: SubViewport
var _map_cam: Camera3D
var _map_t := 0.0
var _btns := {}               ## 이름 → TextureButton
var _goblin_btn: Button
var _top: Control             ## 그림은 모두 여기에 (초상화·미니맵 그림 위에 테두리·점이 오게 맨 마지막 자식)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	var c: Node = player.combat
	c.hp_changed.connect(func(hp: float, mx: float): _hp = hp / mx)
	c.hurt.connect(func(strong: bool): _hurt = 1.0 if strong else 0.6)
	c.log_line.connect(add_log)
	_make_portrait()
	_make_minimap()
	_make_buttons()
	_goblin_btn = Button.new()
	_goblin_btn.text = "고블린 소환 (G)"
	_goblin_btn.focus_mode = Control.FOCUS_NONE
	_goblin_btn.add_theme_font_size_override("font_size", 13)
	_goblin_btn.pressed.connect(func(): player.spawn_goblin())
	add_child(_goblin_btn)
	_goblin_btn.position = Vector2(18, 162)
	_top = Control.new()
	_top.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.draw.connect(_draw_all)
	add_child(_top)
	# 원래 오른쪽 위 글자 업데이트 버튼은 둥근 버튼으로 대신하고, 받는 중 막대·상태 글만 미니맵 아래에 남김
	var ub := player.get_parent().get_node_or_null("UpdateLayer/UpdateButton")
	if ub:
		var b := ub.get_node_or_null("Button")
		if b:
			b.visible = false
		ub.offset_top = 196.0
		ub.offset_bottom = 236.0
	add_log("[안내] G 키 또는 왼쪽 버튼으로 시험용 고블린을 부를 수 있다", Color(0.8, 0.85, 0.95))


func tex(name_: String) -> Texture2D:
	if not _tex.has(name_):
		_tex[name_] = load(UI + name_ + ".png")
	return _tex[name_]


func add_log(text: String, color := Color.WHITE) -> void:
	_log.append([text, color, _now])
	while _log.size() > LOG_LINES:
		_log.pop_front()


# ================================================================ 만들기
## 초상화: 캐릭터 얼굴을 따로 찍은 사진 (시작하고 잠깐 뒤 한 번 찍어 고정)
func _make_portrait() -> void:
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.material = _circle_mat()
	add_child(_portrait)
	var r := 70.0 * FRAME_SCALE
	var center := Vector2(12, 6) + Vector2(102, 102) * FRAME_SCALE
	_portrait.position = center - Vector2(r, r)
	_portrait.size = Vector2(r, r) * 2.0
	get_tree().create_timer(1.2).timeout.connect(_shoot_portrait)


func _shoot_portrait() -> void:
	var m: Node3D = player.model
	if m == null or not m.has_method("bone_world") or m.bone_world("head") == null:
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(192, 192)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	var cam := Camera3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.13, 0.17, 0.3)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.ambient_light_energy = 0.6
	cam.environment = env
	cam.fov = 26.0
	cam.near = 0.05
	cam.far = 1.4       # 얼굴만 (뒤 풍경은 안 찍힘 → 남색 바탕)
	vp.add_child(cam)
	var head: Vector3 = m.bone_world("head") + Vector3.UP * 0.07
	var face := m.rotation.y
	var fwd := Vector3(-sin(face), 0.0, -cos(face))
	cam.global_position = head + fwd * 0.75 + Vector3.UP * 0.04
	cam.look_at(head, Vector3.UP)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_portrait.texture = ImageTexture.create_from_image(vp.get_texture().get_image())
	vp.queue_free()


## 미니맵: 위에서 내려다본 작은 화면 (0.5초마다 한 번 다시 찍음)
func _make_minimap() -> void:
	_map_vp = SubViewport.new()
	_map_vp.size = Vector2i(160, 160)
	_map_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_map_vp)
	_map_cam = Camera3D.new()
	_map_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_map_cam.size = MAP_RANGE * 2.0
	_map_cam.near = 1.0
	_map_cam.far = 200.0
	_map_vp.add_child(_map_cam)
	_map_rect = TextureRect.new()
	_map_rect.texture = _map_vp.get_texture()
	_map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_rect.material = _circle_mat()
	add_child(_map_rect)


func _circle_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float d = length(UV - vec2(0.5));
	c.a *= smoothstep(0.5, 0.485, d);
	COLOR = c;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


## 오른쪽 위 둥근 버튼들
func _make_buttons() -> void:
	for n in ["update", "menu", "plus", "minus", "map"]:
		var b := TextureButton.new()
		b.texture_normal = tex("btn_%s_normal" % n)
		b.texture_pressed = tex("btn_%s_pressed" % n)
		b.texture_disabled = tex("btn_%s_disabled" % n)
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.size = Vector2(44, 44)
		b.focus_mode = Control.FOCUS_NONE
		add_child(b)
		_btns[n] = b
	_btns.update.pressed.connect(func(): Updater.start())
	_btns.plus.pressed.connect(func(): player.zoom_camera(0.85))
	_btns.minus.pressed.connect(func(): player.zoom_camera(1.0 / 0.85))
	_btns.menu.disabled = true      # 메뉴·지도는 아직 없음
	_btns.map.disabled = true
	_btns.menu.tooltip_text = "메뉴 (준비 중)"
	_btns.map.tooltip_text = "지도 (준비 중)"


func _layout(s: Vector2) -> void:
	var mx := s.x - 12.0 - MAP_SIZE
	_map_rect.position = Vector2(mx, 10) + Vector2(MAP_SIZE, MAP_SIZE) * 0.06
	_map_rect.size = Vector2(MAP_SIZE, MAP_SIZE) * 0.88
	var bx := mx - 8.0
	_btns.update.position = Vector2(bx - 3 * 50, 10)
	_btns.menu.position = Vector2(bx - 2 * 50, 10)
	_btns.plus.position = Vector2(bx - 50, 10)
	_btns.minus.position = Vector2(bx - 50, 60)
	_btns.map.position = Vector2(bx - 50, 110)
	_btns.update.disabled = not Updater.can_press()
	_btns.update.modulate = Color(1.0, 0.92, 0.6) if Updater.has_update() else Color.WHITE


# ================================================================ 매 프레임
func _process(delta: float) -> void:
	_now += delta
	_hurt = maxf(0.0, _hurt - delta * 2.5)
	_hp_shown = lerpf(_hp_shown, _hp, 1.0 - exp(-4.0 * delta))
	_layout(get_viewport_rect().size)
	_map_t -= delta
	if _map_t <= 0.0 and _map_cam:
		_map_t = 0.5
		var p: Vector3 = player.global_position
		_map_cam.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN, Vector3.FORWARD), p + Vector3.UP * 80.0)
		_map_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_top.queue_redraw()


func _draw_all() -> void:
	var s := get_viewport_rect().size
	_draw_player_frame()
	_draw_quest()
	_draw_log(s)
	_draw_minimap(s)
	_draw_overheads()
	_draw_skills(s)
	_draw_items(s)
	_draw_hurt(s)


func _text(p: Vector2, t: String, size: int, col := Color.WHITE, outline := 4, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	if outline > 0:
		_top.draw_string_outline(_font, p, t, align, width, size, outline, Color(0.05, 0.05, 0.1, 0.85))
	_top.draw_string(_font, p, t, align, width, size, col)


func _bar(tex_name: String, pos: Vector2, size: Vector2, ratio: float, ghost := -1.0) -> void:
	var t := tex(tex_name)
	if ghost > ratio:
		var gw := t.get_width() * ghost
		_top.draw_texture_rect_region(t, Rect2(pos, Vector2(size.x * ghost, size.y)), Rect2(0, 0, gw, t.get_height()), Color(1, 0.9, 0.9, 0.55))
	if ratio <= 0.0:
		return
	_top.draw_texture_rect_region(t, Rect2(pos, Vector2(size.x * ratio, size.y)), Rect2(0, 0, t.get_width() * ratio, t.get_height()))


## 왼쪽 위: 초상화 테두리·이름·HP·SP·EXP·레벨
func _draw_player_frame() -> void:
	var o := Vector2(12, 6)
	var k := FRAME_SCALE
	var ft := tex("player_hud_frame")
	_top.draw_texture_rect(ft, Rect2(o, ft.get_size() * k), false)
	var c: Node = player.combat
	_bar("hp_fill", o + Vector2(177, 58) * k, Vector2(580, 30) * k, _hp, _hp_shown)
	_bar("sp_fill", o + Vector2(176, 104) * k, Vector2(462, 20) * k, 0.0)       # SP 는 아직 없음
	_bar("exp_fill", o + Vector2(179, 134) * k, Vector2(432, 8) * k, 0.0)
	_text(o + Vector2(184, 48) * k, HERO_NAME, 17)
	var nw := _font.get_string_size(HERO_NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_text(o + Vector2(184, 48) * k + Vector2(nw + 8, 0), HERO_TITLE, 11, Color(0.85, 0.85, 0.9))
	_text(o + Vector2(196, 82) * k, "HP %d / %d" % [int(c.hp), int(c.MAX_HP)], 12, Color.WHITE, 3)
	_text(o + Vector2(652, 122) * k, "SP 0", 11, Color(0.6, 0.85, 1.0), 3)
	_text(o + Vector2(160, 166) * k - Vector2(14, 0), "1", 14, GOLD, 3, HORIZONTAL_ALIGNMENT_CENTER, 28)


## 퀘스트 판 (퀘스트 시스템 전까지는 시험 전투 처치 수)
func _draw_quest() -> void:
	var r := Rect2(16, 112, 300, 44)
	_panel("panel_log_quest_9slice", r)
	_text(r.position + Vector2(12, 17), "시험 전투", 11, GOLD, 3)
	_text(r.position + Vector2(12, 36), "고블린을 물리쳐라  %d" % int(player.combat.kills), 15, Color.WHITE, 3)


func _panel(name_: String, r: Rect2, a := 0.82) -> void:
	var t := tex(name_)
	var m := 12.0
	# 9-slice: 모서리 12px 고정, 나머지 늘림
	var ts := t.get_size()
	var src := [0.0, m, ts.x - m, ts.x]
	var srcy := [0.0, m, ts.y - m, ts.y]
	var dx := [r.position.x, r.position.x + m * 0.5, r.end.x - m * 0.5, r.end.x]
	var dy := [r.position.y, r.position.y + m * 0.5, r.end.y - m * 0.5, r.end.y]
	for i in 3:
		for j in 3:
			_top.draw_texture_rect_region(t, Rect2(dx[i], dy[j], dx[i + 1] - dx[i], dy[j + 1] - dy[j]),
				Rect2(src[i], srcy[j], src[i + 1] - src[i], srcy[j + 1] - srcy[j]), Color(1, 1, 1, a))


## 전투 기록 창 (오래된 줄은 흐려지다 사라짐)
func _draw_log(s: Vector2) -> void:
	var live: Array = []
	for l in _log:
		if _now - float(l[2]) < LOG_LIFE:
			live.append(l)
	if live.is_empty():
		return
	var lh := 19.0
	var r := Rect2(14, s.y * 0.4, 360, live.size() * lh + 12)
	_panel("panel_log_quest_9slice", r, 0.7)
	for i in live.size():
		var l: Array = live[i]
		var age := _now - float(l[2])
		var col: Color = l[1]
		col.a = clampf((LOG_LIFE - age) / 1.5, 0.0, 1.0)
		_text(r.position + Vector2(12, 20 + i * lh), l[0], 12, col, 3)


## 미니맵 테두리·주인공 화살표·적 점·북쪽·지역 이름
func _draw_minimap(s: Vector2) -> void:
	var o := Vector2(s.x - 12.0 - MAP_SIZE, 10)
	var center := o + Vector2(MAP_SIZE, MAP_SIZE) * 0.5
	var rad := MAP_SIZE * 0.44
	var p: Vector3 = player.global_position
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.has_method("alive") and e.alive():
			var d: Vector3 = e.global_position - p
			var v := Vector2(d.x, d.z) / MAP_RANGE * rad
			if v.length() < rad - 4.0:
				_top.draw_circle(center + v, 3.5, Color(0.95, 0.2, 0.2))
				_top.draw_arc(center + v, 3.5, 0, TAU, 12, Color(0.2, 0, 0), 1.0)
	# 주인공: 바라보는 방향 화살표 (북 = -Z 가 위)
	var f: float = player.model.rotation.y
	var dir := Vector2(-sin(f), -cos(f))
	var side := Vector2(-dir.y, dir.x)
	_top.draw_colored_polygon(PackedVector2Array([center + dir * 9, center - dir * 6 + side * 6, center - dir * 3, center - dir * 6 - side * 6]), Color.WHITE)
	_top.draw_polyline(PackedVector2Array([center + dir * 9, center - dir * 6 + side * 6, center - dir * 3, center - dir * 6 - side * 6, center + dir * 9]), Color(0.1, 0.1, 0.2), 1.5)
	var ft := tex("minimap_frame")
	_top.draw_texture_rect(ft, Rect2(o, Vector2(MAP_SIZE, MAP_SIZE)), false)
	var n := o + Vector2(MAP_SIZE * 0.5, 4)
	_top.draw_circle(n, 9, Color(0.06, 0.08, 0.16))
	_top.draw_arc(n, 9, 0, TAU, 20, GOLD, 1.5)
	_text(n + Vector2(-9, 5), "N", 11, Color.WHITE, 0, HORIZONTAL_ALIGNMENT_CENTER, 18)
	_text(Vector2(o.x - 30, o.y + MAP_SIZE + 18), "%s · %d, %d" % [AREA_NAME, int(p.x), int(p.z)], 12, Color.WHITE, 3, HORIZONTAL_ALIGNMENT_CENTER, MAP_SIZE + 40)
	_text(Vector2(_btns.update.position.x - 6, 70), "업데이트 · 메뉴", 10, Color(0.9, 0.9, 0.95), 3, HORIZONTAL_ALIGNMENT_CENTER, 106)


## 머리 위: 주인공 상태 아이콘 / 적 이름판
func _draw_overheads() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var c: Node = player.combat
	var icons: Array = []
	if c.guarding():
		icons.append("icon_status_buff_shield")
	if (c.full_invuln > 0.0 or c.invuln > 0.0) and icons.is_empty():
		icons.append("icon_status_buff_shield")
	if c.unstoppable_t > 0.0 or (not c._act.is_empty() and c._act.def.get("unstoppable", false)):
		icons.append("icon_status_buff_haste")
	if c.is_stunned():
		icons.append("icon_status_debuff_stun")
	if not icons.is_empty():
		var head: Vector3 = player.global_position + Vector3.UP * 2.05
		if not cam.is_position_behind(head):
			var sp := cam.unproject_position(head)
			var sz := 30.0
			var x0 := sp.x - (icons.size() * (sz + 4) - 4) * 0.5
			for i in icons.size():
				_top.draw_texture_rect(tex(icons[i]), Rect2(x0 + i * (sz + 4), sp.y - sz, sz, sz), false)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.has_method("alive") or not e.alive():
			continue
		if e.global_position.distance_to(player.global_position) > 22.0:
			continue
		var top: Vector3 = e.global_position + Vector3.UP * (float(e.get("hurt_height")) + 0.55 if e.get("hurt_height") != null else 1.6)
		if cam.is_position_behind(top):
			continue
		var p := cam.unproject_position(top)
		var w := 84.0
		var nm := "Lv%d %s" % [int(e.get("level")) if e.get("level") != null else 1, str(e.get("display_name")) if e.get("display_name") != null else "적"]
		_text(p + Vector2(-w * 0.5 - 20, -8), nm, 11, Color(1.0, 0.9, 0.6), 3, HORIZONTAL_ALIGNMENT_CENTER, w + 40)
		var br := Rect2(p + Vector2(-w * 0.5, -2), Vector2(w, 6))
		_top.draw_rect(br.grow(1.5), Color(0.05, 0.05, 0.08, 0.85))
		_bar("boss_hp_fill", br.position, br.size, clampf(float(e.hp) / float(e.MAX_HP), 0.0, 1.0))
		var cc: Dictionary = e._cc
		if not cc.is_empty() and cc.has("t"):
			var ip := br.position + Vector2(-26, -4)
			_top.draw_texture_rect(tex("icon_status_debuff_stun"), Rect2(ip, Vector2(20, 20)), false)
			_text(ip + Vector2(23, 15), "%.1f" % maxf(float(cc.t), 0.0), 11, Color.WHITE, 3)


## 가운데 아래: 스킬 카드 1~5
func _draw_skills(s: Vector2) -> void:
	if not player.combat.SKILLS_ENABLED:
		return
	var cell := 58.0
	var gap := 12.0
	var n := Moves.SKILLS.size()
	var x0 := s.x * 0.5 - (n * cell + (n - 1) * gap) * 0.5
	var y0 := s.y - cell - 40.0
	for i in n:
		var sk: Dictionary = Moves.SKILLS[i]
		var r := Rect2(x0 + i * (cell + gap), y0, cell, cell)
		var cd: float = player.combat.cooldown_ratio(sk.skill)
		_top.draw_texture_rect(tex("card_cooldown_base"), r, false)
		var ir := r.grow(-5)
		_top.draw_texture_rect(tex(SKILL_ICON.get(sk.skill, "icon_skill_kick")), ir, false, Color(1, 1, 1, 1) if cd <= 0.0 else Color(0.55, 0.55, 0.65))
		if cd > 0.0:
			# 남은 시간만큼 어둡게 (시계 방향으로 걷힘)
			var c := ir.get_center()
			var pts := PackedVector2Array([c])
			var seg := 28
			for j in seg + 1:
				var a := -PI * 0.5 + TAU * cd * float(j) / seg
				pts.append(c + Vector2(cos(a), sin(a)) * ir.size.x * 0.72)
			_top.draw_colored_polygon(pts, Color(0.02, 0.0, 0.08, 0.55))
			var left: float = player.combat.cooldowns.get(sk.skill, 0.0)
			var t := "%d" % int(ceil(left)) if left >= 1.0 else "%.1f" % left
			_text(r.position + Vector2(0, cell * 0.66), t, 24, Color.WHITE, 5, HORIZONTAL_ALIGNMENT_CENTER, cell)
		_text(r.position + Vector2(-10, cell + 16), SKILL_NAME.get(sk.skill, ""), 12, Color.WHITE, 3, HORIZONTAL_ALIGNMENT_CENTER, cell + 20)
		_draw_cmd(sk.cmd, r.position + Vector2(cell * 0.5, cell + 30), 0.5 if cd > 0.0 else 1.0)
		_text(r.position + Vector2(4, 13), str(i + 1), 10, Color(1, 1, 1, 0.7), 3)


## 왼쪽: 아이템 칸 (아직 아이템이 없어 잠긴 모습). PC 는 1~3 키
func _draw_items(s: Vector2) -> void:
	var cell := 54.0
	var touch := DisplayServer.is_touchscreen_available() or OS.get_environment("BS_TOUCH") != ""
	var y0 := s.y - (300.0 if touch else 120.0)
	for i in ITEMS.size():
		var r := Rect2(40 + i * (cell + 14), y0, cell, cell)
		_top.draw_texture_rect(tex("slot_item_disabled"), r, false)
		_top.draw_texture_rect(tex(ITEMS[i][0]), r.grow(-6), false, Color(1, 1, 1, 0.45))
		_text(r.position + Vector2(-10, cell + 15), ITEMS[i][1], 11, Color(0.85, 0.85, 0.9), 3, HORIZONTAL_ALIGNMENT_CENTER, cell + 20)
		if not touch:
			_text(r.position + Vector2(4, 13), str(i + 1), 10, Color(1, 1, 1, 0.7), 3)


## 커맨드를 화살표로 (5 = 점). center 는 줄 가운데
func _draw_cmd(cmd: String, center: Vector2, alpha: float) -> void:
	var w := 13.0
	var x := center.x - w * (cmd.length() - 1) * 0.5
	var col := Color(GOLD, 0.95 * alpha)
	for ch in cmd:
		var p := Vector2(x, center.y)
		if NUM_DIR.has(ch):
			var d: Vector2 = NUM_DIR[ch].normalized()
			var tip := p + d * 5.0
			var tail := p - d * 5.0
			_top.draw_line(tail, tip, col, 2.0, true)
			var side := Vector2(-d.y, d.x)
			_top.draw_colored_polygon(PackedVector2Array([tip + d * 1.5, tip - d * 3.5 + side * 3.0, tip - d * 3.5 - side * 3.0]), col)
		else:
			_top.draw_circle(p, 2.2, col)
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
			_top.draw_rect(Rect2(o, o, s.x - o * 2, w / 6.0), cc)
			_top.draw_rect(Rect2(o, s.y - o - w / 6.0, s.x - o * 2, w / 6.0), cc)
			_top.draw_rect(Rect2(o, o, w / 6.0, s.y - o * 2), cc)
			_top.draw_rect(Rect2(s.x - o - w / 6.0, o, w / 6.0, s.y - o * 2), cc)
