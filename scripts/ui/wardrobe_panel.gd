extends VBoxContainer
## 왼쪽 위 복장 패널 (Atelier 캐릭터용, 마우스·터치 모두)
##   1줄: 복장 (기본(속옷) / 오피스 / 스포츠 / 액티브)
##   2줄: 보기 (전체 / 옷만) · 안경 켜고 끄기 · 파츠 목록 펼치기
##   3줄: 자세 (T포즈 / A포즈, 다시 누르면 평소 움직임)
##   파츠 목록: 지금 보일 수 있는 메시를 분류별 체크박스로 하나씩 켜고 끔 (모두 켜기 버튼)
## 마우스가 잠겨 있으면 Esc 로 풀고 누른다.

var atelier: RefCounted          ## AtelierGirl
var on_outfit: Callable          ## 복장 버튼을 눌렀을 때 player.set_outfit(i)
var model: Node3D                ## VrmGirl (T·A 포즈 버튼)

var _outfit_buttons: Array[Button] = []
var _all_btn: Button
var _clothes_btn: Button
var _glasses_btn: Button
var _parts_btn: Button
var _t_btn: Button
var _a_btn: Button
var _parts_box: PanelContainer
var _parts_list: VBoxContainer
var _font_size := 19


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var row1 := _row()
	row1.add_child(_title("복장 (O)"))
	for i in atelier.OUTFITS.size():
		var b := _button(String(atelier.OUTFITS[i][0]), 118)
		b.pressed.connect(func(): on_outfit.call(i))
		row1.add_child(b)
		_outfit_buttons.append(b)

	var row2 := _row()
	row2.add_child(_title("보기"))
	_all_btn = _button("전체", 76)
	_all_btn.pressed.connect(_set_clothes_only.bind(false))
	row2.add_child(_all_btn)
	_clothes_btn = _button("옷만", 76)
	_clothes_btn.pressed.connect(_set_clothes_only.bind(true))
	row2.add_child(_clothes_btn)
	_glasses_btn = _button("안경", 76)
	_glasses_btn.pressed.connect(_toggle_glasses)
	row2.add_child(_glasses_btn)
	_parts_btn = _button("파츠 ▾", 96)
	_parts_btn.pressed.connect(_toggle_parts)
	row2.add_child(_parts_btn)

	var row3 := _row()
	row3.add_child(_title("자세"))
	_t_btn = _button("T포즈", 96)
	_t_btn.pressed.connect(_set_pose.bind("T"))
	row3.add_child(_t_btn)
	_a_btn = _button("A포즈", 96)
	_a_btn.pressed.connect(_set_pose.bind("A"))
	row3.add_child(_a_btn)

	_parts_box = PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.12, 0.78)
	bg.set_corner_radius_all(8)
	bg.content_margin_left = 12
	bg.content_margin_right = 12
	bg.content_margin_top = 8
	bg.content_margin_bottom = 8
	_parts_box.add_theme_stylebox_override("panel", bg)
	_parts_box.visible = false
	add_child(_parts_box)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(430, 0)
	_parts_box.add_child(scroll)
	_parts_list = VBoxContainer.new()
	_parts_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_parts_list)
	get_viewport().size_changed.connect(_fit_height)
	refresh()


## 상태가 바뀌면 버튼 표시와 파츠 목록을 다시 그림
func refresh() -> void:
	for i in _outfit_buttons.size():
		_outfit_buttons[i].set_pressed_no_signal(i == atelier.outfit)
	_all_btn.set_pressed_no_signal(not atelier.clothes_only)
	_clothes_btn.set_pressed_no_signal(atelier.clothes_only)
	_glasses_btn.set_pressed_no_signal(atelier.glasses)
	_glasses_btn.disabled = atelier.clothes_only
	_parts_btn.set_pressed_no_signal(_parts_box.visible)
	var sp: String = model.get("static_pose") if model and "static_pose" in model else ""
	_t_btn.set_pressed_no_signal(sp == "T")
	_a_btn.set_pressed_no_signal(sp == "A")
	_parts_btn.text = "파츠 ▴" if _parts_box.visible else "파츠 ▾"
	if _parts_box.visible:
		_fill_parts()


func _fill_parts() -> void:
	for c in _parts_list.get_children():
		c.queue_free()
	var head := HBoxContainer.new()
	var info := Label.new()
	info.text = "파츠별로 보기"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_font_size_override("font_size", 17)
	head.add_child(info)
	var all_on := Button.new()
	all_on.text = "모두 켜기"
	all_on.focus_mode = Control.FOCUS_NONE
	all_on.add_theme_font_size_override("font_size", 16)
	all_on.pressed.connect(func():
		atelier.hidden.clear()
		atelier.apply()
		refresh())
	head.add_child(all_on)
	_parts_list.add_child(head)
	for g in atelier.part_list():
		var gl := Label.new()
		gl.text = String(g[0])
		gl.add_theme_font_size_override("font_size", 16)
		gl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
		_parts_list.add_child(gl)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 10)
		_parts_list.add_child(grid)
		for n: String in g[1]:
			var cb := CheckBox.new()
			cb.text = atelier.part_name(n)
			cb.focus_mode = Control.FOCUS_NONE
			cb.add_theme_font_size_override("font_size", 16)
			cb.button_pressed = not atelier.hidden.has(n)
			cb.toggled.connect(func(on: bool):
				if on:
					atelier.hidden.erase(n)
				else:
					atelier.hidden[n] = true
				atelier.apply())
			grid.add_child(cb)
	_fit_height()


## 파츠 목록은 화면 높이를 넘지 않게 (넘으면 스크롤)
func _fit_height() -> void:
	if _parts_box == null or not _parts_box.visible:
		return
	var scroll := _parts_box.get_child(0) as ScrollContainer
	var want := _parts_list.get_combined_minimum_size().y
	var room := get_viewport_rect().size.y - global_position.y - 120.0
	scroll.custom_minimum_size.y = clampf(want, 60.0, maxf(room, 60.0))


func _set_clothes_only(on: bool) -> void:
	atelier.clothes_only = on
	atelier.apply()
	refresh()


func _toggle_glasses() -> void:
	atelier.glasses = not atelier.glasses
	atelier.apply()
	refresh()


## 같은 자세 버튼을 다시 누르면 평소 움직임으로
func _set_pose(p: String) -> void:
	if model and "static_pose" in model:
		model.static_pose = "" if model.static_pose == p else p
	refresh()


func _toggle_parts() -> void:
	_parts_box.visible = not _parts_box.visible
	refresh()


func _row() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	add_child(r)
	return r


func _title(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.custom_minimum_size.x = 82
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _button(t: String, w: float) -> Button:
	var b := Button.new()
	b.text = t
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, 44)
	b.add_theme_font_size_override("font_size", _font_size)
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.82, 0.3))   # 켜진 것은 노란 글씨
	return b
