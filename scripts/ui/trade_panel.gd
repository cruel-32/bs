extends ColorRect

const Toon := preload("res://scripts/ui/toon.gd")
var bag
var panel := Control.new()
var note := "길목의 고블린을 쓰러뜨리면 금화 3개를 받아요."
var buy := Button.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	color = Color(0.04,0.03,0.08,0.68)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.size = Vector2(582,310)
	panel.position -= panel.size*0.5
	panel.draw.connect(_paint)
	var leave := Button.new()
	for button in [leave,buy]:
		panel.add_child(button)
		button.size = Vector2(202,60)
		button.focus_mode = Control.FOCUS_NONE
	leave.position = Vector2(60,243)
	leave.text = "나가기"
	Toon.button(leave,Toon.BLUE,25)
	leave.pressed.connect(close)
	buy.position = Vector2(318,243)
	buy.text = "구매   %d G" % bag.PRICE
	Toon.button(buy,Toon.GOLD,25)
	buy.pressed.connect(func():
		note = bag.purchase()
		panel.queue_redraw())
	get_tree().paused = true


func _paint() -> void:
	Toon.plate(panel,Rect2(0,0,582,280),Color("#fff4d8"),14)
	Toon.plate(panel,Rect2(24,-22,256,63),Toon.GOLD,12)
	panel.draw_string(Toon.DISPLAY,Vector2(52,21),"리아의 노점",0,-1,34,Toon.INK)
	panel.draw_string(Toon.BODY,Vector2(42,85),"소지금  %d G     •     보유 포션  %d개" % [bag.gold,bag.potions],0,-1,20,Toon.INK)
	panel.draw_string(Toon.DISPLAY,Vector2(42,146),"회복 포션   HP +%d" % bag.HEAL,0,-1,38,Color("#9b2836"))
	panel.draw_string(Toon.BODY,Vector2(42,202),note,0,-1,19,Toon.INK)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	get_tree().paused = false
	queue_free()
