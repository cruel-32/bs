extends Control
## 스킬 트리 UI (골격 버전)
## 세부 스킬/수치는 미정이므로 트리 구조·탭·상세 카드·하단 퀵슬롯 5칸의 레이아웃과 만화풍 스타일을 구현한다.

signal closed
signal switch_to_inventory

const Style := preload("res://scripts/ui/comic_ui_style.gd")

const WIN_W := 1160.0
const WIN_H := 640.0

## 탭 정의: [키, 표시 이름, 활성 탭 PNG]
const TABS := [
	["attack", "공격", "tab_red"],
	["defense", "방어", "tab_blue"],
	["utility", "유틸", "tab_yellow"],
]

## 탭별 골격 트리 노드 (좌표는 790×390 트리 캔버스 기준)
## 세부 스킬 확정 전이므로 자리표시자 이름과 기본 아이콘으로 골격만 배치한다.
const SKELETON_TREES := {
	"attack": [
		{"id": "atk_root", "name": "기본 공격", "pos": Vector2(395, 52), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Active", "icon": "icon_skill_slash", "parents": []},
		{"id": "atk_l1", "name": "공격 분기 A", "pos": Vector2(165, 134), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Active", "icon": "icon_skill_stomp", "parents": ["atk_root"]},
		{"id": "atk_c1", "name": "공격 분기 B", "pos": Vector2(395, 134), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Active", "icon": "icon_skill_kick", "parents": ["atk_root"]},
		{"id": "atk_r1", "name": "공격 분기 C", "pos": Vector2(625, 134), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Active", "icon": "icon_skill_tornado", "parents": ["atk_root"]},
		{"id": "atk_l2a", "name": "하위 스킬 A-1", "pos": Vector2(88, 224), "shape": "circle", "state": "unlocked", "lv": 0, "max": 3, "type": "Active", "icon": "icon_skill_stomp", "parents": ["atk_l1"]},
		{"id": "atk_l2b", "name": "하위 스킬 A-2", "pos": Vector2(165, 224), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Passive", "icon": "", "parents": ["atk_l2a"]},
		{"id": "atk_l2c", "name": "하위 스킬 A-3", "pos": Vector2(242, 224), "shape": "circle", "state": "locked", "lv": 0, "max": 5, "type": "Active", "icon": "", "parents": ["atk_l1"]},
		{"id": "atk_c2a", "name": "하위 스킬 B-1", "pos": Vector2(318, 224), "shape": "circle", "state": "unlocked", "lv": 0, "max": 3, "type": "Active", "icon": "icon_skill_dash", "parents": ["atk_c1"]},
		{"id": "atk_c2b", "name": "하위 스킬 B-2", "pos": Vector2(395, 224), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["atk_c1", "atk_c2a"]},
		{"id": "atk_c2c", "name": "하위 스킬 B-3", "pos": Vector2(472, 224), "shape": "circle", "state": "locked", "lv": 0, "max": 5, "type": "Passive", "icon": "", "parents": ["atk_c1"]},
		{"id": "atk_r2a", "name": "하위 스킬 C-1", "pos": Vector2(548, 224), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["atk_r1"]},
		{"id": "atk_r2b", "name": "하위 스킬 C-2", "pos": Vector2(625, 224), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["atk_r2a"]},
		{"id": "atk_r2c", "name": "하위 스킬 C-3", "pos": Vector2(702, 224), "shape": "circle", "state": "locked", "lv": 0, "max": 5, "type": "Passive", "icon": "", "parents": ["atk_r1"]},
		{"id": "atk_l3a", "name": "특수 강화 A", "pos": Vector2(165, 316), "shape": "circle", "state": "unlocked", "lv": 0, "max": 3, "type": "Passive", "icon": "icon_skill_slash", "parents": ["atk_l2a"]},
		{"id": "atk_l3b", "name": "연계 강화 A", "pos": Vector2(242, 316), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Passive", "icon": "", "parents": ["atk_l3a"]},
		{"id": "atk_c3a", "name": "핵심 기술 B", "pos": Vector2(395, 316), "shape": "hex", "state": "unlocked", "lv": 0, "max": 1, "type": "Active", "icon": "icon_skill_dash", "parents": ["atk_c2b"]},
		{"id": "atk_c3b", "name": "최종 강화 B", "pos": Vector2(472, 316), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["atk_c3a"]},
		{"id": "atk_r3a", "name": "핵심 패시브 C", "pos": Vector2(625, 316), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Passive", "icon": "", "parents": ["atk_r2b"]},
	],
	"defense": [
		{"id": "def_root", "name": "기본 방어", "pos": Vector2(395, 58), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Active", "icon": "icon_status_buff_shield", "parents": []},
		{"id": "def_l1", "name": "방어 분기 A", "pos": Vector2(235, 160), "shape": "circle", "state": "unlocked", "lv": 0, "max": 5, "type": "Passive", "icon": "icon_status_buff_shield", "parents": ["def_root"]},
		{"id": "def_r1", "name": "방어 분기 B", "pos": Vector2(555, 160), "shape": "circle", "state": "locked", "lv": 0, "max": 5, "type": "Active", "icon": "", "parents": ["def_root"]},
		{"id": "def_l2", "name": "반격 강화", "pos": Vector2(235, 275), "shape": "hex", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["def_l1"]},
		{"id": "def_r2", "name": "저지불가", "pos": Vector2(555, 275), "shape": "hex", "state": "locked", "lv": 0, "max": 3, "type": "Passive", "icon": "", "parents": ["def_r1"]},
	],
	"utility": [
		{"id": "uti_root", "name": "기본 유틸", "pos": Vector2(395, 58), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Passive", "icon": "icon_status_buff_haste", "parents": []},
		{"id": "uti_l1", "name": "기동 분기", "pos": Vector2(235, 160), "shape": "circle", "state": "unlocked", "lv": 0, "max": 5, "type": "Active", "icon": "icon_skill_dash", "parents": ["uti_root"]},
		{"id": "uti_r1", "name": "자원 분기", "pos": Vector2(555, 160), "shape": "circle", "state": "locked", "lv": 0, "max": 5, "type": "Passive", "icon": "", "parents": ["uti_root"]},
		{"id": "uti_l2", "name": "추적 강화", "pos": Vector2(235, 275), "shape": "hex", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["uti_l1"]},
		{"id": "uti_r2", "name": "효율 강화", "pos": Vector2(555, 275), "shape": "hex", "state": "locked", "lv": 0, "max": 3, "type": "Passive", "icon": "", "parents": ["uti_r1"]},
	],
}

var player: Node = null
var _active_tab := "attack"
var _selected_node_id := "atk_c1"
var _selected_slot := 0
var _quickslots: Array = ["atk_l1", "atk_r1", "atk_c1", "atk_root", "atk_c3a"]

var _win: Control
var _tab_btns := {}
var _tree_lines: Control
var _tree_nodes_holder: Control
var _node_btns := {}
var _detail_icon: TextureRect
var _detail_title: Label
var _detail_tag: Label
var _detail_meta: Label
var _detail_desc: Label
var _detail_next: Label
var _sp_label: Label
var _slot_icons: Array = []
var _slot_frames: Array = []
var _help_box: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_refresh_tab()
	_refresh_quickslots()


func open_panel() -> void:
	visible = true
	_refresh_tab()
	_refresh_quickslots()


func close_panel() -> void:
	visible = false
	if _help_box:
		_help_box.visible = false
	closed.emit()


func _build_ui() -> void:
	# 반투명 배경 딤
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Style.DIM_BG
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# 중앙 고정 비율 창 (1160x640)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_win = Control.new()
	_win.custom_minimum_size = Vector2(WIN_W, WIN_H)
	_win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_win)

	# 1) 상단 다크 헤더 바
	var header := Style.make_panel("panel_header_bar", 16)
	header.position = Vector2(56, 30)
	header.size = Vector2(1046, 54)
	_win.add_child(header)

	# 2) 메인 크림 만화 패널
	var main_panel := Style.make_panel("panel_main_frame", 28)
	main_panel.position = Vector2(52, 76)
	main_panel.size = Vector2(1054, 530)
	_win.add_child(main_panel)

	# 3) 왼쪽 위 폭탄 말풍선 타이틀 배지
	var burst := TextureRect.new()
	burst.texture = Style.tex("badge_starburst")
	burst.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	burst.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	burst.position = Vector2(4, -8)
	burst.size = Vector2(246, 128)
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win.add_child(burst)

	var title := Style.make_display_label("스킬 트리", 34, Style.WHITE, 10, HORIZONTAL_ALIGNMENT_CENTER)
	title.position = Vector2(24, 24)
	title.size = Vector2(204, 56)
	title.rotation = deg_to_rad(-3.0)
	_win.add_child(title)

	# 4) 보유 스킬 포인트 필
	var sp_pill := TextureRect.new()
	sp_pill.texture = Style.tex("pill_stat_bar")
	sp_pill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sp_pill.position = Vector2(244, 38)
	sp_pill.size = Vector2(236, 38)
	_win.add_child(sp_pill)
	_sp_label = Style.make_label("보유 스킬 포인트: 0 SP", 14, Style.WHITE, 3, HORIZONTAL_ALIGNMENT_CENTER)
	_sp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	sp_pill.add_child(_sp_label)

	# 5) 3개 경사 탭 (공격 / 방어 / 유틸)
	for i in TABS.size():
		var td: Array = TABS[i]
		var tb := Style.make_comic_button(td[2], td[1], Vector2(142, 46), 17, Style.WHITE, 4)
		tb.position = Vector2(546 + i * 146, 34)
		var key: String = td[0]
		tb.pressed.connect(func():
			_active_tab = key
			_selected_node_id = SKELETON_TREES[key][0].id
			_refresh_tab()
		)
		_win.add_child(tb)
		_tab_btns[key] = tb

	# 가방 바로가기 버튼
	var bag_btn := Style.make_comic_button("btn_comic_cream", "가방 (I)", Vector2(92, 36), 13, Style.INK, 0)
	bag_btn.position = Vector2(990, 39)
	bag_btn.pressed.connect(func():
		close_panel()
		switch_to_inventory.emit()
	)
	_win.add_child(bag_btn)

	# 닫기 X / 도움말 ?
	var close_btn := Style.make_icon_button("btn_close_comic", Vector2(54, 54), "닫기 (Esc)")
	close_btn.position = Vector2(1078, 12)
	close_btn.pressed.connect(close_panel)
	_win.add_child(close_btn)

	var help_btn := Style.make_icon_button("btn_help_comic", Vector2(36, 36), "스킬 트리 안내")
	help_btn.position = Vector2(1054, 92)
	help_btn.pressed.connect(func(): _help_box.visible = not _help_box.visible)
	_win.add_child(help_btn)

	# 6) 왼쪽 컬럼: 김진아 일러스트 + 이름표 + 초기화 + 상세 카드
	_build_left_column()

	# 7) 오른쪽 트리 캔버스
	var tree_wrap := Control.new()
	tree_wrap.position = Vector2(304, 92)
	tree_wrap.size = Vector2(790, 392)
	tree_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win.add_child(tree_wrap)

	_tree_lines = Control.new()
	_tree_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tree_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tree_lines.draw.connect(_draw_tree_lines)
	tree_wrap.add_child(_tree_lines)

	_tree_nodes_holder = Control.new()
	_tree_nodes_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tree_nodes_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tree_wrap.add_child(_tree_nodes_holder)

	# 8) 하단 퀵슬롯 바
	_build_quickslot_bar()

	# 9) 도움말 말풍선
	_help_box = Style.make_panel("panel_card_cream", 18)
	_help_box.position = Vector2(736, 134)
	_help_box.size = Vector2(346, 118)
	_help_box.visible = false
	var hl := Style.make_label("• 스킬 트리 골격 미리보기 화면입니다.\n• 노드를 클릭하면 왼쪽 카드에 정보가 표시됩니다.\n• 하단 슬롯(1~5)을 골라 퀵슬롯 등록/해제를 시험할 수 있습니다.", 12, Style.INK, 0)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl.position = Vector2(18, 14)
	hl.size = Vector2(310, 90)
	_help_box.add_child(hl)
	_win.add_child(_help_box)


func _build_left_column() -> void:
	# 캐릭터 배경 + 일러스트
	var char_clip := Control.new()
	char_clip.position = Vector2(68, 94)
	char_clip.size = Vector2(236, 268)
	char_clip.clip_contents = true
	char_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win.add_child(char_clip)

	var bg := TextureRect.new()
	bg.texture = Style.tex("char_panel_bg")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	char_clip.add_child(bg)

	var portrait := TextureRect.new()
	portrait.texture = Style.hud_tex("char_kimjinah_portrait")
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.position = Vector2(8, 2)
	portrait.size = Vector2(220, 272)
	char_clip.add_child(portrait)

	# 이름표 배지
	var plate := TextureRect.new()
	plate.texture = Style.tex("badge_name_plate")
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.position = Vector2(60, 304)
	plate.size = Vector2(198, 70)
	_win.add_child(plate)

	var nm := Style.make_label("김진아", 17, Style.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
	nm.position = Vector2(18, 2)
	nm.size = Vector2(160, 22)
	plate.add_child(nm)

	var sub := Style.make_label("Lv.1 검은 비단의 구원자", 10, Style.SUB_INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
	sub.position = Vector2(18, 22)
	sub.size = Vector2(166, 14)
	plate.add_child(sub)

	var pwr := Style.make_label("전투력: 준비 중", 12, Style.GOLD, 0, HORIZONTAL_ALIGNMENT_LEFT)
	pwr.position = Vector2(24, 44)
	pwr.size = Vector2(150, 20)
	plate.add_child(pwr)

	# 스킬 초기화 버튼
	var reset_btn := Style.make_comic_button("btn_comic_cream", "스킬 초기화", Vector2(96, 36), 12, Style.INK, 0)
	reset_btn.position = Vector2(256, 336)
	reset_btn.pressed.connect(func():
		_detail_next.text = "초기화 기능 준비 중"
	)
	_win.add_child(reset_btn)

	# 왼쪽 하단 스킬 상세 카드
	var card := Style.make_panel("panel_card_cream", 20)
	card.position = Vector2(46, 382)
	card.size = Vector2(304, 224)
	_win.add_child(card)

	var icon_box := TextureRect.new()
	icon_box.texture = Style.tex("slot_item_grid")
	icon_box.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_box.position = Vector2(18, 18)
	icon_box.size = Vector2(58, 58)
	card.add_child(icon_box)

	_detail_icon = TextureRect.new()
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.position = Vector2(8, 8)
	_detail_icon.size = Vector2(42, 42)
	icon_box.add_child(_detail_icon)

	_detail_title = Style.make_label("스킬 이름 [Lv.0 / 5]", 15, Style.INK, 0)
	_detail_title.position = Vector2(84, 18)
	_detail_title.size = Vector2(152, 24)
	card.add_child(_detail_title)

	_detail_tag = Style.make_label("Active", 11, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
	_detail_tag.position = Vector2(236, 20)
	_detail_tag.size = Vector2(50, 20)
	card.add_child(_detail_tag)

	_detail_meta = Style.make_label("쿨타임: -   소모 SP: -", 11, Style.SUB_INK, 0)
	_detail_meta.position = Vector2(84, 46)
	_detail_meta.size = Vector2(204, 20)
	card.add_child(_detail_meta)

	_detail_desc = Style.make_label("세부 스킬과 효과는 추후 확정 예정입니다.", 12, Style.INK, 0)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_detail_desc.position = Vector2(20, 86)
	_detail_desc.size = Vector2(264, 62)
	card.add_child(_detail_desc)

	_detail_next = Style.make_label("다음 레벨: 준비 중\n[필요 SP: 1]", 11, Style.SUB_INK, 0)
	_detail_next.position = Vector2(20, 156)
	_detail_next.size = Vector2(138, 46)
	card.add_child(_detail_next)

	var up_btn := Style.make_comic_button("btn_comic_yellow", "스킬 강화", Vector2(124, 44), 14, Style.INK, 0)
	up_btn.position = Vector2(162, 160)
	up_btn.pressed.connect(func():
		_detail_next.text = "세부 스킬 확정 후\n강화 기능이 열립니다."
	)
	card.add_child(up_btn)


func _build_quickslot_bar() -> void:
	# 노란 리본 배너
	var banner := TextureRect.new()
	banner.texture = Style.tex("banner_quickslot_title")
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.position = Vector2(362, 474)
	banner.size = Vector2(252, 34)
	_win.add_child(banner)

	var bl := Style.make_label("메인화면 스킬 등록 (최대 5개)", 12, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
	bl.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.add_child(bl)

	# 5개 퀵슬롯 카드
	_slot_icons.clear()
	_slot_frames.clear()
	for i in 5:
		var sf := TextureButton.new()
		sf.texture_normal = Style.tex("slot_quickskill_frame")
		sf.ignore_texture_size = true
		sf.stretch_mode = TextureButton.STRETCH_SCALE
		sf.position = Vector2(376 + i * 74, 510)
		sf.size = Vector2(68, 86)
		sf.focus_mode = Control.FOCUS_NONE
		sf.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx := i
		sf.pressed.connect(func():
			_selected_slot = idx
			_refresh_quickslots()
		)
		_win.add_child(sf)
		_slot_frames.append(sf)

		var sl := Style.make_bangers_label("Slot %d" % (i + 1), 13, Style.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER)
		sl.position = Vector2(6, -12)
		sl.size = Vector2(56, 18)
		sf.add_child(sl)

		var ic := TextureRect.new()
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.position = Vector2(15, 20)
		ic.size = Vector2(38, 38)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sf.add_child(ic)
		_slot_icons.append(ic)

		var rm := Style.make_label("등록됨", 9, Style.WHITE, 2, HORIZONTAL_ALIGNMENT_CENTER)
		rm.name = "Status"
		rm.position = Vector2(5, 65)
		rm.size = Vector2(56, 15)
		sf.add_child(rm)

	# 퀵슬롯 등록 / 해제 버튼
	var reg_btn := Style.make_comic_button("btn_comic_blue", "퀵슬롯 등록", Vector2(154, 48), 15, Style.WHITE, 3)
	reg_btn.position = Vector2(772, 536)
	reg_btn.pressed.connect(func():
		_quickslots[_selected_slot] = _selected_node_id
		_refresh_quickslots()
	)
	_win.add_child(reg_btn)

	var clr_btn := Style.make_comic_button("btn_comic_red", "해제", Vector2(126, 48), 15, Style.WHITE, 3)
	clr_btn.position = Vector2(936, 536)
	clr_btn.pressed.connect(func():
		_quickslots[_selected_slot] = ""
		_refresh_quickslots()
	)
	_win.add_child(clr_btn)


func _refresh_tab() -> void:
	for td in TABS:
		var key: String = td[0]
		var btn: TextureButton = _tab_btns[key]
		btn.texture_normal = Style.tex(td[2] if key == _active_tab else "tab_inactive")
		btn.position.y = 30 if key == _active_tab else 36

	for ch in _tree_nodes_holder.get_children():
		ch.queue_free()
	_node_btns.clear()

	var nodes: Array = SKELETON_TREES[_active_tab]
	for nd in nodes:
		var btn := _make_tree_node(nd)
		_tree_nodes_holder.add_child(btn)
		_node_btns[nd.id] = btn

	_tree_lines.queue_redraw()
	_refresh_detail()


func _make_tree_node(nd: Dictionary) -> Control:
	var is_sel: bool = nd.id == _selected_node_id
	var is_hex: bool = nd.shape == "hex"
	var is_locked: bool = nd.state == "locked"
	var tex_name := ""
	if is_hex:
		tex_name = "node_skill_hex_locked" if is_locked else "node_skill_hex_unlocked"
	else:
		if is_sel:
			tex_name = "node_skill_circle_selected"
		elif is_locked:
			tex_name = "node_skill_circle_locked"
		else:
			tex_name = "node_skill_circle_unlocked"

	var wrap := Control.new()
	wrap.position = nd.pos - Vector2(36, 36)
	wrap.size = Vector2(72, 92)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var btn := TextureButton.new()
	btn.texture_normal = Style.tex(tex_name)
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.position = Vector2(4, 0)
	btn.size = Vector2(64, 64)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var nid: String = nd.id
	btn.pressed.connect(func():
		_selected_node_id = nid
		_refresh_tab()
	)
	wrap.add_child(btn)

	if nd.icon != "":
		var ic := TextureRect.new()
		ic.texture = Style.hud_tex(nd.icon)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.position = Vector2(14, 14)
		ic.size = Vector2(36, 36)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.modulate = Color(0.55, 0.55, 0.62) if is_locked else Color.WHITE
		btn.add_child(ic)

	var nm := Style.make_label(nd.name, 10, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
	nm.position = Vector2(-14, 62)
	nm.size = Vector2(100, 16)
	wrap.add_child(nm)

	var lv := Style.make_label("Lv.%d/%d" % [nd.lv, nd.max], 9, Style.SUB_INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
	lv.position = Vector2(-8, 76)
	lv.size = Vector2(88, 14)
	wrap.add_child(lv)
	return wrap


func _draw_tree_lines() -> void:
	var nodes: Array = SKELETON_TREES[_active_tab]
	var by_id := {}
	for nd in nodes:
		by_id[nd.id] = nd
	for nd in nodes:
		for pid in nd.parents:
			if not by_id.has(pid):
				continue
			var a: Vector2 = by_id[pid].pos
			var b: Vector2 = nd.pos
			var dir := (b - a).normalized()
			var start_off := 54.0 if (dir.y > 0.7 and absf(dir.x) < 0.35) else 32.0
			var p1 := a + dir * start_off
			var p2 := b - dir * 34.0
			if p1.distance_to(p2) < 8.0:
				p1 = a + dir * 34.0
			var unlocked: bool = nd.state != "locked"
			var col := Color(0.95, 0.72, 0.25) if unlocked else Color(0.58, 0.60, 0.64)
			# 만화풍 굵은 검정 외곽선 + 안쪽 색선
			_tree_lines.draw_line(p1, p2, Style.INK, 7.0, true)
			_tree_lines.draw_line(p1, p2, col, 3.2, true)
			# 화살표 머리
			var side := Vector2(-dir.y, dir.x)
			var tip := p2 + dir * 4.0
			var tri := PackedVector2Array([tip, tip - dir * 9.0 + side * 5.5, tip - dir * 9.0 - side * 5.5])
			_tree_lines.draw_colored_polygon(tri, Style.INK)


func _find_node(nid: String) -> Dictionary:
	for key in SKELETON_TREES:
		for nd in SKELETON_TREES[key]:
			if nd.id == nid:
				return nd
	return {}


func _refresh_detail() -> void:
	var nd := _find_node(_selected_node_id)
	if nd.is_empty():
		return
	_detail_icon.texture = Style.hud_tex(nd.icon) if nd.icon != "" else null
	_detail_title.text = "%s [Lv.%d / %d]" % [nd.name, nd.lv, nd.max]
	_detail_tag.text = str(nd.type)
	_detail_meta.text = "쿨타임: 미정   소모 SP: 미정"
	_detail_desc.text = "세부 스킬 효과와 계수는 기획 확정 후 반영됩니다.\n(현재: %s 파트 골격 노드)" % _active_tab.to_upper()
	_detail_next.text = "다음 레벨 (Lv.%d)\n[필요 SP: 1]" % mini(int(nd.lv) + 1, int(nd.max))


func _refresh_quickslots() -> void:
	for i in 5:
		var sf: TextureButton = _slot_frames[i]
		sf.modulate = Color(1.08, 1.04, 0.92) if i == _selected_slot else Color.WHITE
		var nid: String = _quickslots[i]
		var nd := _find_node(nid) if nid != "" else {}
		var ic: TextureRect = _slot_icons[i]
		var st: Label = sf.get_node("Status")
		if nd.is_empty() or nd.icon == "":
			ic.texture = null
			st.text = "비어 있음"
		else:
			ic.texture = Style.hud_tex(nd.icon)
			st.text = "등록 해제"
