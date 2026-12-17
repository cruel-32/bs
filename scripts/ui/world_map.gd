extends Control

const Toon := preload("res://scripts/ui/toon.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const AREA := Rect2(32,90,528,528)
var atlas
var player_pos: Vector2
var sheet := Control.new()
var selected := -1
var focus := Vector2.ZERO
var span := Terrain.HALF*2.0
var rows: Array[Button] = []
var location: Button
var overview: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)
	sheet.size = Vector2(1024,652)
	sheet.draw.connect(_paint)
	sheet.gui_input.connect(_pick)
	resized.connect(_fit)
	_fit()
	_button("닫기",Vector2(896,18),Vector2(96,46),Toon.RED,close)
	overview = _button("전체",Vector2(340,24),Vector2(94,44),Toon.GOLD,show_all)
	location = _button("내 위치",Vector2(440,24),Vector2(120,44),Toon.BLUE,zoom.bind(player_pos))
	for i in atlas.points.size():
		var row := _button("",Vector2(590,93+i*40),Vector2(398,37),Toon.PAPER,select.bind(i))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		rows.append(row)
	show_all()
	get_tree().paused = true


func _fit() -> void:
	sheet.scale = Vector2.ONE*minf(size.x/1060,size.y/688)
	sheet.position = (size-sheet.size*sheet.scale)*0.5


func _button(title: String, at: Vector2, dims: Vector2, tint: Color, action: Callable) -> Button:
	var button := Button.new()
	Toon.button(button,tint,17)
	button.text = title
	button.position = at
	button.size = dims
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	sheet.add_child(button)
	return button


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.02,0.04,0.06,0.83))


func _project(pos: Vector2) -> Vector2:
	return AREA.get_center()+(pos-focus)*AREA.size.x/span


func _paint() -> void:
	var font := Toon.BODY
	sheet.draw_rect(Rect2(Vector2(7,8),sheet.size),Toon.INK)
	sheet.draw_rect(Rect2(Vector2.ZERO,sheet.size),Color("#fff2cf"))
	sheet.draw_rect(Rect2(Vector2.ZERO,sheet.size),Toon.INK,false,6)
	sheet.draw_string(Toon.DISPLAY,Vector2(32,61),"세계 지도",0,-1,43,Toon.INK)
	sheet.draw_string(font,Vector2(590,56),"탐험 기록    %d / %d" % [atlas.discovered.size(),rows.size()],0,-1,26,Toon.INK)
	var uv := (focus+Vector2.ONE*(Terrain.HALF-span/2))/Terrain.FAR_STEP
	sheet.draw_texture_rect_region(atlas.texture,AREA,Rect2(uv,Vector2.ONE*span/Terrain.FAR_STEP))
	for i in 7:
		var step := (i+1)*66
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			var a: Vector2 = AREA.position+axis*step
			sheet.draw_line(a,a+(Vector2.ONE-axis)*528,Color(0,0,0,0.14),1)
	sheet.draw_rect(AREA,Toon.INK,false,5)
	for path in preload("res://scripts/world/roads.gd").PATHS:
		var chunks := Geometry2D.intersect_polyline_with_polygon(PackedVector2Array(path),PackedVector2Array([
			focus+Vector2(-1,-1)*span/2,focus+Vector2(1,-1)*span/2,focus+Vector2(1,1)*span/2,focus+Vector2(-1,1)*span/2]))
		for chunk in chunks:
			var line := PackedVector2Array()
			for point in chunk:
				line.append(_project(point))
			if line.size() > 1:
				sheet.draw_polyline(line,Color("#785031"),4,true)
				sheet.draw_polyline(line,Color("#ffdd91"),2,true)
	var village := _project(Terrain.VILLAGE)
	if span < 1000 and AREA.grow(-25).has_point(village) and AREA.has_point(_project(Vector2.ZERO)):
		sheet.draw_line(village,_project(Vector2.ZERO),Color("#b28451"),5)
		sheet.draw_circle(village,21,Color("#d4b474"))
	var lake := _project(Terrain.LAKE)
	if AREA.grow(-34).has_point(lake):
		sheet.draw_circle(lake,maxf(3.0,25*528/span),Color("#37abc8"))
		if span < 1000:
			sheet.draw_line(lake-Vector2(33,0),lake+Vector2(33,0),Color("#734731"),4)
	for i in rows.size():
		var p := _project(atlas.points[i])
		if not AREA.has_point(p):
			continue
		var known: bool = atlas.discovered.has(atlas.IDS[i])
		if span > 1000 and i < 4:
			continue
		sheet.draw_circle(p,14,Toon.INK)
		sheet.draw_circle(p,11,Toon.GOLD if known else Toon.PAPER)
		sheet.draw_string(font,p+Vector2(-11,5),str(i+1),HORIZONTAL_ALIGNMENT_CENTER,22,14,Toon.INK)
		if selected == i:
			sheet.draw_arc(p,19,0,TAU,36,Toon.RED,4)
	if span > 1000:
		var center := _project(Vector2.ZERO)
		sheet.draw_circle(center,14,Toon.INK)
		sheet.draw_string(font,center+Vector2(-46,-20),"중앙 초원",HORIZONTAL_ALIGNMENT_CENTER,92,17,Toon.INK)
	var me := _project(player_pos)
	if AREA.has_point(me):
		sheet.draw_circle(me,10,Toon.INK)
		sheet.draw_circle(me,7,Toon.BLUE)
		sheet.draw_circle(me,3,Color.WHITE)
	sheet.draw_string(font,Vector2(46,117),"▲ 북",0,-1,18,Toon.INK)
	sheet.draw_string(font,Vector2(46,600),"%d m" % int(span/8),0,-1,16,Toon.INK)
	sheet.draw_line(Vector2(46,608),Vector2(112,608),Toon.INK,4)
	sheet.draw_string(font,Vector2(590,599),"내 위치   X %.0f    Z %.0f" % [player_pos.x,player_pos.y],0,-1,18,Toon.INK)
	var hint := "목록에서 장소를 선택하면 확대됩니다"
	if selected >= 0:
		var dest: Vector2 = atlas.points[selected]
		hint = "선택 위치   X %.0f    Z %.0f" % [dest.x,dest.y]
	if atlas.save_failed:
		hint = "발견 기록을 저장하지 못했습니다"
	sheet.draw_string(font,Vector2(590,626),hint,0,-1,17,Toon.INK)


func _refresh() -> void:
	for i in rows.size():
		var known: bool = atlas.discovered.has(atlas.IDS[i])
		var title: String = atlas.TITLES[i] if known else "미발견"
		var offset: Vector2 = atlas.points[i]-player_pos
		var direction: String = ["동","남동","남","남서","서","북서","북","북동"][posmod(roundi(offset.angle()*4/PI),8)]
		var bearing := "도착" if offset.length() < 22 else "%s쪽  %.0f m" % [direction,offset.length()]
		rows[i].text = "  %02d    %s    ·    %s" % [i+1,title,bearing]
		rows[i].self_modulate = Toon.GOLD if selected == i else Color.WHITE
	sheet.queue_redraw()


func show_all() -> void:
	span = Terrain.HALF*2.0
	focus = Vector2.ZERO
	selected = -1
	_refresh()


func zoom(at: Vector2) -> void:
	span = 512
	var limit := Vector2.ONE*(Terrain.HALF-span/2)
	focus = at.clamp(-limit,limit)
	selected = -1
	_refresh()


func select(index: int) -> void:
	zoom(atlas.points[index])
	selected = index
	_refresh()


func _pick(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and AREA.has_point(event.position):
		for i in rows.size():
			if span > 1000 and i < 4:
				continue
			if event.position.distance_to(_project(atlas.points[i])) < 18:
				select(i)
				return
		zoom(focus+(event.position-AREA.get_center())*span/AREA.size.x)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_M,KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	get_tree().paused = false
	queue_free()
