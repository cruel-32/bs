extends Control
## 가방 · 보구 (인벤토리) UI (골격 버전 · 보구 기획 & 히어로툰 텍스트 스타일 반영)
## docs/design/03_시스템.md 3.5(보구 5벌·악세서리·보조장비) 및 09_조작.md 9.5(Z·X·C 아이템) 기준.

signal closed
signal switch_to_skill_tree

const Style := preload("res://scripts/ui/comic_ui_style.gd")
const BoguData := preload("res://scripts/ui/bogu_data.gd")

const WIN_W := 1160.0
const WIN_H := 648.0
const GRID_SLOTS := 20

## 탭 4종: 보구 / 소비 / 재료 / 기타
const TABS := [
	["bogu", "보구", "tab_red"],
	["consume", "소비", "tab_yellow"],
	["material", "재료", "tab_green"],
	["etc", "기타", "tab_purple"],
]

var player: Node = null
var _active_tab := "bogu"
var _selected_index := 0

var _win: Control
var _tab_btns := {}
var _grid: GridContainer
var _slot_btns: Array = []
var _equip_bogu_lbl: Label
var _equip_bogu_icon: TextureRect
var _stat_label: Label
var _gold_label: Label
var _count_label: Label
var _detail_icon: TextureRect
var _detail_name: Label
var _detail_grade: Label
var _detail_desc: Label
var _detail_hint: Label
var _btn_left: TextureButton
var _btn_right: TextureButton
var _help_box: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_refresh_all()


func open_panel() -> void:
	visible = true
	_refresh_all()


func close_panel() -> void:
	visible = false
	if _help_box:
		_help_box.visible = false
	closed.emit()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Style.DIM_BG
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_win = Control.new()
	_win.custom_minimum_size = Vector2(WIN_W, WIN_H)
	_win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_win)

	# 1) 상단 재화 필 (골드 / 루비)
	_gold_label = _make_currency_pill(Vector2(226, 24), "icon_coin_gold", "골드: 0 G")
	_make_currency_pill(Vector2(420, 24), "icon_gem_ruby", "루비: 0")

	var sk_btn := Style.make_comic_button("btn_comic_cream", "스킬 (U)", Vector2(104, 40), 16, Style.INK, 0)
	sk_btn.position = Vector2(910, 24)
	sk_btn.pressed.connect(func():
		close_panel()
		switch_to_skill_tree.emit()
	)
	_win.add_child(sk_btn)

	var close_btn := Style.make_icon_button("btn_close_comic", Vector2(48, 48), "닫기 (Esc)")
	close_btn.position = Vector2(1024, 18)
	close_btn.pressed.connect(close_panel)
	_win.add_child(close_btn)

	var help_btn := Style.make_icon_button("btn_help_comic", Vector2(48, 48), "가방 안내")
	help_btn.position = Vector2(1078, 18)
	help_btn.pressed.connect(func(): _help_box.visible = not _help_box.visible)
	_win.add_child(help_btn)

	# 2) 메인 크림 만화 패널
	var main_panel := Style.make_panel("panel_main_frame", 28)
	main_panel.position = Vector2(38, 114)
	main_panel.size = Vector2(1084, 512)
	_win.add_child(main_panel)

	# 3) 탭 4종 (보구 / 소비 / 재료 / 기타) + 인벤토리 카운터
	for i in TABS.size():
		var td: Array = TABS[i]
		var tb := Style.make_comic_button(td[2], td[1], Vector2(112, 46), 19, Style.WHITE, 6)
		tb.position = Vector2(428 + i * 116, 74)
		var key: String = td[0]
		tb.pressed.connect(func():
			_active_tab = key
			_selected_index = 0
			_refresh_all()
		)
		_win.add_child(tb)
		_tab_btns[key] = tb

	var cnt_pill := TextureRect.new()
	cnt_pill.texture = Style.tex("pill_stat_bar")
	cnt_pill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cnt_pill.position = Vector2(906, 80)
	cnt_pill.size = Vector2(202, 36)
	_win.add_child(cnt_pill)
	_count_label = Style.make_label("인벤토리: 5 / 80", 14, Style.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_count_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	cnt_pill.add_child(_count_label)

	# 4) 왼쪽 위 폭탄 말풍선 타이틀 배지
	var burst := TextureRect.new()
	burst.texture = Style.tex("badge_starburst")
	burst.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	burst.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	burst.position = Vector2(0, -10)
	burst.size = Vector2(236, 130)
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win.add_child(burst)

	var title := Style.make_display_label("가방", 40, Style.WHITE, 10, HORIZONTAL_ALIGNMENT_CENTER)
	title.position = Vector2(22, 16)
	title.size = Vector2(186, 52)
	title.rotation = deg_to_rad(-3.0)
	_win.add_child(title)

	var sub_en := Style.make_bangers_label("INVENTORY", 18, Style.GOLD, 5, HORIZONTAL_ALIGNMENT_CENTER)
	sub_en.position = Vector2(36, 66)
	sub_en.size = Vector2(154, 24)
	sub_en.rotation = deg_to_rad(-3.0)
	_win.add_child(sub_en)

	# 5) 3개 내부 영역
	_build_left_character_panel()
	_build_center_grid_panel()
	_build_right_detail_panel()

	# 6) 도움말 말풍선
	_help_box = Style.make_panel("panel_card_cream", 20)
	_help_box.position = Vector2(746, 76)
	_help_box.size = Vector2(366, 136)
	_help_box.visible = false
	var hl := Style.make_label(
		"• 보구 5벌과 소모품(Z·X·C)을 확인하는 가방 화면입니다.\n• 보구 탭에서 의상을 골라 바로 갈아입을 수 있습니다.\n• 전투 중 Tab 키로도 하단 보구 줄을 열어 교체합니다.",
		13, Style.INK, 0, HORIZONTAL_ALIGNMENT_LEFT, 5
	)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl.position = Vector2(22, 18)
	hl.size = Vector2(322, 100)
	_help_box.add_child(hl)
	_win.add_child(_help_box)


func _make_currency_pill(pos: Vector2, icon_name: String, text_: String) -> Label:
	var pill := TextureRect.new()
	pill.texture = Style.tex("pill_stat_bar")
	pill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pill.position = pos
	pill.size = Vector2(184, 38)
	_win.add_child(pill)

	var ic := TextureRect.new()
	ic.texture = Style.tex(icon_name)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.position = Vector2(14, 5)
	ic.size = Vector2(26, 26)
	pill.add_child(ic)

	var lbl := Style.make_label(text_, 14, Style.WHITE, 4, HORIZONTAL_ALIGNMENT_LEFT)
	lbl.position = Vector2(46, 0)
	lbl.size = Vector2(130, 36)
	pill.add_child(lbl)
	return lbl


func _build_left_character_panel() -> void:
	var box := Control.new()
	box.position = Vector2(60, 134)
	box.size = Vector2(356, 468)
	box.clip_contents = true
	_win.add_child(box)

	var bg := TextureRect.new()
	bg.texture = Style.tex("char_panel_bg")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	box.add_child(bg)

	var body := TextureRect.new()
	body.texture = Style.hud_tex("char_kimjinah_fullbody")
	body.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	body.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	body.position = Vector2(118, 6)
	body.size = Vector2(228, 404)
	box.add_child(body)

	var equip_defs := [
		["[보구 의상]", "오피스룩", "장착 중"],
		["[악세서리]", "미장착", "비어 있음"],
		["[보조장비]", "미장착", "비어 있음"],
	]
	for i in equip_defs.size():
		var ed: Array = equip_defs[i]
		var y := 10.0 + i * 126.0
		var head := Style.make_label(ed[0], 12, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
		head.position = Vector2(10, y)
		head.size = Vector2(104, 18)
		box.add_child(head)

		var slot := TextureButton.new()
		slot.texture_normal = Style.tex("slot_equip_frame")
		slot.ignore_texture_size = true
		slot.stretch_mode = TextureButton.STRETCH_SCALE
		slot.position = Vector2(22, y + 20)
		slot.size = Vector2(78, 78)
		slot.focus_mode = Control.FOCUS_NONE
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx := i
		var label_title: String = ed[0]
		slot.pressed.connect(func():
			if idx == 0:
				_active_tab = "bogu"
				_selected_index = int(player.get("bogu_index")) if player != null and player.get("bogu_index") != null else 0
				_refresh_all()
			else:
				_detail_icon.texture = null
				_detail_name.text = "%s 슬롯" % label_title
				_detail_grade.text = "[장비 · 준비 중]"
				_detail_desc.text = "악세서리(스킬 보조)와 보조장비(스탯 상승)는\n추후 장비 시스템과 함께 연결됩니다."
				_detail_hint.text = "보구는 상단 [보구] 탭이나 Tab 키로 교체합니다."
		)
		box.add_child(slot)

		if i == 0:
			_equip_bogu_icon = TextureRect.new()
			_equip_bogu_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_equip_bogu_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_equip_bogu_icon.position = Vector2(16, 10)
			_equip_bogu_icon.size = Vector2(46, 46)
			_equip_bogu_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(_equip_bogu_icon)

		var badge_bg := ColorRect.new()
		badge_bg.color = Color(0.08, 0.09, 0.11, 0.85)
		badge_bg.position = Vector2(8, 55)
		badge_bg.size = Vector2(62, 16)
		badge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(badge_bg)

		var badge := Style.make_label(ed[2], 10, Style.GOLD if i == 0 else Style.WHITE, 0, HORIZONTAL_ALIGNMENT_CENTER)
		badge.set_anchors_preset(Control.PRESET_FULL_RECT)
		badge_bg.add_child(badge)

		var sub := Style.make_label(ed[1], 12, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
		sub.position = Vector2(6, y + 100)
		sub.size = Vector2(112, 18)
		box.add_child(sub)
		if i == 0:
			_equip_bogu_lbl = sub

	# 하단 검정 스탯 바
	var bar := ColorRect.new()
	bar.color = Style.INK
	bar.position = Vector2(0, 392)
	bar.size = Vector2(356, 76)
	box.add_child(bar)

	var nm := Style.make_display_label("김진아  |  Lv.1 검은 비단의 구원자", 16, Style.GOLD, 0, HORIZONTAL_ALIGNMENT_LEFT)
	nm.position = Vector2(14, 6)
	nm.size = Vector2(328, 22)
	bar.add_child(nm)

	_stat_label = Style.make_label("체력: -  |  공격력: 30  |  방어력: 10\n착용 보구: 오피스룩 (F: 괴력의 미들킥)", 12, Style.WHITE, 0, HORIZONTAL_ALIGNMENT_LEFT, 4)
	_stat_label.position = Vector2(14, 30)
	_stat_label.size = Vector2(328, 40)
	bar.add_child(_stat_label)


func _build_center_grid_panel() -> void:
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(430, 140)
	scroll.size = Vector2(384, 462)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_win.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_grid)

	_slot_btns.clear()
	for i in GRID_SLOTS:
		var cell := Control.new()
		cell.custom_minimum_size = Vector2(68, 92)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var slot := TextureButton.new()
		slot.name = "Btn"
		slot.texture_normal = Style.tex("slot_item_empty")
		slot.ignore_texture_size = true
		slot.stretch_mode = TextureButton.STRETCH_SCALE
		slot.position = Vector2(0, 0)
		slot.size = Vector2(68, 68)
		slot.focus_mode = Control.FOCUS_NONE
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx := i
		slot.pressed.connect(func():
			_selected_index = idx
			_refresh_grid_and_detail()
		)
		cell.add_child(slot)

		var ic := TextureRect.new()
		ic.name = "Icon"
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.position = Vector2(11, 11)
		ic.size = Vector2(46, 46)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(ic)

		# 히어로툰 규칙: 우하단 검은 수량/상태 칸 + 흰 Pretendard ExtraBold
		var cnt_bg := ColorRect.new()
		cnt_bg.name = "CountBg"
		cnt_bg.color = Style.INK
		cnt_bg.position = Vector2(32, 46)
		cnt_bg.size = Vector2(30, 17)
		cnt_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cnt_bg.visible = false
		slot.add_child(cnt_bg)

		var cnt := Style.make_label("", 11, Style.WHITE, 0, HORIZONTAL_ALIGNMENT_CENTER, 0)
		cnt.name = "Count"
		cnt.set_anchors_preset(Control.PRESET_FULL_RECT)
		cnt_bg.add_child(cnt)

		var nm := Style.make_label("", 11, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER, 0)
		nm.name = "Name"
		nm.position = Vector2(-2, 71)
		nm.size = Vector2(72, 18)
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.add_child(nm)

		_grid.add_child(cell)
		_slot_btns.append(cell)


func _build_right_detail_panel() -> void:
	var card := Style.make_panel("panel_card_cream", 22)
	card.position = Vector2(822, 134)
	card.size = Vector2(280, 468)
	_win.add_child(card)

	var preview_bg := TextureRect.new()
	preview_bg.texture = Style.tex("slot_equip_frame")
	preview_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_bg.position = Vector2(83, 24)
	preview_bg.size = Vector2(114, 114)
	card.add_child(preview_bg)

	_detail_icon = TextureRect.new()
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.position = Vector2(17, 17)
	_detail_icon.size = Vector2(80, 80)
	preview_bg.add_child(_detail_icon)

	_detail_name = Style.make_display_label("빈 슬롯", 24, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
	_detail_name.position = Vector2(18, 150)
	_detail_name.size = Vector2(244, 30)
	card.add_child(_detail_name)

	_detail_grade = Style.make_label("[등급: 미정]", 13, Style.SUB_INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
	_detail_grade.position = Vector2(18, 182)
	_detail_grade.size = Vector2(244, 20)
	card.add_child(_detail_grade)

	var sep := ColorRect.new()
	sep.color = Color(0.10, 0.10, 0.12, 0.22)
	sep.position = Vector2(24, 212)
	sep.size = Vector2(232, 2)
	card.add_child(sep)

	_detail_desc = Style.make_label("아이템을 선택하면 상세 정보가 표시됩니다.", 14, Style.INK, 0, HORIZONTAL_ALIGNMENT_LEFT, 5)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_detail_desc.position = Vector2(24, 226)
	_detail_desc.size = Vector2(232, 120)
	card.add_child(_detail_desc)

	_detail_hint = Style.make_label("단축 슬롯: 미등록", 12, Style.SUB_INK, 0, HORIZONTAL_ALIGNMENT_LEFT, 4)
	_detail_hint.position = Vector2(24, 356)
	_detail_hint.size = Vector2(232, 28)
	card.add_child(_detail_hint)

	_btn_left = Style.make_comic_button("btn_comic_blue", "등록 / 해제", Vector2(114, 48), 16, Style.WHITE, 5)
	_btn_left.position = Vector2(20, 396)
	_btn_left.pressed.connect(_on_left_action)
	card.add_child(_btn_left)

	_btn_right = Style.make_comic_button("btn_comic_yellow", "사용", Vector2(114, 48), 18, Style.INK, 0)
	_btn_right.position = Vector2(146, 396)
	_btn_right.pressed.connect(_on_right_action)
	card.add_child(_btn_right)


func _current_items() -> Array:
	if _active_tab == "bogu":
		var out: Array = []
		var eq_idx := int(player.get("bogu_index")) if player != null and player.get("bogu_index") != null else 0
		for i in BoguData.LIST.size():
			var b: Dictionary = BoguData.LIST[i]
			out.append({
				"kind": "bogu",
				"bogu_idx": i,
				"name": b.name,
				"short": b.short,
				"grade": "보구 의상 · 궁극기(F): %s" % b.ultimate,
				"badge": "착용" if i == eq_idx else "#%d" % (i + 1),
				"icon": b.icon,
				"desc": b.desc,
				"hint": "현재 착용 중 (F: 궁극기)" if i == eq_idx else "장착 버튼을 눌러 바로 갈아입을 수 있습니다.",
			})
		return out
	elif _active_tab == "consume":
		var pot_cnt := 0
		if player != null and player.get_parent() != null and player.get_parent().get("bag") != null:
			pot_cnt = int(player.get_parent().bag.potions)
		return [
			{"kind": "consume", "slot_key": "Z", "name": "체력 포션", "short": "회복", "grade": "소모품 · 단축키 Z", "badge": str(pot_cnt), "icon": "icon_item_hp_potion", "desc": "사용 시 체력을 즉시 회복합니다.\n필드에서 Z 키로 바로 마실 수 있습니다.", "hint": "보유 수량: %d개 (단축키 Z)" % pot_cnt},
			{"kind": "consume", "slot_key": "X", "name": "SP 포션", "short": "SP 회복", "grade": "소모품 · 단축키 X", "badge": "0", "icon": "icon_item_sp_potion", "desc": "SP 게이지를 채우는 소모품입니다.\n세부 수치는 추후 확정 예정입니다.", "hint": "단축키 X (준비 중)"},
			{"kind": "consume", "slot_key": "C", "name": "특수 주문서", "short": "특수", "grade": "소모품 · 단축키 C", "badge": "0", "icon": "icon_item_scroll", "desc": "버프 음식·투척 아이템 등을 넣는 특수 칸입니다.\n세부 아이템은 추후 확정 예정입니다.", "hint": "단축키 C (준비 중)"},
		]
	return []


func _on_left_action() -> void:
	var items := _current_items()
	if _selected_index >= items.size():
		return
	var it: Dictionary = items[_selected_index]
	if it.kind == "bogu":
		_detail_hint.text = "전투 중 Tab + %d 키로도 바로 교체됩니다." % (int(it.bogu_idx) + 1)
	else:
		_detail_hint.text = "단축키 %s 칸에 배치되어 있습니다." % str(it.get("slot_key", "-"))


func _on_right_action() -> void:
	var items := _current_items()
	if _selected_index >= items.size():
		return
	var it: Dictionary = items[_selected_index]
	if it.kind == "bogu":
		if player != null and player.has_method("set_bogu"):
			player.set_bogu(int(it.bogu_idx), false)
			_refresh_all()
	elif it.kind == "consume" and str(it.get("slot_key", "")) == "Z":
		if player != null and player.get_parent() != null and player.get_parent().get("bag") != null:
			var msg: String = player.get_parent().bag.drink(player.combat)
			_refresh_all()
			_detail_hint.text = msg
	else:
		_detail_hint.text = "사용 기능 준비 중입니다."


func _refresh_all() -> void:
	for td in TABS:
		var key: String = td[0]
		var btn: TextureButton = _tab_btns[key]
		btn.texture_normal = Style.tex(td[2] if key == _active_tab else "tab_inactive")
		btn.position.y = 70 if key == _active_tab else 76

	var eq_idx := int(player.get("bogu_index")) if player != null and player.get("bogu_index") != null else 0
	var bogu := BoguData.get_bogu(eq_idx)
	if _equip_bogu_lbl:
		_equip_bogu_lbl.text = bogu.name
	if _equip_bogu_icon:
		_equip_bogu_icon.texture = Style.hud_tex(bogu.icon)

	if player != null:
		if player.get_parent() != null and player.get_parent().get("bag") != null and _gold_label != null:
			_gold_label.text = "골드: %d G" % int(player.get_parent().bag.gold)
		var c: Node = player.get("combat")
		if c != null and _stat_label != null:
			_stat_label.text = "체력: %d / %d  |  공격력: 30  |  방어력: 10\n착용 보구: %s (F: %s)" % [int(c.hp), int(c.MAX_HP), bogu.name, bogu.ultimate]

	var items := _current_items()
	_count_label.text = "보유: %d / 80" % items.size()
	_refresh_grid_and_detail()


func _refresh_grid_and_detail() -> void:
	var items := _current_items()
	for i in GRID_SLOTS:
		var cell: Control = _slot_btns[i]
		var slot: TextureButton = cell.get_node("Btn")
		var ic: TextureRect = slot.get_node("Icon")
		var cnt_bg: ColorRect = slot.get_node("CountBg")
		var cnt: Label = cnt_bg.get_node("Count")
		var nm: Label = cell.get_node("Name")
		if i < items.size():
			var it: Dictionary = items[i]
			slot.texture_normal = Style.tex("slot_item_selected" if i == _selected_index else "slot_item_grid")
			ic.texture = Style.hud_tex(it.icon) if it.icon != "" else null
			cnt_bg.visible = true
			cnt.text = str(it.badge)
			nm.text = str(it.short)
		else:
			slot.texture_normal = Style.tex("slot_item_selected" if i == _selected_index else "slot_item_empty")
			ic.texture = null
			cnt_bg.visible = false
			cnt.text = ""
			nm.text = ""

	var left_lbl: Label = _btn_left.get_node("Label")
	var right_lbl: Label = _btn_right.get_node("Label")
	if _selected_index < items.size():
		var it: Dictionary = items[_selected_index]
		_detail_icon.texture = Style.hud_tex(it.icon) if it.icon != "" else null
		_detail_name.text = str(it.name)
		_detail_grade.text = "[%s]" % str(it.grade)
		_detail_desc.text = str(it.desc)
		_detail_hint.text = str(it.hint)
		if it.kind == "bogu":
			left_lbl.text = "단축 안내"
			right_lbl.text = "장착"
		else:
			left_lbl.text = "등록 / 해제"
			right_lbl.text = "사용"
	else:
		_detail_icon.texture = null
		_detail_name.text = "빈 슬롯"
		_detail_grade.text = "[비어 있음]"
		_detail_desc.text = "세부 아이템이 추가되면 이 칸에 표시됩니다."
		_detail_hint.text = "슬롯 #%d" % (_selected_index + 1)
		left_lbl.text = "등록 / 해제"
		right_lbl.text = "사용"
