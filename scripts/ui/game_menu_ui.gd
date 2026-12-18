extends Control
## 통합 "메뉴" 팝업 UI (스킬 트리 / 가방·보구 / 조작 모드 전환 / 닫기)
## docs/hero_toon_ui.md 의 히어로툰 스타일을 따른다.

signal closed
signal open_skill_tree_requested
signal open_inventory_requested

const Style := preload("res://scripts/ui/comic_ui_style.gd")

var player: Node = null
var _mode_btn: TextureButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func open_panel() -> void:
	visible = true
	_refresh_mode_label()


func close_panel() -> void:
	visible = false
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

	var win := Control.new()
	win.custom_minimum_size = Vector2(460, 440)
	win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(win)

	var panel := Style.make_panel("panel_main_frame", 28)
	panel.position = Vector2(20, 46)
	panel.size = Vector2(420, 376)
	win.add_child(panel)

	var burst := TextureRect.new()
	burst.texture = Style.tex("badge_starburst")
	burst.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	burst.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	burst.position = Vector2(106, -12)
	burst.size = Vector2(248, 120)
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win.add_child(burst)

	var title := Style.make_display_label("메뉴", 42, Style.WHITE, 10, HORIZONTAL_ALIGNMENT_CENTER)
	title.position = Vector2(130, 18)
	title.size = Vector2(200, 56)
	title.rotation = deg_to_rad(-3.0)
	win.add_child(title)

	var close_btn := Style.make_icon_button("btn_close_comic", Vector2(48, 48), "닫기 (Esc)")
	close_btn.position = Vector2(404, 24)
	close_btn.pressed.connect(close_panel)
	win.add_child(close_btn)

	var btn_w := Vector2(336, 58)
	var skill_btn := Style.make_comic_button("btn_comic_yellow", "스킬 트리  (U)", btn_w, 22, Style.INK, 0)
	skill_btn.position = Vector2(62, 118)
	skill_btn.pressed.connect(func():
		visible = false
		open_skill_tree_requested.emit()
	)
	win.add_child(skill_btn)

	var inv_btn := Style.make_comic_button("btn_comic_blue", "가방 · 보구  (I)", btn_w, 22, Style.WHITE, 6)
	inv_btn.position = Vector2(62, 190)
	inv_btn.pressed.connect(func():
		visible = false
		open_inventory_requested.emit()
	)
	win.add_child(inv_btn)

	_mode_btn = Style.make_comic_button("btn_comic_cream", "조작 모드: 키보드+마우스", btn_w, 18, Style.INK, 0)
	_mode_btn.position = Vector2(62, 262)
	_mode_btn.pressed.connect(func():
		if player != null and player.has_method("set_keyboard_mode"):
			player.set_keyboard_mode(not bool(player.keyboard_mode))
			_refresh_mode_label()
	)
	win.add_child(_mode_btn)

	var back_btn := Style.make_comic_button("btn_comic_red", "닫기  (Esc)", btn_w, 20, Style.WHITE, 6)
	back_btn.position = Vector2(62, 334)
	back_btn.pressed.connect(close_panel)
	win.add_child(back_btn)


func _refresh_mode_label() -> void:
	if _mode_btn == null or player == null:
		return
	var lbl: Label = _mode_btn.get_node("Label")
	lbl.text = "조작 모드: 키보드 (쿼터뷰)" if bool(player.keyboard_mode) else "조작 모드: 키보드+마우스"
