extends Control
## 가방 (인벤토리) UI (골격 버전)
## 세부 아이템/장비는 미정이므로 캐릭터 장비 3칸·탭 3종·그리드 20칸·상세 카드의 만화풍 골격을 구현한다.

signal closed
signal switch_to_skill_tree

const Style := preload("res://scripts/ui/comic_ui_style.gd")

const WIN_W := 1160.0
const WIN_H := 640.0
const GRID_SLOTS := 20

## 탭 정의: [키, 표시 이름, 활성 탭 PNG]
const TABS := [
	["consume", "소비", "tab_yellow"],
	["material", "재료", "tab_green"],
	["etc", "기타", "tab_purple"],
]

const OUTFIT_NAMES := ["오피스룩", "나시 + 돌핀팬츠", "흰티 + 레깅스"]

## 골격 미리보기용 샘플 슬롯 (세부 아이템 확정 전 placeholder)
const SAMPLE_ITEMS := {
	"consume": [
		{"name": "체력 포션 (예시)", "grade": "일반 / 소모품", "count": 0, "icon": "icon_item_hp_potion", "desc": "세부 회복량과 쿨타임은 추후 확정 예정입니다."},
		{"name": "SP 포션 (예시)", "grade": "일반 / 소모품", "count": 0, "icon": "icon_item_sp_potion", "desc": "세부 SP 회복량은 추후 확정 예정입니다."},
		{"name": "특수 주문서 (예시)", "grade": "희귀 / 소모품", "count": 0, "icon": "icon_item_scroll", "desc": "세부 주문서 효과는 추후 확정 예정입니다."},
	],
	"material": [],
	"etc": [],
}

var player: Node = null
var _active_tab := "consume"
var _selected_index := 0

var _win: Control
var _tab_btns := {}
var _grid: GridContainer
var _slot_btns: Array = []
var _equip_outfit_lbl: Label
var _stat_label: Label
var _count_label: Label
var _detail_icon: TextureRect
var _detail_name: Label
var _detail_grade: Label
var _detail_desc: Label
var _detail_hint: Label
var _help_box: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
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
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Style.DIM_BG
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_win = Control.new()
	_win.custom_minimum_size = Vector2(WIN_W, WIN_H)
	_win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_win)

	# 1) 상단 재화 필 (골드 / 루비)
	_make_currency_pill(Vector2(220, 26), "icon_coin_gold", "골드: 0 G")
	_make_currency_pill(Vector2(414, 26), "icon_gem_ruby", "루비: 0")

	# 스킬 트리 바로가기 / 닫기 / 도움말
	var sk_btn := Style.make_comic_button("btn_comic_cream", "스킬 (U)", Vector2(96, 38), 13, Style.INK, 0)
	sk_btn.position = Vector2(920, 26)
	sk_btn.pressed.connect(func():
		close_panel()
		switch_to_skill_tree.emit()
	)
	_win.add_child(sk_btn)

	var close_btn := Style.make_icon_button("btn_close_comic", Vector2(46, 46), "닫기 (Esc)")
	close_btn.position = Vector2(1026, 20)
	close_btn.pressed.connect(close_panel)
	_win.add_child(close_btn)

	var help_btn := Style.make_icon_button("btn_help_comic", Vector2(46, 46), "가방 안내")
	help_btn.position = Vector2(1078, 20)
	help_btn.pressed.connect(func(): _help_box.visible = not _help_box.visible)
	_win.add_child(help_btn)

	# 2) 메인 크림 만화 패널
	var main_panel := Style.make_panel("panel_main_frame", 28)
	main_panel.position = Vector2(40, 114)
	main_panel.size = Vector2(1080, 502)
	_win.add_child(main_panel)

	# 3) 탭 3종 (소비 / 재료 / 기타) + 인벤토리 카운터
	for i in TABS.size():
		var td: Array = TABS[i]
		var tb := Style.make_comic_button(td[2], td[1], Vector2(138, 46), 17, Style.WHITE, 4)
		tb.position = Vector2(436 + i * 142, 74)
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
	cnt_pill.size = Vector2(198, 36)
	_win.add_child(cnt_pill)
	_count_label = Style.make_label("인벤토리: 0 / 80", 13, Style.WHITE, 3, HORIZONTAL_ALIGNMENT_CENTER)
	_count_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	cnt_pill.add_child(_count_label)

	# 4) 왼쪽 위 폭탄 말풍선 타이틀 배지
	var burst := TextureRect.new()
	burst.texture = Style.tex("badge_starburst")
	burst.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	burst.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	burst.position = Vector2(2, -10)
	burst.size = Vector2(228, 128)
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win.add_child(burst)

	var title := Style.make_display_label("가방", 38, Style.WHITE, 10, HORIZONTAL_ALIGNMENT_CENTER)
	title.position = Vector2(22, 16)
	title.size = Vector2(182, 52)
	title.rotation = deg_to_rad(-3.0)
	_win.add_child(title)

	var sub_en := Style.make_bangers_label("INVENTORY", 17, Style.GOLD, 5, HORIZONTAL_ALIGNMENT_CENTER)
	sub_en.position = Vector2(36, 66)
	sub_en.size = Vector2(150, 24)
	sub_en.rotation = deg_to_rad(-3.0)
	_win.add_child(sub_en)

	# 5) 3개 내부 영역: 왼쪽 캐릭터/장비, 가운데 아이템 그리드, 오른쪽 상세 카드
	_build_left_character_panel()
	_build_center_grid_panel()
	_build_right_detail_panel()

	# 6) 도움말 말풍선
	_help_box = Style.make_panel("panel_card_cream", 18)
	_help_box.position = Vector2(768, 78)
	_help_box.size = Vector2(344, 114)
	_help_box.visible = false
	var hl := Style.make_label("• 가방(인벤토리) 골격 화면입니다.\n• 소비 / 재료 / 기타 탭과 장비 3칸 레이아웃이 구성되어 있습니다.\n• 세부 아이템과 능력치는 추후 기획에 맞춰 연결됩니다.", 12, Style.INK, 0)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl.position = Vector2(18, 14)
	hl.size = Vector2(308, 86)
	_help_box.add_child(hl)
	_win.add_child(_help_box)


func _make_currency_pill(pos: Vector2, icon_name: String, text_: String) -> void:
	var pill := TextureRect.new()
	pill.texture = Style.tex("pill_stat_bar")
	pill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pill.position = pos
	pill.size = Vector2(182, 38)
	_win.add_child(pill)

	var ic := TextureRect.new()
	ic.texture = Style.tex(icon_name)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.position = Vector2(14, 5)
	ic.size = Vector2(26, 26)
	pill.add_child(ic)

	var lbl := Style.make_label(text_, 13, Style.WHITE, 3, HORIZONTAL_ALIGNMENT_LEFT)
	lbl.position = Vector2(46, 0)
	lbl.size = Vector2(128, 36)
	pill.add_child(lbl)


func _build_left_character_panel() -> void:
	var box := Control.new()
	box.position = Vector2(62, 136)
	box.size = Vector2(354, 456)
	box.clip_contents = true
	_win.add_child(box)

	var bg := TextureRect.new()
	bg.texture = Style.tex("char_panel_bg")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	box.add_child(bg)

	# 테두리
	var border := Style.make_panel("panel_card_cream", 18)
	border.set_anchors_preset(Control.PRESET_FULL_RECT)
	border.modulate = Color(1, 1, 1, 0.22)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(border)

	# 오른쪽 김진아 전신 일러스트
	var body := TextureRect.new()
	body.texture = Style.hud_tex("char_kimjinah_fullbody")
	body.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	body.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	body.position = Vector2(118, 6)
	body.size = Vector2(226, 408)
	box.add_child(body)

	# 왼쪽 세로 장비 3칸 ([의상], [액세서리], [보조장비])
	var equip_defs := [
		["[의상]", "오피스룩", "장착 중"],
		["[액세서리]", "미장착", "비어 있음"],
		["[보조장비]", "미장착", "비어 있음"],
	]
	for i in equip_defs.size():
		var ed: Array = equip_defs[i]
		var y := 14.0 + i * 124.0
		var head := Style.make_label(ed[0], 11, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
		head.position = Vector2(14, y)
		head.size = Vector2(96, 16)
		box.add_child(head)

		var slot := TextureButton.new()
		slot.texture_normal = Style.tex("slot_equip_frame")
		slot.ignore_texture_size = true
		slot.stretch_mode = TextureButton.STRETCH_SCALE
		slot.position = Vector2(22, y + 18)
		slot.size = Vector2(78, 78)
		slot.focus_mode = Control.FOCUS_NONE
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var label_title: String = ed[0]
		slot.pressed.connect(func():
			_detail_icon.texture = null
			_detail_name.text = "%s 슬롯" % label_title
			_detail_grade.text = "[장비 / 준비 중]"
			_detail_desc.text = "장비 시스템과 세부 장비 아이템은 추후 추가 예정입니다."
			_detail_hint.text = "O 키로 복장을 미리 바꿔 볼 수 있습니다."
		)
		box.add_child(slot)

		var badge := Style.make_label(ed[2], 10, Style.SUB_INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
		badge.position = Vector2(6, 52)
		badge.size = Vector2(66, 18)
		slot.add_child(badge)

		var sub := Style.make_label(ed[1], 11, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
		sub.position = Vector2(8, y + 98)
		sub.size = Vector2(108, 18)
		box.add_child(sub)
		if i == 0:
			_equip_outfit_lbl = sub

	# 하단 검정 스탯 바
	var bar := ColorRect.new()
	bar.color = Style.INK
	bar.position = Vector2(0, 386)
	bar.size = Vector2(354, 70)
	box.add_child(bar)

	var nm := Style.make_label("김진아  |  Lv.1 검은 비단의 구원자", 13, Style.GOLD, 0)
	nm.position = Vector2(14, 4)
	nm.size = Vector2(326, 20)
	bar.add_child(nm)

	_stat_label = Style.make_label("체력: -   |  공격력: -  |  방어력: -\n스킬 위력: 준비 중", 11, Style.WHITE, 0)
	_stat_label.position = Vector2(14, 26)
	_stat_label.size = Vector2(326, 38)
	bar.add_child(_stat_label)


func _build_center_grid_panel() -> void:
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(430, 140)
	scroll.size = Vector2(382, 448)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_win.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid)

	_slot_btns.clear()
	for i in GRID_SLOTS:
		var cell := Control.new()
		cell.custom_minimum_size = Vector2(68, 90)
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

		var cnt := Style.make_label("", 10, Style.WHITE, 3, HORIZONTAL_ALIGNMENT_RIGHT)
		cnt.name = "Count"
		cnt.position = Vector2(8, 46)
		cnt.size = Vector2(52, 16)
		slot.add_child(cnt)

		var nm := Style.make_label("", 10, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
		nm.name = "Name"
		nm.position = Vector2(-2, 70)
		nm.size = Vector2(72, 18)
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.add_child(nm)

		_grid.add_child(cell)
		_slot_btns.append(cell)


func _build_right_detail_panel() -> void:
	var card := Style.make_panel("panel_card_cream", 22)
	card.position = Vector2(822, 134)
	card.size = Vector2(278, 460)
	_win.add_child(card)

	var preview_bg := TextureRect.new()
	preview_bg.texture = Style.tex("slot_equip_frame")
	preview_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_bg.position = Vector2(82, 26)
	preview_bg.size = Vector2(114, 114)
	card.add_child(preview_bg)

	_detail_icon = TextureRect.new()
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.position = Vector2(17, 17)
	_detail_icon.size = Vector2(80, 80)
	preview_bg.add_child(_detail_icon)

	_detail_name = Style.make_label("빈 슬롯", 19, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
	_detail_name.position = Vector2(16, 152)
	_detail_name.size = Vector2(246, 28)
	card.add_child(_detail_name)

	_detail_grade = Style.make_label("[등급: 미정]", 12, Style.SUB_INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
	_detail_grade.position = Vector2(16, 180)
	_detail_grade.size = Vector2(246, 20)
	card.add_child(_detail_grade)

	var sep := ColorRect.new()
	sep.color = Color(0.12, 0.12, 0.15, 0.25)
	sep.position = Vector2(24, 210)
	sep.size = Vector2(230, 2)
	card.add_child(sep)

	_detail_desc = Style.make_label("아이템을 선택하면 상세 정보가 표시됩니다.", 13, Style.INK, 0)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_detail_desc.position = Vector2(22, 224)
	_detail_desc.size = Vector2(234, 118)
	card.add_child(_detail_desc)

	_detail_hint = Style.make_label("단축 슬롯: 미등록", 12, Style.SUB_INK, 0)
	_detail_hint.position = Vector2(22, 352)
	_detail_hint.size = Vector2(234, 24)
	card.add_child(_detail_hint)

	var reg_btn := Style.make_comic_button("btn_comic_blue", "등록 / 해제", Vector2(114, 46), 13, Style.WHITE, 3)
	reg_btn.position = Vector2(20, 392)
	reg_btn.pressed.connect(func():
		_detail_hint.text = "단축 슬롯 연동 준비 중"
	)
	card.add_child(reg_btn)

	var use_btn := Style.make_comic_button("btn_comic_yellow", "사용", Vector2(114, 46), 15, Style.INK, 0)
	use_btn.position = Vector2(144, 392)
	use_btn.pressed.connect(func():
		_detail_hint.text = "아이템 사용 기능 준비 중"
	)
	card.add_child(use_btn)


func _refresh_all() -> void:
	for td in TABS:
		var key: String = td[0]
		var btn: TextureButton = _tab_btns[key]
		btn.texture_normal = Style.tex(td[2] if key == _active_tab else "tab_inactive")
		btn.position.y = 70 if key == _active_tab else 76

	# 플레이어 실시간 HP / 복장 반영
	if player != null:
		var oidx := clampi(int(player.get("outfit")), 0, OUTFIT_NAMES.size() - 1)
		if _equip_outfit_lbl:
			_equip_outfit_lbl.text = OUTFIT_NAMES[oidx]
		var c: Node = player.get("combat")
		if c != null and _stat_label != null:
			_stat_label.text = "체력: %d / %d  |  공격력: -  |  방어력: -\n스킬 위력: 준비 중" % [int(c.hp), int(c.MAX_HP)]

	var items: Array = SAMPLE_ITEMS.get(_active_tab, [])
	_count_label.text = "인벤토리: %d / 80" % items.size()
	_refresh_grid_and_detail()


func _refresh_grid_and_detail() -> void:
	var items: Array = SAMPLE_ITEMS.get(_active_tab, [])
	for i in GRID_SLOTS:
		var cell: Control = _slot_btns[i]
		var slot: TextureButton = cell.get_node("Btn")
		var ic: TextureRect = slot.get_node("Icon")
		var cnt: Label = slot.get_node("Count")
		var nm: Label = cell.get_node("Name")
		if i < items.size():
			var it: Dictionary = items[i]
			slot.texture_normal = Style.tex("slot_item_selected" if i == _selected_index else "slot_item_grid")
			ic.texture = Style.hud_tex(it.icon) if it.icon != "" else null
			cnt.text = "x%d" % int(it.count) if int(it.count) > 0 else "예시"
			nm.text = str(it.name).replace(" (예시)", "")
		else:
			slot.texture_normal = Style.tex("slot_item_selected" if i == _selected_index else "slot_item_empty")
			ic.texture = null
			cnt.text = ""
			nm.text = ""

	if _selected_index < items.size():
		var it: Dictionary = items[_selected_index]
		_detail_icon.texture = Style.hud_tex(it.icon) if it.icon != "" else null
		_detail_name.text = str(it.name)
		_detail_grade.text = "[%s]" % str(it.grade)
		_detail_desc.text = str(it.desc)
		_detail_hint.text = "보유 수량: %d개 (예시 슬롯)" % int(it.count)
	else:
		_detail_icon.texture = null
		_detail_name.text = "빈 슬롯"
		_detail_grade.text = "[비어 있음]"
		_detail_desc.text = "세부 아이템이 추가되면 이 칸에 표시됩니다."
		_detail_hint.text = "슬롯 #%d" % (_selected_index + 1)
