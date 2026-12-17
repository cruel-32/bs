extends ColorRect

const Toon := preload("res://scripts/ui/toon.gd")
const BOX := preload("res://assets/ui/toon/dialogue_box_template.svg")
const HERO := preload("res://assets/ui/hud/char_kimjinah_portrait.png")

var player: Node
var _panel := Control.new()
var _line := Label.new()
var _confirming := false
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	color = Color(0.025, 0.02, 0.04, 0.68)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(PRESET_CENTER)
	_panel.draw.connect(_paint)
	_line.position = Vector2(-245, 78)
	_line.size = Vector2(545, 88)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.add_theme_font_size_override("font_size", 21)
	_line.add_theme_color_override("font_color", Toon.INK)
	_line.text = "공격 버튼을 누른 채 원하는 방향으로 밀어 봐.\n키보드로는 J를 누른 채 방향키를 입력하면 돼!"
	_panel.add_child(_line)
	_line.visible_ratio = 0
	create_tween().tween_property(_line, "visible_ratio", 1.0, 1.6)
	_button("닫기", -232, Toon.BLUE, _close)
	_button("다음  ▶", 62, Toon.GOLD, _next).grab_focus()


func _button(title: String, x: float, fill: Color, action: Callable) -> Button:
	var button := Button.new()
	Toon.button(button, fill, 20)
	button.text = title
	button.position = Vector2(x, 184)
	button.size = Vector2(170, 46)
	button.pressed.connect(action)
	_panel.add_child(button)
	return button


func _next() -> void:
	if _confirming:
		_close()
		player.spawn_goblin()
		return
	_confirming = true
	_line.hide()
	_panel.get_child(1).text = "취소"
	_panel.get_child(2).text = "소환하기"
	_panel.queue_redraw()


func _paint() -> void:
	var font := get_theme_default_font()
	if _confirming:
		Toon.plate(_panel, Rect2(-285, -141, 570, 397), Toon.PAPER, 16, true)
		_panel.draw_texture_rect(Toon.BURST, Rect2(-121, -285, 242, 242), false)
		_panel.draw_string_outline(font, Vector2(-190, -150), "시험 전투", HORIZONTAL_ALIGNMENT_CENTER, 380, 40, 12, Toon.INK)
		_panel.draw_string(font, Vector2(-190, -150), "시험 전투", HORIZONTAL_ALIGNMENT_CENTER, 380, 40, Toon.PAPER)
		_panel.draw_string(font, Vector2(-250, 20), "고블린을 한 마리 소환할까요?", HORIZONTAL_ALIGNMENT_CENTER, 500, 28, Toon.INK)
		Toon.plate(_panel, Rect2(-178, 64, 356, 54), Toon.GOLD)
		_panel.draw_string(font, Vector2(-170, 99), "지금까지 %d마리 처치" % player.combat.kills, HORIZONTAL_ALIGNMENT_CENTER, 340, 21, Toon.INK)
	else:
		var portrait := HERO.get_size() * (360.0 / HERO.get_height())
		_panel.draw_texture_rect(HERO, Rect2(Vector2(-330, -294), portrait), false)
		_panel.draw_texture_rect(BOX, Rect2(-340, -10, 740, 276), false)
		Toon.plate(_panel, Rect2(-284, -5, 174, 53), Toon.GOLD, 10, true)
		_panel.draw_string(font, Vector2(-256, 31), "김진아", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Toon.INK)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Input.mouse_mode = _mouse_mode
	get_tree().paused = false
	queue_free()
