extends ColorRect

const Toon := preload("res://scripts/ui/toon.gd")
const BOX := preload("res://assets/ui/toon/dlg_speech_box_empty.png")
const HERO := preload("res://assets/ui/hud/char_kimjinah_portrait.png")
const HEADER := preload("res://assets/ui/toon/pop_starburst_header_empty.png")
const PANEL := preload("res://assets/ui/toon/pop_modal_panel_empty.png")
const ARROW := preload("res://assets/ui/toon/dlg_next_arrow.png")
const SKIP := preload("res://assets/ui/toon/dlg_btn_skip_empty.png")
# 원본의 두 버튼 파일명은 실제 색상과 반대다.
const CANCEL := preload("res://assets/ui/toon/pop_btn_yellow_empty.png")
const ACCEPT := preload("res://assets/ui/toon/pop_btn_cyan_empty.png")

var player: Node
var _panel := Control.new()
var _line := Label.new()
var _back := Button.new()
var _forward := Button.new()
var _confirming := false
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	color = Color(0.025, 0.02, 0.04, 0.24)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(PRESET_CENTER)
	_panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	_line.position = Vector2(-454, 184)
	_line.size = Vector2(872, 120)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.add_theme_font_size_override("font_size", 32)
	_line.add_theme_color_override("font_color", Toon.INK)
	_line.add_theme_constant_override("outline_size", 2)
	_line.add_theme_color_override("font_outline_color", Toon.INK)
	_line.text = "잠깐, 야근단 고블린들이 벌써 초원까지 내려왔잖아?\n오늘 안에 퇴근하려면 서둘러 정리해야겠어!"
	_panel.add_child(_line)
	_line.visible_ratio = 0
	create_tween().tween_property(_line, "visible_ratio", 1.0, 1.6)
	_panel.add_child(_back)
	_panel.add_child(_forward)
	_back.pressed.connect(_close)
	_forward.pressed.connect(_next)
	_button(_back, "SKIP ▶", SKIP, Rect2(384, 61, 160, 68), 24)
	_button(_forward, "", ARROW, Rect2(423, 244, 68, 68), 16)
	_forward.tooltip_text = "다음"
	_forward.grab_focus()


func _fit() -> void:
	_panel.scale = Vector2.ONE * minf(size.x / 1280.0, size.y / 720.0)


func _button(b: Button, title: String, art: Texture2D, rect: Rect2, fs: int) -> void:
	b.text = title
	b.focus_mode = FOCUS_ALL
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_constant_override("outline_size", 7)
	b.add_theme_color_override("font_outline_color", Toon.INK)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxTexture.new()
		box.texture = art
		if state == "pressed" or state == "hover_pressed":
			box.modulate_color = Color(0.72, 0.72, 0.72)
		elif state == "focus":
			box.modulate_color = Color(1.18, 1.18, 1.18, 0.45)
		elif state == "hover":
			box.modulate_color = Color(1.2, 1.2, 1.2)
		b.add_theme_stylebox_override(state, box)
		b.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", Color.WHITE)
	b.position = rect.position
	b.size = rect.size


func _next() -> void:
	if is_queued_for_deletion():
		return
	if _confirming:
		_close()
		player.spawn_goblin()
		return
	_confirming = true
	color.a = 0.6
	_line.hide()
	_button(_back, "취소", CANCEL, Rect2(-284, 163, 284, 119), 38)
	_button(_forward, "확인", ACCEPT, Rect2(0, 159, 284, 119), 38)
	_forward.tooltip_text = "고블린 소환"
	_panel.queue_redraw()


func _title(y: float, title: String, fs: int, fill: Color, stroke: int) -> void:
	var font := get_theme_default_font()
	_panel.draw_string_outline(font, Vector2(-340, y), title, HORIZONTAL_ALIGNMENT_CENTER, 680, fs, stroke, Toon.INK)
	_panel.draw_string(font, Vector2(-340, y), title, HORIZONTAL_ALIGNMENT_CENTER, 680, fs, fill)


func _paint() -> void:
	if _confirming:
		_panel.draw_texture_rect(PANEL, Rect2(-405, -226, 810, 493), false)
		_panel.draw_texture_rect(HEADER, Rect2(-241, -307, 482, 230), false)
		_title(-177, "퀘스트 알림!", 51, Color.WHITE, 12)
		_title(-27, "고블린 야근단 토벌 작전", 41, Toon.INK, 3)
		_title(28, "고블린을 한 마리 소환할까요?", 37, Toon.INK, 2)
		Toon.plate(_panel, Rect2(-224, 66, 464, 66), Toon.GOLD, 12, true)
		_panel.draw_texture_rect(preload("res://assets/ui/hud/icon_skill_kick.png"), Rect2(-255, 53, 94, 94), false)
		_title(110, "현재 %d마리 처치" % player.combat.kills, 28, Toon.INK, 2)
	else:
		var portrait := HERO.get_size() * (552.0 / HERO.get_height())
		_panel.draw_texture_rect(HERO, Rect2(Vector2(-526, -330), portrait), false)
		# 상단 말풍선만 사용하고 아래의 예비 이름표와 버튼은 제외한다.
		_panel.draw_texture_rect_region(BOX, Rect2(-578, 84, 1140, 264), Rect2(0, 0, 2420, 565))
		_panel.draw_string_outline(get_theme_default_font(), Vector2(-452, 150), "김진아", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 9, Toon.INK)
		_panel.draw_string(get_theme_default_font(), Vector2(-452, 150), "김진아", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.WHITE)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	if is_queued_for_deletion():
		return
	Input.mouse_mode = _mouse_mode
	get_tree().paused = false
	queue_free()
