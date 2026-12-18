extends Control
## 히어로툰 HUD · 1280×720 기준
## 왼쪽 위: 초상화·이름·HP·SP·레벨 / 그 아래: 퀘스트 판(지금은 시험 전투 처치 수), 전투 기록 창
## 오른쪽 위: 업데이트·메뉴·줌 +/-·지도 버튼, 미니맵(위에서 본 실제 화면), 지역 이름·좌표
## 가운데 아래: 스킬 1~5 카드(아이콘·커맨드 화살표·쿨타임) / 왼쪽: 아이템 칸 3개(1~3 키, 아직 아이템 없음)
## 머리 위: 주인공 상태 아이콘, 적 이름·레벨·HP·CC 남은 시간. 맞으면 화면 가장자리 붉게.
## 아직 없는 시스템(SP·경험치·레벨·아이템)은 빈 막대·잠긴 버튼으로 둠

const Moves := preload("res://scripts/combat/moves.gd")
const GameMenuUi := preload("res://scripts/ui/game_menu_ui.gd")
const SkillTreeUi := preload("res://scripts/ui/skill_tree_ui.gd")
const InventoryUi := preload("res://scripts/ui/inventory_ui.gd")
const ComicStyle := preload("res://scripts/ui/comic_ui_style.gd")
const BoguData := preload("res://scripts/ui/bogu_data.gd")
const UI := "res://assets/ui/hud/"
const HERO_NAME := "김진아"
const HERO_TITLE := "검은 비단의 구원자"
const AREA_NAME := "신전 초원"

## 스킬 → 카드 아이콘·이름
const SKILL_ATLAS := preload("res://assets/ui/toon/skills.png")
const SKILL_ICON := {
	"skill_w": Vector2(0, 0), "skill_s": Vector2(1, 0), "skill_a": Vector2(2, 0),
	"skill_d": Vector2(0, 1), "skill_c": Vector2(1, 1),
}
const SKILL_NAME := {"skill_w": "돌진", "skill_s": "내려찍기", "skill_a": "후리기", "skill_d": "추적", "skill_c": "회오리"}
const ITEM_ART := preload("res://assets/ui/toon/quick_items.png")
# 가운데 카드 기준 위치, 회전각, 배경색, 스프라이트 시트의 열 순서.
const ITEMS := [
	{"label": "회복", "key": "Z", "offset": Vector2(-82, 22), "angle": -30, "color": Color("#ab275e")},
	{"label": "SP 회복", "key": "X", "offset": Vector2.ZERO, "angle": -4, "color": Color("#205783")},
	{"label": "특수", "key": "C", "offset": Vector2(85, 22), "angle": 21, "color": Color("#c2874c")},
]
## 넘패드 번호 → 화살표 방향 (화면 기준, y 아래). 5 = 중립(점)
const NUM_DIR := {"8": Vector2(0, -1), "2": Vector2(0, 1), "4": Vector2(-1, 0), "6": Vector2(1, 0),
	"7": Vector2(-1, -1), "9": Vector2(1, -1), "1": Vector2(-1, 1), "3": Vector2(1, 1)}

const Toon := preload("res://scripts/ui/toon.gd")
const GOLD := Toon.GOLD
const LOG_LINES := 4
const LOG_LIFE := 9.0
const MAP_SIZE := 198.0
const MAP_INNER := 0.834   ## minimap_frame 안쪽 구멍 반지름 비율
const MAP_RANGE := 36.0     ## 미니맵 반지름이 나타내는 거리(m)

var player: Node
var _hurt := 0.0
var _hp := 1.0
var _hp_shown := 1.0
var _tex := {}
var _font: Font
var _name_font := Toon.tracked(Toon.BODY, -2)
var _value_font := Toon.tracked(Toon.BODY, -1)
var _log: Array = []          ## [글, 색, 시각]
var _now := 0.0
var _ring := TextureRect.new()
var _map_rect: TextureRect
var _map_vp: SubViewport
var _map_cam: Camera3D
var _map_t := 0.0
var _btns := {}               ## 이름 → TextureButton
var _goblin_btn: Button
var _menu_btn: Button
var _top: Control             ## 그림은 모두 여기에 (초상화·미니맵 그림 위에 테두리·점이 오게 맨 마지막 자식)
var _overlay_layer: CanvasLayer
var _menu_ui: Control
var _skill_ui: Control
var _inv_ui: Control
var _bogu_bar_open := false
var _item_cd := 0.0


var _cards := {}
var _fingers := {}
var _flash := {}
var _touch := DisplayServer.is_touchscreen_available() or OS.get_environment("BS_TOUCH") != ""


func _make_card(key: String, title: String, action: Callable) -> void:
	var button := Button.new()
	button.name = key
	button.accessibility_name = title
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.pressed.connect(func():
		_flash[key] = _now + 0.13
		action.call()
	)
	add_child(button)
	_cards[key] = button


func open_shop() -> void:
	if get_tree().paused:
		return
	var shop := preload("res://scripts/ui/trade_panel.gd").new()
	shop.bag = player.get_parent().bag
	_open_modal(shop)


func _item_pressed(title: String) -> void:
	if _item_cd > 0.0:
		return
	_item_cd = 1.0
	if title == "회복":
		add_log("[아이템] " + player.get_parent().bag.drink(player.combat), GOLD)
		return
	add_log("[아이템] %s · 사용 준비 중" % title, GOLD)


func _on_slot_card_pressed(slot_idx: int) -> void:
	if _bogu_bar_open:
		if player != null and player.has_method("set_bogu"):
			player.set_bogu(slot_idx, true)
		_bogu_bar_open = false
	else:
		if slot_idx >= 0 and slot_idx < Moves.SKILLS.size():
			player.combat.press_skill(Moves.SKILLS[slot_idx].skill)


func _on_ult_pressed() -> void:
	if player != null and player.has_method("trigger_ultimate"):
		player.trigger_ultimate()


func _toggle_bogu_bar() -> void:
	_bogu_bar_open = not _bogu_bar_open


func _layout_cards(s: Vector2) -> void:
	var center := Vector2(159, s.y - (298 if _touch else 108))
	for item in ITEMS:
		var button: Button = _cards[item.label]
		button.size = Vector2(68, 86)
		button.pivot_offset = Vector2(34, 35)
		button.position = center + item.offset - button.pivot_offset
		button.rotation_degrees = item.angle
	var y := s.y - (103 if _touch else 153)
	# 왼쪽: 크고 화려한 궁극기(F) 칸 + 보구 교체(Tab) 버튼 / 오른쪽으로 민 퀵 스킬(또는 보구) 5칸
	var group_cx := s.x * 0.5 + 70.0
	var ult_btn: Button = _cards["ult"]
	ult_btn.visible = player.combat.SKILLS_ENABLED
	ult_btn.size = Vector2(86, 98)
	ult_btn.pivot_offset = Vector2(43, 40)
	ult_btn.position = Vector2(group_cx - 292.0, y + 30) - ult_btn.pivot_offset
	ult_btn.rotation_degrees = -3

	var swap_btn: Button = _cards["bogu_swap"]
	swap_btn.visible = player.combat.SKILLS_ENABLED
	swap_btn.size = Vector2(54, 68)
	swap_btn.pivot_offset = Vector2(27, 34)
	swap_btn.position = Vector2(group_cx - 218.0, y + 36) - swap_btn.pivot_offset
	swap_btn.rotation_degrees = -3

	for i in Moves.SKILLS.size():
		var key: String = Moves.SKILLS[i].skill
		var button: Button = _cards[key]
		button.visible = player.combat.SKILLS_ENABLED
		button.size = Vector2(76, 94)
		button.pivot_offset = Vector2(38, 36)
		button.position = Vector2(group_cx + (i - (Moves.SKILLS.size() - 1) * 0.5) * 79, y + 33) - button.pivot_offset
		button.rotation_degrees = -3


func _card_center(key: String) -> Vector2:
	var button: Button = _cards[key]
	var down := button.button_pressed or _fingers.values().has(button) or _now < float(_flash.get(key, 0))
	return button.position + button.pivot_offset + (Vector2(2, 4) if down else Vector2.ZERO)


## 조이스틱과 동시에 눌러도 카드에 닿은 손가락은 카메라나 핀치에 넘기지 않는다.
func handle_card_touch(event: InputEvent) -> bool:
	if event is InputEventScreenDrag:
		return _fingers.has(event.index)
	if not event is InputEventScreenTouch:
		return false
	var button: Button = _fingers.get(event.index)
	if not event.pressed:
		_fingers.erase(event.index)
		if button and not event.canceled and _inside_card(button, event.position):
			button.pressed.emit()
		return button != null
	for card in _cards.values():
		if card.visible and _inside_card(card, event.position):
			_fingers[event.index] = card
			return true
	return false


func _inside_card(button: Button, point: Vector2) -> bool:
	var local := button.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, button.size).has_point(local)


func _ready() -> void:
	add_to_group("trade_hud")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = Toon.BODY
	var c: Node = player.combat
	c.hp_changed.connect(func(hp: float, mx: float): _hp = hp / mx)
	c.hurt.connect(func(strong: bool): _hurt = 1.0 if strong else 0.6)
	c.log_line.connect(add_log)
	_make_minimap()
	_make_buttons()
	for item in ITEMS:
		_make_card(item.label, item.label, _item_pressed.bind(item.label))
	_make_card("ult", "궁극기", _on_ult_pressed)
	_make_card("bogu_swap", "보구 교체", _toggle_bogu_bar)
	for i in Moves.SKILLS.size():
		var sk: Dictionary = Moves.SKILLS[i]
		_make_card(sk.skill, SKILL_NAME[sk.skill], _on_slot_card_pressed.bind(i))
	_goblin_btn = Button.new()
	_goblin_btn.text = "고블린 소환 (G)"
	_goblin_btn.focus_mode = Control.FOCUS_NONE
	Toon.button(_goblin_btn, GOLD, 16)
	_goblin_btn.pressed.connect(func(): player.spawn_goblin())
	add_child(_goblin_btn)
	_goblin_btn.position = Vector2(22, 240)
	var guide := Button.new()
	guide.text = "전투 안내"
	Toon.button(guide, Toon.BLUE, 16)
	guide.position = Vector2(164, 240)
	guide.pressed.connect(_open_guide)
	add_child(guide)
	var sling_btn := Button.new()
	sling_btn.text = "새총 고블린 (H)"
	sling_btn.focus_mode = Control.FOCUS_NONE
	Toon.button(sling_btn, GOLD, 16)
	sling_btn.pressed.connect(func(): player.spawn_goblin("slinger"))
	add_child(sling_btn)
	sling_btn.position = Vector2(258, 240)
	var ogre_btn := Button.new()
	ogre_btn.text = "보스 오우거 (B)"
	ogre_btn.focus_mode = Control.FOCUS_NONE
	Toon.button(ogre_btn, Toon.RED, 16)
	ogre_btn.pressed.connect(func(): player.spawn_goblin("ogre"))
	add_child(ogre_btn)
	ogre_btn.position = Vector2(392, 240)
	_menu_btn = Button.new()
	_menu_btn.text = "메뉴"
	_menu_btn.focus_mode = Control.FOCUS_NONE
	Toon.button(_menu_btn, Toon.GOLD, 16)
	_menu_btn.pressed.connect(toggle_game_menu)
	add_child(_menu_btn)
	_menu_btn.position = Vector2(548, 240)
	_top = Control.new()
	_top.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_top.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.draw.connect(_draw_all)
	add_child(_top)
	# 메뉴/스킬/가방은 최상위 CanvasLayer(20)에 올려 월드 안내문·미니맵이 겹치지 않게 한다.
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 20
	add_child(_overlay_layer)
	_menu_ui = GameMenuUi.new()
	_menu_ui.player = player
	_menu_ui.open_skill_tree_requested.connect(open_skill_tree)
	_menu_ui.open_inventory_requested.connect(open_inventory)
	_menu_ui.closed.connect(_on_overlay_closed)
	_overlay_layer.add_child(_menu_ui)
	_skill_ui = SkillTreeUi.new()
	_skill_ui.player = player
	_skill_ui.switch_to_inventory.connect(open_inventory)
	_skill_ui.closed.connect(_on_overlay_closed)
	_overlay_layer.add_child(_skill_ui)
	_inv_ui = InventoryUi.new()
	_inv_ui.player = player
	_inv_ui.switch_to_skill_tree.connect(open_skill_tree)
	_inv_ui.closed.connect(_on_overlay_closed)
	_overlay_layer.add_child(_inv_ui)
	# 원래 오른쪽 위 글자 업데이트 버튼은 둥근 버튼으로 대신하고, 받는 중 막대·상태 글만 미니맵 아래에 남김
	var ub := player.get_parent().get_node_or_null("UpdateLayer/UpdateButton")
	if ub:
		ub.add_to_group("battle_overlay")
		var b := ub.get_node_or_null("Button")
		if b:
			b.visible = false
		ub.offset_top = 240.0
		ub.offset_bottom = 280.0
	add_log("[안내] G 키 또는 소환 버튼으로 고블린을 부를 수 있다", Color(0.8, 0.85, 0.95))
	add_log("[안내] B 키 또는 보스 버튼으로 오우거을 부를 수 있다", Color(0.8, 0.85, 0.95))


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_fingers.clear()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_1:
		get_viewport().set_input_as_handled()
		_cards["회복"].pressed.emit()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		get_viewport().set_input_as_handled()
		_open_map()


func _open_map() -> void:
	if get_tree().paused:
		return
	var field = player.get_parent()
	var map := preload("res://scripts/ui/world_map.gd").new()
	map.atlas = field.meadow.atlas
	map.atlas.relief(field.terrain)
	map.player_pos = Vector2(player.global_position.x,player.global_position.z)
	_open_modal(map)


func _open_guide() -> void:
	var guide := preload("res://scripts/ui/trial_guide.gd").new()
	guide.player = player
	_open_modal(guide)


func _open_modal(guide: Control) -> void:
	if get_tree().paused:
		guide.free()
		return
	if player.combat.attack_held:
		player.release_attack()
	player.press_guard(false)
	_fingers.clear()
	var hidden: Array[CanvasItem] = []
	for element in get_children() + get_tree().get_nodes_in_group("battle_overlay"):
		if element is CanvasItem and element.visible:
			hidden.append(element)
			element.hide()
	guide.tree_exiting.connect(func():
		for element in hidden:
			if is_instance_valid(element):
				element.show()
	)
	add_child(guide)


func tex(name_: String) -> Texture2D:
	if not _tex.has(name_):
		_tex[name_] = load(UI + name_ + ".png")
	return _tex[name_]


func add_log(text: String, color := Color.WHITE) -> void:
	_log.append([text, color, _now])
	while _log.size() > LOG_LINES:
		_log.pop_front()


# ================================================================ 만들기
## 미니맵: 위에서 내려다본 작은 화면 (0.5초마다 한 번 다시 찍음)
func _make_minimap() -> void:
	_map_vp = SubViewport.new()
	_map_vp.size = Vector2i(160, 160)
	_map_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_map_vp)
	_map_cam = Camera3D.new()
	# 지도는 0.5초 간격으로 위치를 즉시 갱신하므로 물리 보간을 사용하지 않는다.
	_map_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_map_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_map_cam.size = MAP_RANGE * 2.0
	_map_cam.near = 1.0
	_map_cam.far = 200.0
	_map_vp.add_child(_map_cam)
	var atlas := AtlasTexture.new()
	atlas.atlas = preload("res://assets/ui/toon/hud_minimap_ring_empty.png")
	atlas.region = Rect2(15, 15, 400, 400)
	_ring.texture = atlas
	_ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ring.mouse_filter = MOUSE_FILTER_IGNORE
	_ring.size = Vector2.ONE * 184
	add_child(_ring)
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
		var art: String = "compass_map" if n == "map" else n     # 지도 = 나침반 버튼
		b.texture_normal = tex("btn_%s_normal" % art)
		b.texture_pressed = tex("btn_%s_pressed" % art)
		b.texture_disabled = tex("btn_%s_disabled" % art)
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.size = Vector2(44, 44)
		b.focus_mode = Control.FOCUS_NONE
		add_child(b)
		_btns[n] = b
	_btns.update.pressed.connect(func(): Updater.start())
	_btns.plus.pressed.connect(func(): player.zoom_camera(0.85))
	_btns.minus.pressed.connect(func(): player.zoom_camera(1.0 / 0.85))
	_btns.menu.pressed.connect(func(): get_tree().call_group("performance_overlay","toggle_stats"))
	_btns.map.pressed.connect(_open_map)
	_btns.menu.tooltip_text = "성능 표시 및 기록"
	_btns.map.tooltip_text = "세계 지도 (M)"


func is_menu_open() -> bool:
	return (_menu_ui != null and _menu_ui.visible) or (_skill_ui != null and _skill_ui.visible) or (_inv_ui != null and _inv_ui.visible)


func _on_overlay_closed() -> void:
	if not is_menu_open():
		_set_hud_visible(true)


func _set_hud_visible(show_hud: bool) -> void:
	for ch in get_children():
		if ch is CanvasItem:
			ch.visible = show_hud


func _hide_all_overlays() -> void:
	if _menu_ui:
		_menu_ui.visible = false
	if _skill_ui:
		_skill_ui.visible = false
	if _inv_ui:
		_inv_ui.visible = false


func open_game_menu() -> void:
	_hide_all_overlays()
	if player and player.combat and player.combat.attack_held:
		player.release_attack()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_hud_visible(false)
	_menu_ui.open_panel()


func open_skill_tree() -> void:
	_hide_all_overlays()
	if player and player.combat and player.combat.attack_held:
		player.release_attack()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_hud_visible(false)
	_skill_ui.open_panel()


func open_inventory() -> void:
	_hide_all_overlays()
	if player and player.combat and player.combat.attack_held:
		player.release_attack()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_hud_visible(false)
	_inv_ui.open_panel()


func close_menus() -> void:
	if _menu_ui and _menu_ui.visible:
		_menu_ui.close_panel()
	if _skill_ui and _skill_ui.visible:
		_skill_ui.close_panel()
	if _inv_ui and _inv_ui.visible:
		_inv_ui.close_panel()
	_set_hud_visible(true)


func toggle_game_menu() -> void:
	if _menu_ui and _menu_ui.visible:
		close_menus()
	else:
		open_game_menu()


func toggle_skill_tree() -> void:
	if _skill_ui and _skill_ui.visible:
		close_menus()
	else:
		open_skill_tree()


func toggle_inventory() -> void:
	if _inv_ui and _inv_ui.visible:
		close_menus()
	else:
		open_inventory()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if get_tree().paused:
		return
	var code: Key = event.physical_keycode
	if event.is_action_pressed(&"ui_cancel") and is_menu_open():
		close_menus()
		get_viewport().set_input_as_handled()
		return
	if code == KEY_U:
		toggle_skill_tree()
		get_viewport().set_input_as_handled()
		return
	if code == KEY_I:
		toggle_inventory()
		get_viewport().set_input_as_handled()
		return
	if is_menu_open():
		return
	# PC 전투 단축키 (docs/design/09_조작.md 9.1·9.3·9.5)
	if code == KEY_TAB:
		_flash["bogu_swap"] = _now + 0.14
		_toggle_bogu_bar()
		get_viewport().set_input_as_handled()
	elif code == KEY_F:
		_flash["ult"] = _now + 0.14
		_on_ult_pressed()
		get_viewport().set_input_as_handled()
	elif code >= KEY_1 and code <= KEY_5:
		var idx := int(code - KEY_1)
		if idx < Moves.SKILLS.size():
			_flash[Moves.SKILLS[idx].skill] = _now + 0.14
		_on_slot_card_pressed(idx)
		get_viewport().set_input_as_handled()
	elif code == KEY_Z:
		_flash[ITEMS[0].label] = _now + 0.14
		_item_pressed(ITEMS[0].label)
		get_viewport().set_input_as_handled()
	elif code == KEY_X:
		_flash[ITEMS[1].label] = _now + 0.14
		_item_pressed(ITEMS[1].label)
		get_viewport().set_input_as_handled()
	elif code == KEY_C:
		_flash[ITEMS[2].label] = _now + 0.14
		_item_pressed(ITEMS[2].label)
		get_viewport().set_input_as_handled()
	elif code == KEY_M:
		_open_map()
		get_viewport().set_input_as_handled()


func _layout(s: Vector2) -> void:
	var mx := s.x - 12.0 - MAP_SIZE
	var ir := MAP_SIZE * 0.5 * MAP_INNER + 2.0
	_ring.position = Vector2(mx + 7, 17)
	_map_rect.position = Vector2(mx, 10) + Vector2(MAP_SIZE, MAP_SIZE) * 0.5 - Vector2(ir, ir)
	_map_rect.size = Vector2(ir, ir) * 2.0
	var bx := mx - 8.0
	_btns.update.position = Vector2(bx - 3 * 50, 10)
	_btns.menu.position = Vector2(bx - 2 * 50, 10)
	_btns.plus.position = Vector2(bx - 50, 10)
	_btns.minus.position = Vector2(bx - 50, 60)
	_btns.map.position = Vector2(bx - 54, 108)
	_btns.map.size = Vector2(52, 52)
	_btns.update.disabled = not Updater.can_press()
	_btns.update.modulate = Color(1.0, 0.92, 0.6) if Updater.has_update() else Color.WHITE


# ================================================================ 매 프레임
func _process(delta: float) -> void:
	_now += delta
	_hurt = maxf(0.0, _hurt - delta * 2.5)
	_item_cd = maxf(0.0, _item_cd - delta)
	_hp_shown = lerpf(_hp_shown, _hp, 1.0 - exp(-4.0 * delta))
	var safe := Toon.safe_rect(get_viewport())
	position = safe.position
	size = safe.size
	_layout(size)
	_layout_cards(size)
	_map_t -= delta
	if _map_t <= 0.0 and _map_cam:
		_map_t = 0.5
		var p: Vector3 = player.global_position
		_map_cam.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN, Vector3.FORWARD), p + Vector3.UP * 80.0)
		_map_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_top.queue_redraw()


func _draw_all() -> void:
	var s := size
	_draw_player_frame()
	_draw_quest()
	_draw_log()
	_draw_minimap(s)
	_draw_overheads()
	_draw_boss_bar(s)
	_draw_skills()
	_draw_items()
	_draw_mode(s)
	_draw_hurt(s)


## PC 오른쪽 아래: 지금 조작 모드와 바꾸는 키
func _draw_mode(s: Vector2) -> void:
	if DisplayServer.is_touchscreen_available() or OS.get_environment("BS_TOUCH") != "":
		return
	var t := "키보드 모드 · J 공격 · K 방어 · Shift 대시 · 1~5 스킬 · F 궁극기 · Tab 보구교체 · Z/X/C 아이템" if player.keyboard_mode \
		else "1~5 스킬 · F 궁극기 · Tab 보구교체 · Z/X/C 아이템 · Shift 대시 · Space 방어"
	_text(Vector2(s.x - 660, s.y - 16), t, 11, Color(0.92, 0.92, 0.96, 0.88), 3, HORIZONTAL_ALIGNMENT_RIGHT, 646)


func _text(p: Vector2, t: String, size: int, col := Color.WHITE, outline := 4, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var face := Toon.DISPLAY if size >= 16 else _font
	var stroke := maxi(outline, roundi(size * 0.32)) if outline > 0 else 0
	Toon.lettering(_top, face, p, t, size, col, stroke, align, width)


func _draw_player_frame() -> void:
	var c: Node = player.combat
	# 새 원화의 게이지 부분만 사용해 시안의 사선 액자와 겹친다.
	_top.draw_texture_rect_region(preload("res://assets/ui/toon/hud_player_frame_empty.png"),
		Rect2(131, 14, 347, 134), Rect2(260, 0, 734, 283))
	var frame := PackedVector2Array([Vector2(17, 41), Vector2(134, 25), Vector2(124, 126), Vector2(29, 140)])
	_top.draw_colored_polygon(frame, Color("#256088"))
	frame.append(frame[0])
	_top.draw_polyline(frame, Toon.INK, 10, true)
	_top.draw_polyline(frame, Toon.PAPER, 5, true)
	var face := PackedVector2Array([Vector2(28, 7), Vector2(129, 7), Vector2(119, 122), Vector2(34, 134)])
	var uv := PackedVector2Array()
	for point in face:
		uv.append((point - Vector2(12, 8)) / Vector2(130, 211))
	_top.draw_colored_polygon(face, Color.WHITE, uv, Toon.HERO)
	_top.draw_set_transform(Vector2(143, 55), deg_to_rad(-2))
	Toon.lettering(_top, _name_font, Vector2.ZERO, HERO_NAME, 26, Color.WHITE, 6)
	Toon.lettering(_top, Toon.BODY, Vector2(73, 0), HERO_TITLE, 14, Color("#ffdb8b"), 4)
	_top.draw_set_transform(Vector2.ZERO)

	_draw_hp_bar()
	# SP는 현재 전투 시스템에 없으므로 원본의 빈 게이지만 그린다.
	_top.draw_colored_polygon(PackedVector2Array([
		Vector2(130, 101), Vector2(381, 96), Vector2(374, 109), Vector2(130, 114)
	]), Color("#393833"))
	_draw_stat(Vector2(142, 85), "HP", "%d / %d" % [int(c.hp), int(c.MAX_HP)], GOLD)
	_draw_stat(Vector2(396, 110), "SP", "0", Color("#56d3ef"))
	_draw_level_badge(Vector2(112, 117))


func _draw_stat(at: Vector2, key: String, value: String, tint: Color) -> void:
	var tilt := deg_to_rad(-1.3)
	_top.draw_set_transform(at, tilt)
	var width := Toon.BODY.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	Toon.lettering(_top, Toon.BODY, Vector2.ZERO, key, 21, tint, 5)
	var start := at + Vector2(width + 4, 0).rotated(tilt)
	_top.draw_set_transform(start, tilt, Vector2(0.9, 1))
	Toon.lettering(_top, _value_font, Vector2.ZERO, value, 22, Color.WHITE, 5)
	_top.draw_set_transform(Vector2.ZERO)


func _draw_hp_bar() -> void:
	_hp_layer(1.0, Color("#393833"))
	if _hp_shown > _hp:
		_hp_layer(_hp_shown, Color("#ffa589"))
	_hp_layer(_hp, Color("#d91e34"), true)


func _hp_layer(ratio: float, color: Color, highlight := false) -> void:
	if ratio <= 0.0:
		return
	var left := Vector2(132, 67)
	var tip := left.lerp(Vector2(451, 59), minf(ratio, 1.0))
	var foot := tip + Vector2(-minf(12.0, (tip.x - left.x) * 0.9), 24)
	var bottom := left + Vector2(0, 24)
	_top.draw_colored_polygon(PackedVector2Array([left, tip, foot, bottom]), color)
	if not highlight:
		return
	var mid := tip.lerp(foot, 0.5)
	_top.draw_colored_polygon(PackedVector2Array([left, tip, mid, left.lerp(bottom, 0.5)]), Toon.RED)
	for row in 4:
		var edge := tip.lerp(foot, (row + 0.5) / 4.0)
		for col in 11:
			var point := edge - Vector2(5 + col * 6 + (row % 2) * 3, 0)
			if point.x < left.x + 2:
				break
			_top.draw_circle(point, 1.5 - col * 0.09, Color(0.25, 0, 0, 0.25))
	_top.draw_line(tip, foot, Color("#ff9f96"), 2, true)


func _star(center: Vector2, tips: int, outer: float, inner: float, stroke: float) -> void:
	var star := PackedVector2Array()
	for i in tips * 2:
		star.append(center + Vector2.UP.rotated(i * PI / tips) * (outer if i % 2 == 0 else inner))
	_top.draw_colored_polygon(star, Color("#ef9e29"))
	var inset := star.duplicate()
	for i in inset.size():
		inset[i] = center.lerp(star[i], 0.8)
	_top.draw_colored_polygon(inset, GOLD)
	star.append(star[0])
	_top.draw_polyline(star, Toon.INK, stroke, true)


func _draw_level_badge(center: Vector2) -> void:
	_star(center, 8, 26, 18, 3)
	_text(center + Vector2(-15, -3), "Lv", 12, Toon.INK, 0, HORIZONTAL_ALIGNMENT_CENTER, 30)
	_text(center + Vector2(-15, 13), "1", 18, Toon.INK, 0, HORIZONTAL_ALIGNMENT_CENTER, 30)


func _draw_quest() -> void:
	_top.draw_texture_rect(preload("res://assets/ui/toon/hud_quest_banner_empty.png"), Rect2(7, 149, 286, 85), false)
	var tab := PackedVector2Array([Vector2(14, 162), Vector2(181, 157), Vector2(173, 186), Vector2(18, 190)])
	_top.draw_colored_polygon(tab, Color("#233952"))
	tab.append(tab[0])
	_top.draw_polyline(tab, Toon.INK, 3, true)
	_star(Vector2(34, 175), 5, 12, 6.5, 2)
	Toon.lettering(_top, Toon.BODY, Vector2(52, 180), "시험 전투", 17, Color("#ffdb8b"), 5)
	Toon.lettering(_top, Toon.BODY, Vector2(35, 213), "고블린을 물리쳐라  %d 처치" % int(player.combat.kills),
		18, Toon.INK, 0, HORIZONTAL_ALIGNMENT_LEFT, 238)


## 전투 기록 창 (오래된 줄은 흐려지다 사라짐)
func _draw_log() -> void:
	var live: Array = []
	for l in _log:
		if _now - float(l[2]) < LOG_LIFE:
			live.append(l)
	if live.is_empty():
		return
	var lh := 20.0
	var r := Rect2(16, 283, 340, live.size() * lh + 12)
	Toon.plate(_top, r, Color(0.067, 0.067, 0.067, 0.78), 0)
	for i in live.size():
		var l: Array = live[i]
		var age := _now - float(l[2])
		var col: Color = l[1]
		col.a = clampf((LOG_LIFE - age) / 1.5, 0.0, 1.0)
		var line: String = l[0]
		var at := r.position + Vector2(10, 21 + i * lh)
		if line.begins_with("[") and line.contains("]"):
			var tag := line.left(line.find("]") + 1)
			var tint: Color = {"[전투]": Toon.RED, "[획득]": Toon.BLUE}.get(tag, GOLD)
			_text(at, tag, 13, Color(tint, col.a), 3)
			at.x += _font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			line = line.trim_prefix(tag)
		_text(at, line, 13, col, 3, HORIZONTAL_ALIGNMENT_LEFT, r.end.x - at.x - 9)


## 미니맵 테두리·주인공 화살표·적 점·북쪽·지역 이름
func _draw_minimap(s: Vector2) -> void:
	var o := Vector2(s.x - 12.0 - MAP_SIZE, 10)
	var center := o + Vector2(MAP_SIZE, MAP_SIZE) * 0.5
	var rad := MAP_SIZE * 0.5 * MAP_INNER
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
	var n := center - Vector2(0, rad + 5)
	Toon.plate(_top, Rect2(o.x + 22, o.y + MAP_SIZE + 3, 154, 26), Toon.BLUE)
	_top.draw_circle(n, 9, Color(0.06, 0.08, 0.16))
	_top.draw_arc(n, 9, 0, TAU, 20, GOLD, 1.5)
	_text(n + Vector2(-9, 5), "N", 11, Color.WHITE, 0, HORIZONTAL_ALIGNMENT_CENTER, 18)
	var area := AREA_NAME
	if maxf(absf(p.x),absf(p.z)) > 400:
		if absf(p.x)>absf(p.z):
			area = "동부 초원" if p.x>0 else "서부 구릉"
		else:
			area = "남부 평야" if p.z>0 else "북부 삼림"
	_text(Vector2(o.x + 22, o.y + MAP_SIZE + 21), "%s · %d, %d" % [area, int(p.x), int(p.z)], 12, Color.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER, 154)
	_text(Vector2(_btns.update.position.x - 6, 73), "업데이트 · 메뉴", 12, Color(0.9, 0.9, 0.95), 3, HORIZONTAL_ALIGNMENT_CENTER, 106)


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
			var sp := cam.unproject_position(head) - position
			var sz := 30.0
			var x0 := sp.x - (icons.size() * (sz + 4) - 4) * 0.5
			for i in icons.size():
				_top.draw_texture_rect(tex(icons[i]), Rect2(x0 + i * (sz + 4), sp.y - sz, sz, sz), false)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.has_method("alive") or not e.alive():
			continue
		if e.global_position.distance_to(player.global_position) > 22.0 or e.get("is_boss"):
			continue      # 보스는 화면 위 큰 HP 막대로 (_draw_boss_bar)
		var top: Vector3 = e.global_position + Vector3.UP * (float(e.get("hurt_height")) + 0.55 if e.get("hurt_height") != null else 1.6)
		if cam.is_position_behind(top):
			continue
		var p := cam.unproject_position(top) - position
		var w := 84.0
		var nm := "Lv%d %s" % [int(e.get("level")) if e.get("level") != null else 1, str(e.get("display_name")) if e.get("display_name") != null else "적"]
		_text(p + Vector2(-w * 0.5 - 20, -8), nm, 11, Color(1.0, 0.9, 0.6), 3, HORIZONTAL_ALIGNMENT_CENTER, w + 40)
		var br := Rect2(p + Vector2(-w * 0.5, -2), Vector2(w, 6))
		_top.draw_rect(br.grow(1.5), Color(0.05, 0.05, 0.08, 0.85))
		br.size.x *= clampf(float(e.hp) / float(e.MAX_HP), 0.0, 1.0)
		_top.draw_rect(br, Toon.RED)
		var cc: Dictionary = e._cc
		if not cc.is_empty() and cc.has("t"):
			var ip := br.position + Vector2(-26, -4)
			_top.draw_texture_rect(tex("icon_status_debuff_stun"), Rect2(ip, Vector2(20, 20)), false)
			_text(ip + Vector2(23, 15), "%.1f" % maxf(float(cc.t), 0.0), 11, Color.WHITE, 3)


## 화면 위 가운데: 보스 이름 + 큰 HP 막대 (보스가 30m 안에 있을 때)
func _draw_boss_bar(s: Vector2) -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.get("is_boss") or not e.has_method("alive") or not e.alive():
			continue
		if e.global_position.distance_to(player.global_position) > 30.0:
			continue
		var w := minf(520.0, s.x * 0.42)
		var r := Rect2(Vector2((s.x - w) * 0.5, 44), Vector2(w, 16))
		_text(Vector2(r.position.x, 36), "Lv%d %s" % [int(e.level), str(e.display_name)], 18, Color(1.0, 0.88, 0.6), 5, HORIZONTAL_ALIGNMENT_CENTER, w)
		_top.draw_rect(r.grow(3.0), Toon.INK)
		_top.draw_rect(r, Color(0.16, 0.06, 0.06))
		var k := clampf(float(e.hp) / float(e.max_hp), 0.0, 1.0)
		_top.draw_rect(Rect2(r.position, Vector2(w * k, r.size.y)), Toon.RED)
		_top.draw_rect(Rect2(r.position, Vector2(w * k, r.size.y * 0.35)), Color(1, 1, 1, 0.18))
		for q in [0.5]:     # 절반 = 분노 시작
			var x: float = r.position.x + w * float(q)
			_top.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0, 0, 0, 0.6), 2.0)
		_text(Vector2(r.position.x, r.end.y + 15), "%d / %d" % [int(e.hp), int(e.max_hp)], 11, Color.WHITE, 3, HORIZONTAL_ALIGNMENT_CENTER, w)
		return


## 가운데 아래: 보구 궁극기(F) + 보구 교체(Tab) + 퀵 스킬 1~5 (Tab 시 보구 5칸)
func _draw_skills() -> void:
	if not player.combat.SKILLS_ENABLED:
		return
	# 1) 궁극기 칸 (크고 화려한 금빛 테두리)
	var b_idx := int(player.get("bogu_index")) if player.get("bogu_index") != null else 0
	var bogu := BoguData.get_bogu(b_idx)
	var ult_cds: Array = player.get("bogu_ult_cds") if player.get("bogu_ult_cds") != null else [0.0, 0.0, 0.0, 0.0, 0.0]
	var ult_left := float(ult_cds[b_idx])
	var ult_cd_ratio := clampf(ult_left / maxf(float(bogu.cd), 0.01), 0.0, 1.0)
	var uc := _card_center("ult")
	_top.draw_set_transform(uc, _cards["ult"].rotation)
	var ur := Rect2(-38, -38, 76, 76)
	_top.draw_circle(Vector2(3, 4), 42.0, Toon.INK)
	_top.draw_circle(Vector2.ZERO, 42.0, GOLD if ult_left <= 0.0 else Color(0.45, 0.42, 0.35))
	_top.draw_arc(Vector2.ZERO, 42.0, 0.0, TAU, 32, Toon.INK, 4.0, true)
	_top.draw_circle(Vector2.ZERO, 35.0, bogu.color.darkened(0.35))
	var ult_icon := ComicStyle.hud_tex(bogu.icon)
	if ult_icon:
		_top.draw_texture_rect(ult_icon, Rect2(-26, -26, 52, 52), false, Color.WHITE if ult_left <= 0.0 else Color(0.55, 0.55, 0.62))
	if ult_cd_ratio > 0.0:
		_top.draw_circle(Vector2.ZERO, 35.0, Color(0.02, 0.0, 0.08, 0.52))
		var ut := "%d" % int(ceil(ult_left)) if ult_left >= 1.0 else "%.1f" % ult_left
		_text(Vector2(-34, 12), ut, 27, Color.WHITE, 8, HORIZONTAL_ALIGNMENT_CENTER, 68)
	Toon.plate(_top, Rect2(-40, 32, 80, 25), GOLD, 4)
	_text(Vector2(-40, 50), bogu.short, 13, Toon.INK, 0, HORIZONTAL_ALIGNMENT_CENTER, 80)
	_top.draw_set_transform(Vector2.ZERO)
	if not _touch:
		_text(uc + Vector2(-34, -26), "F", 15, GOLD, 5)

	# 2) 보구 교체 버튼 (Tab)
	var sc := _card_center("bogu_swap")
	var swap_cd := float(player.get("bogu_swap_cd")) if player.get("bogu_swap_cd") != null else 0.0
	_top.draw_set_transform(sc, _cards["bogu_swap"].rotation)
	var swap_col := GOLD if _bogu_bar_open else (Color(0.32, 0.38, 0.48) if swap_cd > 0.0 else Toon.BLUE)
	Toon.plate(_top, Rect2(-24, -26, 48, 52), swap_col, 4)
	if swap_cd > 0.0:
		_text(Vector2(-24, 8), "%.1f" % swap_cd, 15, Color.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER, 48)
	else:
		_text(Vector2(-24, 6), "보구", 14, Toon.INK if _bogu_bar_open else Color.WHITE, 0 if _bogu_bar_open else 4, HORIZONTAL_ALIGNMENT_CENTER, 48)
	_top.draw_set_transform(Vector2.ZERO)
	if not _touch:
		_text(sc + Vector2(-20, 38), "Tab", 11, GOLD if _bogu_bar_open else Color.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER, 40)

	# 3) 5칸: 평소 = 퀵 스킬 1~5 / Tab 누름 = 보구 1~5
	var cell := 66.0
	for i in Moves.SKILLS.size():
		var sk: Dictionary = Moves.SKILLS[i]
		var center := _card_center(sk.skill)
		_top.draw_set_transform(center, _cards[sk.skill].rotation)
		var r := Rect2(-cell * 0.5, -cell * 0.5, cell, cell)
		if _bogu_bar_open:
			var bb := BoguData.get_bogu(i)
			var is_eq := i == b_idx
			var b_cd := float(ult_cds[i])
			_top.draw_circle(Vector2(2, 3), 34.0, Toon.INK)
			_top.draw_circle(Vector2.ZERO, 34.0, GOLD if is_eq else bb.color)
			_top.draw_arc(Vector2.ZERO, 34.0, 0.0, TAU, 28, Toon.INK, 4.0, true)
			var bic := ComicStyle.hud_tex(bb.icon)
			if bic:
				_top.draw_texture_rect(bic, Rect2(-22, -22, 44, 44), false, Color.WHITE if b_cd <= 0.0 else Color(0.6, 0.6, 0.68))
			Toon.plate(_top, Rect2(r.position + Vector2(-3, cell - 4), Vector2(cell, 25)), GOLD if is_eq else bb.color, 4)
			if b_cd > 0.0:
				_text(r.position + Vector2(0, cell * 0.64), "%d" % int(ceil(b_cd)), 24, Color.WHITE, 7, HORIZONTAL_ALIGNMENT_CENTER, cell)
			_text(r.position + Vector2(-4, cell + 14), bb.short, 13, Toon.INK if is_eq else Color.WHITE, 0 if is_eq else 4, HORIZONTAL_ALIGNMENT_CENTER, cell + 2)
			_top.draw_set_transform(Vector2.ZERO)
			if not _touch:
				_text(center + Vector2(-23, -19), str(i + 1), 13, GOLD, 4)
			continue
		var cd: float = player.combat.cooldown_ratio(sk.skill)
		var accent := Toon.RED if i % 2 == 0 else Toon.BLUE
		var ir := r.grow(2)
		var tile := SKILL_ATLAS.get_size() / Vector2(3, 2)
		var source := Rect2(tile * SKILL_ICON[sk.skill], tile)
		_top.draw_texture_rect_region(SKILL_ATLAS, ir, source)
		Toon.plate(_top, Rect2(r.position + Vector2(-3, cell - 4), Vector2(cell, 25)), accent, 4)
		if cd > 0.0:
			# 남은 시간만큼 어둡게 (시계 방향으로 걷힘)
			var c := ir.get_center()
			var pts := PackedVector2Array([c])
			var seg := 28
			for j in seg + 1:
				var a := -PI * 0.5 + TAU * cd * float(j) / seg
				pts.append(c + Vector2(cos(a), sin(a)) * 32.0)
			_top.draw_circle(c, 32, Color(0.02, 0.0, 0.08, 0.4))
			_top.draw_colored_polygon(pts, Color(0.02, 0.0, 0.08, 0.5))
			var left: float = player.combat.cooldowns.get(sk.skill, 0.0)
			var t := "%d" % int(ceil(left)) if left >= 1.0 else "%.1f" % left
			_text(r.position + Vector2(0, cell * 0.66), t, 27, Color.WHITE, 8, HORIZONTAL_ALIGNMENT_CENTER, cell)
		_text(r.position + Vector2(-4, cell + 14), SKILL_NAME.get(sk.skill, ""), 14, Color.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER, cell + 2)
		_top.draw_set_transform(Vector2.ZERO)
		if not _touch:
			_draw_cmd(sk.cmd, center + Vector2(0, cell * 0.5 + 38), 0.5 if cd > 0.0 else 1.0)
			_text(center + Vector2(-23, -19), str(i + 1), 13, GOLD, 4)


## 왼쪽: 아이템 칸 (아직 아이템이 없어 잠긴 모습). PC 는 1~3 키
func _draw_items() -> void:
	var cell := ITEM_ART.get_size() / Vector2(3, 1)
	for i in ITEMS.size():
		var item: Dictionary = ITEMS[i]
		var origin := _card_center(item.label)
		var angle: float = _cards[item.label].rotation
		# 시안의 왼쪽으로 기운 두 변과 카드마다 다른 윗변 각도를 분리한다.
		var frame := Transform2D(angle, origin)
		frame.y -= frame.x * 0.13
		_top.draw_set_transform_matrix(frame)
		_top.draw_rect(Rect2(-31, -32, 69, 72), Color.BLACK, true, -1, true)
		_top.draw_rect(Rect2(-34, -35, 68, 70), Color.BLACK, true, -1, true)
		_top.draw_rect(Rect2(-32, -33, 64, 66), Toon.PAPER, true, -1, true)
		_top.draw_rect(Rect2(-28, -29, 56, 58), Color.BLACK, true, -1, true)
		_top.draw_rect(Rect2(-26, -27, 52, 54), item.color, true, -1, true)
		for row in 4:
			for col in 5 - row:
				_top.draw_circle(Vector2(23 - 5 * col, -24 + 5 * row), 1.2, Color(0, 0, 0, 0.24))
		if i < 2:
			_sparkle(Vector2(-20, -5))
			_sparkle(Vector2(17, -10))

		# 아이콘에는 프레임 전단을 적용하지 않아 병과 두루마리의 비율을 유지한다.
		_top.draw_set_transform(origin, angle)
		var source := Rect2(Vector2(i * cell.x, 0), cell)
		_top.draw_texture_rect_region(ITEM_ART, Rect2(-36, -35, 67, 67), source)
		_top.draw_set_transform_matrix(frame)
		_top.draw_rect(Rect2(11, 12, 24, 19), Color.BLACK, true, -1, true)
		Toon.lettering(_top, Toon.BODY, Vector2(11, 27), str(player.get_parent().bag.potions) if i == 0 else "0", 16, Color.WHITE, 0, HORIZONTAL_ALIGNMENT_CENTER, 24)
		if not _touch:
			_text(Vector2(-29, -15), str(item.key), 14, GOLD, 4)
		_top.draw_set_transform(origin, angle)
		_text(Vector2(-48, 47), item.label, 15, Color.WHITE, 5, HORIZONTAL_ALIGNMENT_CENTER, 88)
	_top.draw_set_transform(Vector2.ZERO)


func _sparkle(at: Vector2) -> void:
	_top.draw_colored_polygon(PackedVector2Array([
		at + Vector2(0, -4), at + Vector2(1, -1), at + Vector2(3, 0), at + Vector2(1, 1),
		at + Vector2(0, 4), at + Vector2(-1, 1), at + Vector2(-3, 0), at + Vector2(-1, -1)
	]), Color.WHITE)


func _draw_cmd(cmd: String, center: Vector2, alpha: float) -> void:
	var w := 13.0
	var x := center.x - w * (cmd.length() - 1) * 0.5
	_top.draw_rect(Rect2(center - Vector2(31, 10), Vector2(62, 20)), Toon.INK)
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
