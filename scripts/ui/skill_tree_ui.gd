extends Control
## 스킬 트리 UI (골격 버전 · 히어로툰 텍스트 스타일 & 여백 개선)
## docs/hero_toon_ui.md 및 docs/design/03_시스템.md 3.4 기준.

signal closed
signal switch_to_inventory

const Style := preload("res://scripts/ui/comic_ui_style.gd")

const WIN_W := 1160.0
const WIN_H := 648.0

const TABS := [
	["attack", "공격", "tab_red"],
	["defense", "방어", "tab_blue"],
	["utility", "유틸", "tab_yellow"],
]

## 탭별 골격 트리 노드 (좌표는 788×386 트리 캔버스 기준, 세로 4행 간격 확보)
const SKELETON_TREES := {
	"attack": [
		{"id": "atk_root", "name": "기본 공격", "pos": Vector2(394, 38), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Active", "icon": "icon_skill_slash", "parents": []},
		{"id": "atk_l1", "name": "공격 분기 A", "pos": Vector2(158, 130), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Active", "icon": "icon_skill_stomp", "parents": ["atk_root"]},
		{"id": "atk_c1", "name": "공격 분기 B", "pos": Vector2(394, 130), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Active", "icon": "icon_skill_kick", "parents": ["atk_root"]},
		{"id": "atk_r1", "name": "공격 분기 C", "pos": Vector2(630, 130), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Active", "icon": "icon_skill_tornado", "parents": ["atk_root"]},
		{"id": "atk_l2a", "name": "하위 A-1", "pos": Vector2(76, 226), "shape": "circle", "state": "unlocked", "lv": 0, "max": 3, "type": "Active", "icon": "icon_skill_stomp", "parents": ["atk_l1"]},
		{"id": "atk_l2b", "name": "하위 A-2", "pos": Vector2(158, 226), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Passive", "icon": "", "parents": ["atk_l2a"]},
		{"id": "atk_l2c", "name": "하위 A-3", "pos": Vector2(240, 226), "shape": "circle", "state": "locked", "lv": 0, "max": 5, "type": "Active", "icon": "", "parents": ["atk_l1"]},
		{"id": "atk_c2a", "name": "하위 B-1", "pos": Vector2(312, 226), "shape": "circle", "state": "unlocked", "lv": 0, "max": 3, "type": "Active", "icon": "icon_skill_dash", "parents": ["atk_c1"]},
		{"id": "atk_c2b", "name": "하위 B-2", "pos": Vector2(394, 226), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["atk_c1", "atk_c2a"]},
		{"id": "atk_c2c", "name": "하위 B-3", "pos": Vector2(476, 226), "shape": "circle", "state": "locked", "lv": 0, "max": 5, "type": "Passive", "icon": "", "parents": ["atk_c1"]},
		{"id": "atk_r2a", "name": "하위 C-1", "pos": Vector2(548, 226), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["atk_r1"]},
		{"id": "atk_r2b", "name": "하위 C-2", "pos": Vector2(630, 226), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["atk_r2a"]},
		{"id": "atk_r2c", "name": "하위 C-3", "pos": Vector2(712, 226), "shape": "circle", "state": "locked", "lv": 0, "max": 5, "type": "Passive", "icon": "", "parents": ["atk_r1"]},
		{"id": "atk_l3a", "name": "특수 강화 A", "pos": Vector2(158, 322), "shape": "circle", "state": "unlocked", "lv": 0, "max": 3, "type": "Passive", "icon": "icon_skill_slash", "parents": ["atk_l2a"]},
		{"id": "atk_l3b", "name": "연계 강화 A", "pos": Vector2(240, 322), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Passive", "icon": "", "parents": ["atk_l3a"]},
		{"id": "atk_c3a", "name": "핵심 기술 B", "pos": Vector2(394, 322), "shape": "hex", "state": "unlocked", "lv": 0, "max": 1, "type": "Active", "icon": "icon_skill_dash", "parents": ["atk_c2b"]},
		{"id": "atk_c3b", "name": "최종 강화 B", "pos": Vector2(476, 322), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["atk_c3a"]},
		{"id": "atk_r3a", "name": "핵심 패시브 C", "pos": Vector2(630, 322), "shape": "circle", "state": "locked", "lv": 0, "max": 3, "type": "Passive", "icon": "", "parents": ["atk_r2b"]},
	],
	"defense": [
		{"id": "def_root", "name": "기본 방어", "pos": Vector2(394, 52), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Active", "icon": "icon_status_buff_shield", "parents": []},
		{"id": "def_l1", "name": "방어 분기 A", "pos": Vector2(234, 162), "shape": "circle", "state": "unlocked", "lv": 0, "max": 5, "type": "Passive", "icon": "icon_status_buff_shield", "parents": ["def_root"]},
		{"id": "def_r1", "name": "방어 분기 B", "pos": Vector2(554, 162), "shape": "circle", "state": "locked", "lv": 0, "max": 5, "type": "Active", "icon": "", "parents": ["def_root"]},
		{"id": "def_l2", "name": "반격 강화", "pos": Vector2(234, 282), "shape": "hex", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["def_l1"]},
		{"id": "def_r2", "name": "저지불가", "pos": Vector2(554, 282), "shape": "hex", "state": "locked", "lv": 0, "max": 3, "type": "Passive", "icon": "", "parents": ["def_r1"]},
	],
	"utility": [
		{"id": "uti_root", "name": "기본 유틸", "pos": Vector2(394, 52), "shape": "circle", "state": "unlocked", "lv": 1, "max": 5, "type": "Passive", "icon": "icon_status_buff_haste", "parents": []},
		{"id": "uti_l1", "name": "기동 분기", "pos": Vector2(234, 162), "shape": "circle", "state": "unlocked", "lv": 0, "max": 5, "type": "Active", "icon": "icon_skill_dash", "parents": ["uti_root"]},
		{"id": "uti_r1", "name": "자원 분기", "pos": Vector2(554, 162), "shape": "circle", "state": "locked", "lv": 0, "max": 5, "type": "Passive", "icon": "", "parents": ["uti_root"]},
		{"id": "uti_l2", "name": "추적 강화", "pos": Vector2(234, 282), "shape": "hex", "state": "locked", "lv": 0, "max": 3, "type": "Active", "icon": "", "parents": ["uti_l1"]},
		{"id": "uti_r2", "name": "효율 강화", "pos": Vector2(554, 282), "shape": "hex", "state": "locked", "lv": 0, "max": 3, "type": "Passive", "icon": "", "parents": ["uti_r1"]},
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
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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

	# 1) 상단 다크 헤더 바
	var header := Style.make_panel("panel_header_bar", 16)
	header.position = Vector2(52, 26)
	header.size = Vector2(1054, 58)
	_win.add_child(header)

	# 2) 메인 크림 만화 패널
	var main_panel := Style.make_panel("panel_main_frame", 28)
	main_panel.position = Vector2(48, 76)
	main_panel.size = Vector2(1062, 544)
	_win.add_child(main_panel)

	# 3) 왼쪽 위 폭탄 말풍선 타이틀 배지
	var burst := TextureRect.new()
	burst.texture = Style.tex("badge_starburst")
	burst.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	burst.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	burst.position = Vector2(0, -10)
	burst.size = Vector2(252, 130)
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win.add_child(burst)

	var title := Style.make_display_label("스킬 트리", 38, Style.WHITE, 10, HORIZONTAL_ALIGNMENT_CENTER)
	title.position = Vector2(22, 22)
	title.size = Vector2(208, 58)
	title.rotation = deg_to_rad(-3.0)
	_win.add_child(title)

	# 4) 보유 스킬 포인트 필
	var sp_pill := TextureRect.new()
	sp_pill.texture = Style.tex("pill_stat_bar")
	sp_pill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sp_pill.position = Vector2(248, 36)
	sp_pill.size = Vector2(246, 38)
	_win.add_child(sp_pill)
	_sp_label = Style.make_label("보유 스킬 포인트: 0", 15, Style.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_sp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	sp_pill.add_child(_sp_label)

	# 5) 3개 경사 탭 (공격 / 방어 / 유틸)
	for i in TABS.size():
		var td: Array = TABS[i]
		var tb := Style.make_comic_button(td[2], td[1], Vector2(138, 46), 20, Style.WHITE, 6)
		tb.position = Vector2(534 + i * 142, 32)
		var key: String = td[0]
		tb.pressed.connect(func():
			_active_tab = key
			_selected_node_id = SKELETON_TREES[key][0].id
			_refresh_tab()
		)
		_win.add_child(tb)
		_tab_btns[key] = tb

	# 가방 바로가기 버튼
	var bag_btn := Style.make_comic_button("btn_comic_cream", "가방 (I)", Vector2(100, 38), 16, Style.INK, 0)
	bag_btn.position = Vector2(974, 36)
	bag_btn.pressed.connect(func():
		close_panel()
		switch_to_inventory.emit()
	)
	_win.add_child(bag_btn)

	# 닫기 X / 도움말 ?
	var close_btn := Style.make_icon_button("btn_close_comic", Vector2(54, 54), "닫기 (Esc)")
	close_btn.position = Vector2(1080, 10)
	close_btn.pressed.connect(close_panel)
	_win.add_child(close_btn)

	var help_btn := Style.make_icon_button("btn_help_comic", Vector2(38, 38), "스킬 트리 안내")
	help_btn.position = Vector2(1056, 94)
	help_btn.pressed.connect(func(): _help_box.visible = not _help_box.visible)
	_win.add_child(help_btn)

	# 6) 왼쪽 컬럼
	_build_left_column()

	# 7) 오른쪽 트리 캔버스
	var tree_wrap := Control.new()
	tree_wrap.position = Vector2(304, 92)
	tree_wrap.size = Vector2(788, 386)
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
	_help_box = Style.make_panel("panel_card_cream", 20)
	_help_box.position = Vector2(720, 138)
	_help_box.size = Vector2(364, 132)
	_help_box.visible = false
	var hl := Style.make_label(
		"• 스킬 트리 골격 화면입니다.\n• 노드를 클릭하면 왼쪽 카드에 정보가 표시됩니다.\n• 하단 슬롯(1~5)에 퀵 스킬 등록/해제를 시험할 수 있습니다.",
		14, Style.INK, 0, HORIZONTAL_ALIGNMENT_LEFT, 5
	)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl.position = Vector2(22, 18)
	hl.size = Vector2(320, 96)
	_help_box.add_child(hl)
	_win.add_child(_help_box)


func _build_left_column() -> void:
	var char_clip := Control.new()
	char_clip.position = Vector2(64, 94)
	char_clip.size = Vector2(240, 266)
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
	portrait.position = Vector2(10, 2)
	portrait.size = Vector2(220, 268)
	char_clip.add_child(portrait)

	# 이름표 배지 (여백 확대)
	var plate := TextureRect.new()
	plate.texture = Style.tex("badge_name_plate")
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.position = Vector2(56, 298)
	plate.size = Vector2(204, 78)
	_win.add_child(plate)

	var nm := Style.make_display_label("김진아", 21, Style.INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
	nm.position = Vector2(18, 4)
	nm.size = Vector2(166, 24)
	plate.add_child(nm)

	var sub := Style.make_label("Lv.1 검은 비단의 구원자", 11, Style.SUB_INK, 0, HORIZONTAL_ALIGNMENT_LEFT)
	sub.position = Vector2(18, 26)
	sub.size = Vector2(170, 16)
	plate.add_child(sub)

	var pwr := Style.make_label("전투력: 준비 중", 13, Style.GOLD, 0, HORIZONTAL_ALIGNMENT_LEFT)
	pwr.position = Vector2(24, 48)
	pwr.size = Vector2(154, 22)
	plate.add_child(pwr)

	# 스킬 초기화 버튼
	var reset_btn := Style.make_comic_button("btn_comic_cream", "초기화", Vector2(88, 38), 15, Style.INK, 0)
	reset_btn.position = Vector2(262, 336)
	reset_btn.pressed.connect(func():
		_detail_next.text = "초기화(연차) 기능 준비 중"
	)
	_win.add_child(reset_btn)

	# 왼쪽 하단 스킬 상세 카드 (넉넉한 패딩과 줄간격)
	var card := Style.make_panel("panel_card_cream", 22)
	card.position = Vector2(44, 386)
	card.size = Vector2(310, 232)
	_win.add_child(card)

	var icon_box := TextureRect.new()
	icon_box.texture = Style.tex("slot_item_grid")
	icon_box.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_box.position = Vector2(20, 20)
	icon_box.size = Vector2(60, 60)
	card.add_child(icon_box)

	_detail_icon = TextureRect.new()
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.position = Vector2(9, 9)
	_detail_icon.size = Vector2(42, 42)
	icon_box.add_child(_detail_icon)

	_detail_title = Style.make_label("스킬 이름 [Lv.0/5]", 16, Style.INK, 0)
	_detail_title.position = Vector2(90, 20)
	_detail_title.size = Vector2(150, 24)
	card.add_child(_detail_title)

	_detail_tag = Style.make_bangers_label("ACTIVE", 14, Style.GOLD, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_detail_tag.position = Vector2(236, 20)
	_detail_tag.size = Vector2(56, 22)
	card.add_child(_detail_tag)

	_detail_meta = Style.make_label("쿨타임: 미정 · 소모 SP: 미정", 12, Style.SUB_INK, 0)
	_detail_meta.position = Vector2(90, 48)
	_detail_meta.size = Vector2(200, 22)
	card.add_child(_detail_meta)

	var div := ColorRect.new()
	div.color = Color(0.08, 0.08, 0.1, 0.18)
	div.position = Vector2(20, 88)
	div.size = Vector2(270, 2)
	card.add_child(div)

	_detail_desc = Style.make_label("세부 스킬과 효과는 추후 확정 예정입니다.", 13, Style.INK, 0, HORIZONTAL_ALIGNMENT_LEFT, 5)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_detail_desc.position = Vector2(20, 98)
	_detail_desc.size = Vector2(270, 56)
	card.add_child(_detail_desc)

	_detail_next = Style.make_label("다음 레벨: 준비 중\n필요 포인트: 1", 12, Style.SUB_INK, 0, HORIZONTAL_ALIGNMENT_LEFT, 4)
	_detail_next.position = Vector2(20, 162)
	_detail_next.size = Vector2(136, 48)
	card.add_child(_detail_next)

	var up_btn := Style.make_comic_button("btn_comic_yellow", "스킬 강화", Vector2(130, 48), 18, Style.INK, 0)
	up_btn.position = Vector2(160, 162)
	up_btn.pressed.connect(func():
		_detail_next.text = "세부 스킬 확정 후\n강화가 열립니다."
	)
	card.add_child(up_btn)


func _build_quickslot_bar() -> void:
	var banner := TextureRect.new()
	banner.texture = Style.tex("banner_quickslot_title")
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.position = Vector2(368, 474)
	banner.size = Vector2(276, 36)
	_win.add_child(banner)

	var bl := Style.make_display_label("메인화면 스킬 등록 (최대 5개)", 15, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER)
	bl.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.add_child(bl)

	_slot_icons.clear()
	_slot_frames.clear()
	for i in 5:
		var sf := TextureButton.new()
		sf.texture_normal = Style.tex("slot_quickskill_frame")
		sf.ignore_texture_size = true
		sf.stretch_mode = TextureButton.STRETCH_SCALE
		sf.position = Vector2(376 + i * 76, 520)
		sf.size = Vector2(70, 88)
		sf.focus_mode = Control.FOCUS_NONE
		sf.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx := i
		sf.pressed.connect(func():
			_selected_slot = idx
			_refresh_quickslots()
		)
		_win.add_child(sf)
		_slot_frames.append(sf)

		var sl := Style.make_bangers_label("SLOT %d" % (i + 1), 13, Style.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER)
		sl.position = Vector2(6, -15)
		sl.size = Vector2(58, 18)
		sf.add_child(sl)

		var ic := TextureRect.new()
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.position = Vector2(16, 20)
		ic.size = Vector2(38, 38)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sf.add_child(ic)
		_slot_icons.append(ic)

		var rm := Style.make_label("등록됨", 10, Style.WHITE, 3, HORIZONTAL_ALIGNMENT_CENTER)
		rm.name = "Status"
		rm.position = Vector2(6, 66)
		rm.size = Vector2(56, 16)
		sf.add_child(rm)

	var reg_btn := Style.make_comic_button("btn_comic_blue", "퀵슬롯 등록", Vector2(158, 52), 19, Style.WHITE, 5)
	reg_btn.position = Vector2(778, 540)
	reg_btn.pressed.connect(func():
		_quickslots[_selected_slot] = _selected_node_id
		_refresh_quickslots()
	)
	_win.add_child(reg_btn)

	var clr_btn := Style.make_comic_button("btn_comic_red", "해제", Vector2(128, 52), 19, Style.WHITE, 5)
	clr_btn.position = Vector2(946, 540)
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
		btn.position.y = 28 if key == _active_tab else 34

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
	wrap.position = nd.pos - Vector2(34, 30)
	wrap.size = Vector2(68, 92)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var btn := TextureButton.new()
	btn.texture_normal = Style.tex(tex_name)
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.position = Vector2(4, 0)
	btn.size = Vector2(60, 60)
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
		ic.position = Vector2(13, 13)
		ic.size = Vector2(34, 34)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.modulate = Color(0.55, 0.55, 0.62) if is_locked else Color.WHITE
		btn.add_child(ic)

	# 글자 뒤에 크림색 띠를 깔아 연결선이 글자를 가로지르지 않게 보호
	var pill := ColorRect.new()
	pill.color = Color(0.985, 0.96, 0.895, 0.94)
	pill.position = Vector2(-10, 58)
	pill.size = Vector2(88, 30)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(pill)

	var nm := Style.make_label(nd.name, 11, Style.INK, 0, HORIZONTAL_ALIGNMENT_CENTER, 0)
	nm.position = Vector2(-12, 58)
	nm.size = Vector2(92, 16)
	wrap.add_child(nm)

	var lv := Style.make_label("Lv.%d/%d" % [nd.lv, nd.max], 10, Style.SUB_INK, 0, HORIZONTAL_ALIGNMENT_CENTER, 0)
	lv.position = Vector2(-10, 73)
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
			var p1 := a + dir * 30.0
			var p2 := b - dir * 33.0
			var unlocked: bool = nd.state != "locked"
			var col := Color(0.95, 0.72, 0.25) if unlocked else Color(0.58, 0.60, 0.64)
			_tree_lines.draw_line(p1, p2, Style.INK, 7.0, true)
			_tree_lines.draw_line(p1, p2, col, 3.2, true)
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
	_detail_title.text = "%s [Lv.%d/%d]" % [nd.name, nd.lv, nd.max]
	_detail_tag.text = str(nd.type).to_upper()
	_detail_meta.text = "쿨타임: 미정 · 소모 SP: 미정"
	_detail_desc.text = "세부 스킬 효과와 계수는 기획 확정 후 반영됩니다.\n(%s 파트 골격 노드)" % _active_tab.to_upper()
	_detail_next.text = "다음 레벨 (Lv.%d)\n필요 포인트: 1" % mini(int(nd.lv) + 1, int(nd.max))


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
