extends Node3D
## 서쪽 바람꽃 마을. 반복되는 건축 부재는 필드의 MultiMesh 배치기를 공유한다.
const Terrain := preload("res://scripts/world/terrain.gd")
const Toon := preload("res://scripts/ui/toon.gd")
const WOOD := Color("#643931")
const PLASTER := Color("#ffe3af")
const STONE := Color("#857e88")
const GOLD := Color("#ffc05c")
const TEAL := Color("#277384")
const RED := Color("#a33837")
const CENTER := Vector3(-46, 0, 0)
var field: Node
var cube := BoxMesh.new()
var cone := CylinderMesh.new()
var materials := {}
var spots := {}
var nearest := ""
var lamp := OmniLight3D.new()
var bulb := MeshInstance3D.new()
var prompt := Button.new()
var stats := Label.new()
var message := Label.new()
var remaining := 0.0
var sample_time := 0.0
var frames := 0
var worst := 0.0
var previous_tick := 0


func _ready() -> void:
	field = get_parent()
	cone.radial_segments = 8
	cone.top_radius = 0
	cone.bottom_radius = 0.5
	cone.height = 1
	_village()
	_camp()
	field._flush_scenery()
	_wilds()
	field._flush_scenery(92.0)
	_interface()
	_notify("서쪽 흙길을 따라가면 바람꽃 마을이 나와요.", 7)


func _part(position_: Vector3, dimensions: Vector3, color: Color, rotation_ := Vector3.ZERO, mesh: Mesh = cube) -> void:
	if not materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.94
		materials[color] = mat
	var basis_ := Basis.from_euler(rotation_) * Basis.from_scale(dimensions)
	field._add_scenery(mesh, materials[color], Transform3D(basis_, position_))


func _solid(at: Vector3, dimensions: Vector3, layer := 2) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = at
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


func _house(at: Vector3, yaw: float, roof: Color) -> void:
	var axes := Basis(Vector3.UP, yaw)
	var box := func(local: Vector3, dims: Vector3, color: Color, tilt := 0.0):
		_part(at + axes * local, dims, color, Vector3(0,yaw,tilt))
	_solid(at + Vector3.UP * 2.5, (axes * Vector3(6,5,5)).abs())
	box.call(Vector3(0,1.9,0), Vector3(6,3.8,5), PLASTER)
	box.call(Vector3(0,0.3,0), Vector3(6.3,0.65,5.3), STONE)
	for y in [0.7, 3.45]:
		box.call(Vector3(0,y,0), Vector3(6.2,0.19,5.2), WOOD)
	for i in 10:
		box.call(Vector3(0,3.9+i*0.25,0), Vector3(6.0-i*0.58,0.28,4.99), PLASTER)
	for side in [-1,1]:
		for x in [-2.9,-0.83,0.83,2.9]:
			box.call(Vector3(x,2,side*2.5), Vector3(0.17,4,0.2), WOOD)
		box.call(Vector3(side*1.78,5.0,0), Vector3(4.95,0.35,6.3), WOOD, -side*0.73)
		for i in 6:
			box.call(Vector3(side*(0.34+i*0.6),6.55-i*0.54,0), Vector3(0.99,0.32,6.12), roof, -side*0.66)
		box.call(Vector3(side*1.85,2,2.56), Vector3(1.28,1.52,0.16), WOOD)
		box.call(Vector3(side*1.85,2,2.66), Vector3(1.04,1.26,0.06), GOLD)
		box.call(Vector3(side*1.85,2,2.71), Vector3(0.1,1.3,0.06), WOOD)
		box.call(Vector3(side*1.85,2,2.71), Vector3(1.1,0.1,0.06), WOOD)
		box.call(Vector3(side*1.85,1.24,2.72), Vector3(1.5,0.18,0.4), roof)
		box.call(Vector3(side*1.5,4.44,2.56), Vector3(0.18,2.3,0.12), WOOD, -side*0.8)
	box.call(Vector3(0,1.25,2.63), Vector3(1.5,2.5,0.15), WOOD)
	box.call(Vector3(0.48,1.1,2.76), Vector3.ONE*0.16, GOLD)
	box.call(Vector3(0,4.64,2.59), Vector3(1,1,0.12), WOOD, PI/4)
	box.call(Vector3(0,4.64,2.67), Vector3(0.72,0.72,0.1), GOLD, PI/4)
	box.call(Vector3(-1.6,5.9,-1), Vector3(0.77,3,0.77), STONE)
	box.call(Vector3(-1.6,7.45,-1), Vector3(1,0.3,1), WOOD)


func _village() -> void:
	for side in [-1,1]:
		for x in [-8, 3, 13]:
			_house(CENTER + Vector3(x,0,side*10), PI if side == 1 else 0.0, TEAL if x == 3 else RED)
	_house(CENTER + Vector3(-15,0,0), PI/2, TEAL)
	var tower := CENTER + Vector3(-15,0,-6)
	_solid(tower + Vector3.UP*5, Vector3(4,10,4))
	_part(tower + Vector3.UP*5, Vector3(4,10,4), PLASTER)
	for y in [1,7,10]:
		_part(tower + Vector3.UP*y, Vector3(4.6,0.5,4.6), WOOD)
	for side in [-1,1]:
		_part(tower + Vector3(2.02,8.5,side*0.8), Vector3(0.1,1.7,0.75), WOOD)
	_part(tower + Vector3.UP*13, Vector3(8,7,8), TEAL, Vector3.ZERO, cone)
	_part(tower + Vector3.UP*17, Vector3(0.13,3,0.13), WOOD)
	_part(tower + Vector3(1.15,18,0), Vector3(2.3,1,0.12), RED)
	var sign := Vector3(-10,0,1)
	spots["표지판 읽기"] = sign
	_part(sign + Vector3.UP, Vector3(0.19,2,0.19), WOOD)
	_part(sign + Vector3.UP*1.6, Vector3(2.4,0.6,0.23), WOOD)
	var text := Label3D.new()
	text.text = "← 바람꽃 마을"
	text.font = Toon.BODY
	text.font_size = 48
	text.pixel_size = 0.007
	text.position = sign + Vector3(0,1.6,0.13)
	add_child(text)
	var well := CENTER + Vector3(0,0,-2)
	spots["우물물 마시기"] = well
	_solid(well + Vector3.UP*0.5, Vector3(2.5,1,2.5))
	for i in 12:
		var a := TAU*i/12
		_part(well + Vector3(sin(a)*1.22,0.5,cos(a)*1.22), Vector3(0.65,1,0.38), STONE, Vector3(0,a,0))
	_part(well + Vector3.UP*0.8, Vector3(2.35,0.1,2.35), Color("#4aaccd"), Vector3.ZERO, cone)
	for side in [-1,1]:
		_part(well + Vector3(side*1.25,1.7,0), Vector3(0.18,3,0.18), WOOD)
		_part(well + Vector3(side*0.9,3.3,0), Vector3(2.2,0.22,2.7), RED, Vector3(0,0,-side*0.45))
	var post := CENTER + Vector3(9,0,3)
	spots["마법등 전환"] = post
	_part(post + Vector3.UP*1.2, Vector3(0.22,2.4,0.22), WOOD)
	_part(post + Vector3.UP*3.4, Vector3(1.2,0.9,1.2), TEAL, Vector3.ZERO, cone)
	bulb.mesh = BoxMesh.new()
	bulb.scale = Vector3(0.65,0.85,0.65)
	bulb.position = post + Vector3.UP*2.65
	bulb.material_override = StandardMaterial3D.new()
	add_child(bulb)
	lamp.position = bulb.position
	lamp.light_color = GOLD
	lamp.light_energy = 4
	lamp.omni_range = 7
	add_child(lamp)
	_light(true)


func _light(on: bool) -> void:
	lamp.visible = on
	var mat := bulb.material_override as StandardMaterial3D
	mat.albedo_color = GOLD if on else WOOD
	mat.emission_enabled = on
	mat.emission = GOLD


func _camp() -> void:
	var base := Vector3(Terrain.CAMP.x,0,Terrain.CAMP.y)
	for i in 3:
		var tent := base + Vector3((i-1)*5,0,-4+absf(i-1)*2)
		_part(tent + Vector3.UP*2, Vector3(5,4,5), RED, Vector3.ZERO, cone)
		_part(tent + Vector3(0,0.8,1.7), Vector3(1.3,1.6,1.3), WOOD)
		_solid(tent + Vector3.UP, Vector3(3,2,3))
	_part(base + Vector3.UP*0.6, Vector3(1.3,1.3,1.3), GOLD, Vector3.ZERO, cone)
	for i in 9:
		var a := TAU*i/9
		_part(base + Vector3(sin(a),0.2,cos(a)), Vector3(0.58,0.4,0.5), STONE, Vector3(0,a,0))
		var pos := base + Vector3((i-4)*4,0,-14-sin(a)*2)
		pos.y = field.terrain.get_height(pos.x,pos.z)
		var size := Vector3(4.3,14+5*cos(a),5)
		_part(pos, size, STONE)
		_solid(pos, size)


func _wilds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1734
	var pine := Color("#216658")
	for i in 90:
		var grove := Vector2(rng.randf_range(-390,390),rng.randf_range(-390,390))
		for j in 16:
			var p := grove + Vector2(rng.randf_range(-28,28),rng.randf_range(-28,28))
			if p.length() < 100 or p.distance_to(Terrain.CAMP) < 14 or p.distance_to(Terrain.LAKE) < 54:
				continue
			var root := Vector3(p.x,field.terrain.get_height(p.x,p.y),p.y)
			var h := rng.randf_range(4,10)
			_part(root + Vector3.UP*h*0.37, Vector3(h*0.6,h*0.82,h*0.6), pine, Vector3.ZERO, cone)
			_part(root + Vector3.UP*h*0.7, Vector3(h*0.43,h*0.68,h*0.43), pine, Vector3.ZERO, cone)
	var lake := Terrain.LAKE
	var water := CylinderMesh.new()
	water.height = 1
	_part(Vector3(lake.x,0,lake.y), Vector3(64,0.08,45), Color("#309db3"), Vector3.ZERO, water)
	_part(Vector3(lake.x,0.48,lake.y), Vector3(68,0.35,3.4), WOOD)
	_solid(Vector3(lake.x,0.48,lake.y), Vector3(68,0.35,3.4), 1)
	for side in [-1,1]:
		for i in range(-30,31,5):
			_part(Vector3(lake.x+i,1,lake.y+side*1.6), Vector3(0.23,2.6,0.23), WOOD)
		_part(Vector3(lake.x,1.86,lake.y+side*1.6), Vector3(62,0.14,0.14), WOOD)
	field._flush_scenery()
	for i in 85:
		var patch := Vector2(rng.randf_range(-61,61),rng.randf_range(-17,25))
		var color := [Color("#fff9c7"),Color("#ffbb35"),Color("#b695ff")][i%3] as Color
		for j in 12:
			var p := patch + Vector2(rng.randf_range(-2,2),rng.randf_range(-2,2))
			if field.terrain.is_path(p.x,p.y) or field.cave.blocks(p.x,p.y):
				continue
			var root := Vector3(p.x,field.terrain.get_height(p.x,p.y),p.y)
			_part(root + Vector3.UP*0.18, Vector3(0.025,0.37,0.025), pine)
			_part(root + Vector3.UP*0.37, Vector3(0.17,0.085,0.17), color, Vector3(0,i,0.25))


func _interface() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	var overlay := Control.new()
	layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_to_group("battle_overlay")
	for control in [prompt, stats, message]:
		overlay.add_child(control)
		control.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		control.add_theme_font_override("font", Toon.BODY)
		control.add_theme_constant_override("outline_size", 5)
		control.add_theme_color_override("font_outline_color", Toon.INK)
		if control is Label:
			control.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		control.hide()
	prompt.position += Vector2(-110,125)
	prompt.size = Vector2(220,48)
	prompt.focus_mode = Control.FOCUS_NONE
	prompt.pressed.connect(_use)
	message.position += Vector2(-270,-225)
	message.size = Vector2(540,34)
	stats.position += Vector2(-270,-311)
	stats.size = Vector2(540,58)
	stats.modulate = Toon.GOLD
	for label in [stats,message]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F3:
			stats.visible = not stats.visible
		elif event.physical_keycode == KEY_E and prompt.is_visible_in_tree():
			_use()


func _notify(text: String, seconds := 3.0) -> void:
	message.text = text
	message.show()
	remaining = seconds


func _use() -> void:
	match nearest:
		"표지판 읽기":
			_notify("서쪽 36m · 바람꽃 마을   /   북쪽 · 동굴   /   남동쪽 · 호수")
		"우물물 마시기":
			var combat = field.player.combat
			combat.hp = combat.MAX_HP
			combat.hp_changed.emit(combat.hp, combat.MAX_HP)
			_notify("맑은 샘물로 체력을 회복했다!")
		"마법등 전환":
			_light(not lamp.visible)
			_notify("마법등을 켰다." if lamp.visible else "마법등을 껐다.")


func _process(delta: float) -> void:
	var pos: Vector3 = field.player.global_position
	nearest = ""
	for key in spots:
		if pos.distance_to(spots[key]) < 3.6:
			nearest = key
	prompt.visible = not nearest.is_empty()
	prompt.text = nearest if DisplayServer.is_touchscreen_available() else "E   " + nearest
	remaining -= delta
	message.visible = remaining > 0
	var now := Time.get_ticks_usec()
	if previous_tick > 0:
		worst = maxf(worst, (now-previous_tick)/1000.0)
	previous_tick = now
	frames += 1
	sample_time += delta
	if sample_time >= 0.5:
		stats.text = "%d FPS · %.1f ms · 최대 %.1f ms · 메모리 %.0f MiB\n드로우콜 %d · 정밀 지형 %d · 풀 %d · X %.0f  Z %.0f" % [
			Engine.get_frames_per_second(),sample_time*1000/frames,worst,Performance.get_monitor(Performance.MEMORY_STATIC)/1048576,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),field.terrain.near_tiles.size(),field.grass.active.size(),pos.x,pos.z]
		frames = 0
		worst = 0
		sample_time = 0
