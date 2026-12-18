extends Node3D
## 서쪽 바람꽃 마을. 반복되는 건축 부재는 필드의 MultiMesh 배치기를 공유한다.
const Terrain := preload("res://scripts/world/terrain.gd")
const Toon := preload("res://scripts/ui/toon.gd")
const WOOD := Color("#643931")
const STONE := Color("#857e88")
const GOLD := Color("#ffc05c")
const RED := Color("#a33837")
const CENTER := Vector3(-46, 0, 0)
const Scenery := preload("res://scripts/world/scenery_lod.gd")
var village_mesh := Scenery.new()
var detailed := Node3D.new()
var distant := MeshInstance3D.new()
var forest := preload("res://scripts/world/forest_regions.gd").new()
var buildings := {}
const VillageArt := preload("res://scripts/world/village_art.gd")
var village_meshes := {}
var house_mat := ShaderMaterial.new()
var post_views := {}
var solid_parent: Node3D
var lamp_on := true
var atlas := preload("res://scripts/world/exploration.gd").new()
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
var record_button := Button.new()
var previous_tick := 0


func _ready() -> void:
	field = get_parent()
	house_mat.shader = preload("res://shaders/village.gdshader")
	house_mat.set_shader_parameter("grain",field.noise_tex)
	cone.radial_segments = 8
	cone.top_radius = 0
	cone.bottom_radius = 0.5
	cone.height = 1
	solid_parent = detailed
	add_child(detailed)
	_village()
	field._flush_scenery(0.0,detailed)
	distant.mesh = village_mesh.finish()
	distant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	distant.hide()
	add_child(distant)
	for settings in Terrain.REGIONS:
		var base := Vector3(settings.post.x,0,settings.post.y)
		village_mesh = Scenery.new()
		_tower_view(base+Vector3(-6,0,-4))
		_roof_view(base+Vector3(5,0,-4),-0.3,settings.roof,3.1)
		var view := MeshInstance3D.new()
		view.mesh = village_mesh.finish()
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		post_views[settings.post] = view
		add_child(view)
	village_mesh = null
	solid_parent = self
	_keeps()
	_camp()
	field._flush_scenery()
	_wilds()
	field._flush_scenery(92.0)
	_landmarks()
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


func _solid(at: Vector3, dimensions: Vector3, layer := 2, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = at
	body.rotation.y = yaw
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	body.add_child(collision)
	solid_parent.add_child(body)


const OAK := Color("#39251f")
const BOARD := Color("#815132")
const LIME := Color("#c6ac81")
const SLATE := Color("#394052")
const THATCH := Color("#946334")
const CLAY := Color("#793d2a")
const ASH := Color("#625a53")


func _roof_view(at: Vector3, yaw: float, roof: Color, eaves: float) -> void:
	var axes := Basis(Vector3.UP,yaw)
	village_mesh.block(at+Vector3.UP*eaves*0.5,Vector3(6,eaves,5.4),LIME,yaw)
	for side in [-1,1]:
		var offset := axes*Vector3(side*1.8,eaves+1.61,0)
		village_mesh.block(at+offset,Vector3(5.76,0.56,6.5),roof,yaw,-side*0.876)
	# 박공면은 용마루 아래의 빈 공간을 닫는다.
	village_mesh.block(at+Vector3.UP*eaves,Vector3(4.24,4.24,5.4),LIME,yaw,PI/4)


func _house(at: Vector3, yaw: float, roof: Color, tall := false, service := "") -> void:
	var axes := Basis(Vector3.UP, yaw)
	var eaves := 5.5 if tall else 3.1
	var wall := LIME if roof != THATCH else Color("#ae895e")
	_solid(at + Vector3.UP*eaves/2, Vector3(6,eaves,5), 2, yaw)
	var local := solid_parent == detailed
	var home: MeshInstance3D
	if local:
		if village_mesh:
			_roof_view(at,yaw,roof,eaves)
		home = MeshInstance3D.new()
		home.transform = Transform3D(axes,at)
		home.name = service if not service.is_empty() else "Cottage"
		detailed.add_child(home,true)
		if not service.is_empty():
			var sign := Label3D.new()
			sign.text = service
			sign.font = Toon.BODY
			sign.pixel_size = 0.007
			sign.font_size = 41
			sign.position = Vector3(0,2.19,3.35)
			sign.modulate = Color("#ffe7ac")
			sign.visibility_range_end = 25
			home.add_child(sign)
			for side in [-1,1]:
				_solid(at+axes*Vector3(side*2,0.55,3.24),Vector3(1.56,1.1,1.0),2,yaw)
		if village_meshes.has(at):
			home.mesh = village_meshes[at]
			return
	var art := VillageArt.new() if local else null
	var box := func(x, y, z, w, h, d, color, roll := 0.0):
		if local:
			art.part(x,y,z,w,h,d,color,roll,roof,wall)
		else:
			_part(at + axes * Vector3(x,y,z), Vector3(w,h,d), color, Vector3(0,yaw,roll))
	box.call(0,1.5,0,6,3,5,wall)
	box.call(0,0.32,0,6.2,0.72,5.2,ASH)
	if tall:
		box.call(0,4.2,0,6,2.5,5.55,wall)
		box.call(0,2.97,0,6.35,0.3,5.88,OAK)
		for x in range(-3,4):
			box.call(x,2.73,0,0.2,0.26,5.8,BOARD)
	var face := 2.78 if tall else 2.5
	for y in [0.74,2.89,eaves]:
		box.call(0,y,0,6.26,0.18,2*face+0.18,OAK)
	# Close the gable under the deep overhang.
	if local:
		art.gable(eaves,face,wall)
	else:
		for i in 20:
			box.call(0,eaves+0.09+i*0.18,0,5.98-i*0.3,0.19,face*2,wall)
	for side in [-1,1]:
		for x in [-2.94,-0.88,0.88,2.94]:
			box.call(x,1.5,side*2.5,0.2,3,0.2,OAK)
			if tall:
				box.call(x,4.2,side*face,0.2,2.5,0.2,OAK)
		for z in [-1.3,0,1.3]:
			box.call(side*3,eaves/2,z,0.17,eaves,0.19,OAK)
		for x in [-1.54,1.54]:
			box.call(x,eaves+1.8,side*face,0.23,4.8,0.21,OAK,signf(x)*0.876)
			box.call(x*0.60,eaves+0.73,side*face,0.15,1.95,0.16,OAK,-signf(x)*0.72)
			if tall:
				box.call(x,4.2,side*face,0.18,3.15,0.16,OAK,signf(x)*0.68)
		box.call(0,eaves+1.8,side*face,0.22,3.6,0.24,OAK)
		box.call(0,eaves+1.46,side*face,3.65,0.17,0.24,OAK)
		box.call(side*1.8,eaves+1.52,0,5.75,0.28,face*2+1.3,OAK,-side*0.876)
		for row in 10:
			var x := 0.17+row*0.365
			box.call(side*x,eaves+3.98-1.2*x,0,0.77,0.27,face*2+1.14,roof,-side*0.79)
		for floor_index in (2 if tall else 1):
			var y := 1.78+floor_index*2.42
			var z := 2.62 if floor_index == 0 else face+0.12
			var x: float = side*1.88
			box.call(x,y,z,1.12,1.42,0.18,OAK)
			box.call(x,y,z+0.1,0.84,1.15,0.06,Color("#db953e"))
			box.call(x,y,z+0.16,0.09,1.2,0.07,OAK)
			box.call(x,y+0.1,z+0.16,1,0.1,0.07,OAK)
			box.call(x,y-0.71,z+0.1,1.38,0.14,0.4,BOARD)
			for s in [-1,1]:
				box.call(x+s*0.71,y,z,0.32,1.22,0.13,BOARD)
	box.call(0,eaves+3.99,0,0.39,0.35,face*2+1.5,OAK)
	box.call(0,1.24,2.57,1.72,2.52,0.2,OAK)
	for i in 6:
		box.call(-0.59+i*0.236,1.14,2.7,0.215,2.26,0.11,BOARD)
	for y in [0.38,1.88]:
		box.call(0,y,2.81,1.42,0.12,0.1,OAK)
	box.call(0.48,1.08,2.86,0.16,0.16,0.16,GOLD)
	box.call(-1.75,eaves+2.25,-1.2,0.82,4.1,0.82,ASH)
	box.call(-1.75,eaves+4.3,-1.2,1,0.31,1,STONE)
	if local:
		field.ambience.chimneys.append(at+axes*Vector3(-1.75,eaves+4.49,-1.2))
		art.facade(eaves,service)
		home.mesh = art.finish()
		home.mesh.surface_set_material(0,house_mat)
		village_meshes[at] = home.mesh


func _tower_view(at: Vector3) -> void:
	village_mesh.block(at+Vector3.UP*6,Vector3(5.2,12,5.2),STONE)
	village_mesh.block(at+Vector3.UP*12.35,Vector3(6.2,1.5,6.2),ASH)
	village_mesh.block(at+Vector3.UP*15,Vector3(0.22,6,0.22),OAK)
	village_mesh.block(at+Vector3(0,17,1.6),Vector3(0.2,1.5,3.2),RED)


func _watchtower(at: Vector3) -> void:
	if village_mesh:
		_tower_view(at)
	_solid(at+Vector3.UP*6,Vector3(5,12,5))
	_part(at+Vector3.UP*6,Vector3(5,12,5),ASH)
	for side in [-1,1]:
		for row in 16:
			for i in 4:
				var x := -1.94+i*1.29
				var c := STONE if (i+row)%3 == 0 else Color("#766e63")
				var p := Vector3(x,0.38+row*0.75,side*2.5)
				_part(at+p,Vector3(1.25,0.71,0.18),c)
				_part(at+Vector3(p.z,p.y,p.x),Vector3(0.18,0.71,1.25),c)
		for i in range(-2,3):
			_part(at+Vector3(i*1.24,13,side*2.84),Vector3(0.76,1.35,0.58),ASH)
			_part(at+Vector3(side*2.84,13,i*1.24),Vector3(0.58,1.35,0.76),ASH)
		for y in [5,9]:
			_part(at+Vector3(2.62,y,side*1.3),Vector3(0.12,1.65,0.29),OAK)
	for y in [0.5,11.8,12.25]:
		_part(at+Vector3.UP*y,Vector3(6.2,0.5,6.2),ASH)
	if solid_parent==detailed:
		_part(at+Vector3(2.62,1.61,0),Vector3(0.21,3.22,2.03),OAK)
		for i in 8:
			_part(at+Vector3(2.76,1.52,(i-3.5)*0.22),Vector3(0.12,3.04,0.19),BOARD)
		for y in [0.63,2.48]:
			_part(at+Vector3(2.85,y,0),Vector3(0.12,0.15,1.93),OAK)
		for i in 11:
			var a := i*PI/10
			_part(at+Vector3(2.71,3.07+1.06*sin(a),1.06*cos(a)),Vector3(0.38,0.34,0.44),STONE,Vector3(-a,0,0))
		_part(at+Vector3(2.67,3.02,0),Vector3(0.23,1.79,1.79),BOARD,Vector3(PI/4,0,0))
	_part(at+Vector3.UP*15,Vector3(0.15,6,0.15),OAK)
	_part(at+Vector3(0,17,1.6),Vector3(0.14,1.48,3.2),RED)
	_part(at+Vector3(2.68,9.5,0),Vector3(0.16,4,1.44),RED)
	_part(at+Vector3(2.79,9.7,0),Vector3(0.1,0.78,0.78),GOLD,Vector3(PI/4,0,0))


func _market(at: Vector3) -> void:
	_solid(at+Vector3.UP*0.5,Vector3(1.6,1,4))
	_solid(at+Vector3(0.26,0.5,-2.5),Vector3(1.85,1,0.86))
	var wagon := CENTER+Vector3(8,0,-5)
	_solid(wagon+Vector3.UP*0.65,Vector3(1.96,1.3,2.25),2,-0.45)
	for id in ["Apothecary","Cart"]:
		var prop := MeshInstance3D.new()
		prop.name = id
		prop.position = at if id=="Apothecary" else wagon
		prop.rotation.y = 0.0 if id=="Apothecary" else -0.45
		if not village_meshes.has(id):
			var art := VillageArt.new()
			if id=="Apothecary":
				art.market()
			else:
				art.cart()
			village_meshes[id] = art.finish()
		prop.mesh = village_meshes[id]
		detailed.add_child(prop)


func _village_entry() -> void:
	var pennant := CylinderMesh.new()
	pennant.radial_segments = 3
	pennant.height = 1
	pennant.bottom_radius = 0
	pennant.top_radius = 0.5
	for side in [-1,1]:
		var pole := Vector3(-28,0,side*4)
		_part(pole+Vector3.UP*2,Vector3(0.21,4,0.21),WOOD)
		_part(pole+Vector3.UP*4,Vector3(0.36,0.38,0.36),GOLD,Vector3.ZERO,cone)
		_solid(pole+Vector3.UP*2,Vector3(0.24,4,0.24))
		for i in 6:
			var foot := Vector3(-24+i*2,0,side*4.8)
			_part(foot+Vector3.UP*0.53,Vector3(0.17,1.1,0.17),WOOD)
			if i < 5:
				for y in [0.4,0.85]:
					_part(foot+Vector3(1,y,0),Vector3(2.1,0.14,0.1),BOARD)
		_solid(Vector3(-19,0.5,side*4.8),Vector3(10,1,0.2))
	for i in 12:
		var z := (i-5.5)*2/3
		var at := Vector3(-28,3.18+0.04*z*z,z)
		_part(at,Vector3(0.04,0.04,0.7),WOOD,Vector3(-atan(0.08*z),0,0))
		_part(at-Vector3.UP*0.33,Vector3(0.09,0.69,0.68),[RED,GOLD,Color("#198787")][i%3],Vector3(0,0,0.16),pennant)


func _village() -> void:
	_village_entry()
	_house(CENTER+Vector3(13,0,-10),-0.62,THATCH)
	_house(CENTER+Vector3(3,0,-12),-0.16,CLAY,true,"바람꽃 여관")
	_house(CENTER+Vector3(-8,0,-10),0.54,SLATE)
	_house(CENTER+Vector3(-16,0,3),1.7,CLAY,true)
	_house(CENTER+Vector3(-8,0,12),2.56,THATCH,false,"별빛 잡화점")
	_house(CENTER+Vector3(2,0,10),3.31,SLATE,true,"모루 대장간")
	_house(CENTER+Vector3(14,0,9),3.94,CLAY)
	_watchtower(CENTER+Vector3(-16,0,-6))
	_market(CENTER+Vector3(-9,0,1))
	var merchant := CENTER+Vector3(-7,0,2.6)
	var guide := CENTER+Vector3(13,0,-3)
	const Villager := preload("res://scripts/world/villager.gd")
	Villager.place(detailed,merchant,PI*0.48,true)
	Villager.place(detailed,guide,PI*0.28,false)
	spots["리아의 노점"] = merchant
	spots["로웬과 대화"] = guide
	for npc in [merchant,guide]:
		_solid(npc+Vector3.UP*0.9,Vector3(0.6,1.8,0.6))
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
	detailed.add_child(text)
	var well := CENTER + Vector3(0,0,-2)
	spots["우물물 마시기"] = well
	_solid(well + Vector3.UP*0.5, Vector3(2.5,1,2.5))
	for course in 4:
		for i in 14:
			var a := TAU*(i+0.5*(course%2))/14
			var rim := course == 3
			var stone := ASH if (course+i)%3 == 0 else STONE
			_part(well + Vector3(sin(a)*1.22,0.14+course*0.28,cos(a)*1.22),
				Vector3(0.58,0.26,0.52 if rim else 0.35),stone,Vector3(0,a,0))
	_part(well + Vector3.UP*2.25, Vector3(3.1,0.18,0.18), OAK)
	_part(well + Vector3.UP*1.86, Vector3(0.055,0.86,0.055), BOARD)
	var bucket := CylinderMesh.new()
	bucket.height = 0.49
	bucket.radial_segments = 10
	bucket.top_radius = 0.27
	bucket.bottom_radius = 0.2
	_part(well + Vector3.UP*1.36, Vector3.ONE, BOARD,Vector3.ZERO,bucket)
	for y in [1.19,1.52]:
		_part(well + Vector3.UP*y,Vector3(1.09,0.16,1.09),OAK,Vector3.ZERO,bucket)
	_part(well + Vector3.UP*3.79,Vector3(0.21,0.18,2.89),OAK)
	for side in [-1,1]:
		_part(well + Vector3(0,3.92,side*1.29),Vector3(0.17,0.17,0.17),GOLD,Vector3(0,0,PI/4))
	_part(well + Vector3.UP*0.8, Vector3(2.35,0.1,2.35), Color("#4aaccd"), Vector3.ZERO, cone)
	for side in [-1,1]:
		_part(well + Vector3(side*1.25,1.7,0), Vector3(0.18,3,0.18), WOOD)
		_part(well + Vector3(side*0.9,3.3,0), Vector3(2.2,0.22,2.7), CLAY, Vector3(0,0,-side*0.45))
	var post := CENTER + Vector3(9,0,3)
	spots["마법등 전환"] = post
	_part(post + Vector3.UP*1.2, Vector3(0.22,2.4,0.22), WOOD)
	_part(post + Vector3.UP*3.4, Vector3(1.2,0.9,1.2), SLATE, Vector3.ZERO, cone)
	bulb.mesh = BoxMesh.new()
	bulb.scale = Vector3(0.65,0.85,0.65)
	bulb.position = post + Vector3.UP*2.65
	bulb.material_override = StandardMaterial3D.new()
	detailed.add_child(bulb)
	lamp.position = bulb.position
	lamp.light_color = GOLD
	lamp.light_energy = 4
	lamp.omni_range = 7
	detailed.add_child(lamp)
	_light(lamp_on)


func _light(on: bool) -> void:
	lamp_on = on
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
	for i in 4:
		_part(base+Vector3.UP*(0.12+i*0.05),Vector3(1.48,0.18,0.19),WOOD,Vector3(0,i*0.78,0))
	var outcrop := preload("res://scripts/world/procedural.gd").make_rock_mesh(621)
	for i in 9:
		var a := TAU*i/9
		_part(base + Vector3(sin(a),0.2,cos(a)), Vector3(0.58,0.4,0.5), STONE, Vector3(0,a,0))
		var pos := base + Vector3((i-4)*4,0,-14-sin(a)*2)
		pos.y = field.terrain.get_height(pos.x,pos.z)
		var size := Vector3(4.3,14+5*cos(a),5)
		# 절벽의 층리와 깨진 윗면을 공유 메시로 구성한다.
		_part(pos, size, ASH)
		_solid(pos, size)
		_part(pos+Vector3.UP*size.y*0.44,Vector3(2.26,1.7,2.8),STONE,Vector3(0,a,0),outcrop)
		_part(pos+Vector3(0,1,2.25),Vector3(1.9,2.9,1.4),ASH,Vector3(0,a,0),outcrop)


func _wilds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1734
	var blooms: Array[Mesh] = []
	for i in 8:
		blooms.append(preload("res://scripts/world/grove.gd").new(812+i).flowers(i))
	forest.stream(self,field,Vector3.ZERO)
	var lake := Terrain.LAKE
	var lakeside := preload("res://scripts/world/lakeside.gd").new()
	lakeside.name = "Lakeside"
	add_child(lakeside)
	lakeside.build(field)
	_solid(Vector3(lake.x,0.48,lake.y), Vector3(68,0.35,3.4), 1)
	for i in 148:
		var patch := Vector2(rng.randf_range(-64,64),rng.randf_range(-30,35))
		for j in 3:
			var p := patch + Vector2(rng.randf_range(-2,2),rng.randf_range(-2,2))
			if field.terrain.is_path(p.x,p.y) or field.cave.blocks(p.x,p.y):
				continue
			var root := Vector3(p.x,field.terrain.get_height(p.x,p.y),p.y)
			var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.72,1.24))
			var cell: Vector2i = field._cell(root)
			var species := posmod(cell.x*2+cell.y*4+i%2,8)
			field.ambience.flowers.append(root)
			field._add_scenery(blooms[species],field.vegetation,Transform3D(basis,root))


func _interface() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	var overlay := Control.new()
	layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_to_group("battle_overlay")
	add_to_group("performance_overlay")
	for control in [prompt, stats, message, record_button]:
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
	stats.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	stats.position += Vector2(-220,6)
	stats.size = Vector2(440,80)
	stats.add_theme_font_size_override("font_size",14)
	stats.text = "프레임 측정 중…"
	record_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	record_button.position += Vector2(-90,85)
	record_button.size = Vector2(180,44)
	record_button.focus_mode = Control.FOCUS_NONE
	record_button.text = "20분 기록 시작"
	record_button.pressed.connect(_toggle_log)
	stats.modulate = Toon.GOLD
	for label in [stats,message]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F3:
			toggle_stats()
		elif event.physical_keycode == KEY_E and prompt.is_visible_in_tree():
			_use()


func _notify(text: String, seconds := 3.0) -> void:
	message.text = text
	message.show()
	remaining = seconds


func _use() -> void:
	match nearest:
		"리아의 노점":
			get_tree().call_group("trade_hud","open_shop")
		"로웬과 대화":
			_notify("로웬  ·  동쪽은 호수, 북쪽은 야영지야. 서쪽 길은 마을 남문을 돌아가.",5)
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


func stream_regions(pos: Vector3) -> void:
	var distance := pos.distance_to(CENTER)
	if detailed != null and distance > 260:
		detailed.queue_free()
		detailed = null
		distant.show()
	elif detailed == null and distance < 210:
		detailed = Node3D.new()
		detailed.visible = not distant.visible
		add_child(detailed)
		solid_parent = detailed
		lamp = OmniLight3D.new()
		bulb = MeshInstance3D.new()
		_village()
		field._flush_scenery(0.0,detailed)
		solid_parent = self
	var point := Vector2(pos.x,pos.z)
	for settings in Terrain.REGIONS:
		var post: Vector2 = settings.post
		var d := point.distance_to(post)
		if buildings.has(post):
			if d > 180:
				post_views[post].show()
				buildings[post].queue_free()
				buildings.erase(post)
		elif d < 145:
			post_views[post].hide()
			var region := Node3D.new()
			add_child(region)
			buildings[post] = region
			solid_parent = region
			var base := Vector3(post.x,0,post.y)
			_watchtower(base+Vector3(-6,0,-4))
			_house(base+Vector3(5,0,-4),-0.3,settings.roof)
			field._flush_scenery(0.0,region)
			solid_parent = self
	forest.stream(self,field,pos)


func update_village_lod(camera: Vector3) -> void:
	if detailed == null:
		return
	var distance := camera.distance_to(CENTER)
	if distance > 110 or distance < 95:
		var far := distance > 110
		if far != distant.visible:
			distant.visible = far
			detailed.visible = not far


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		update_village_lod(camera.global_position)
	var pos: Vector3 = field.player.global_position
	var found := atlas.visit(Vector2(pos.x,pos.z))
	if not found.is_empty():
		_notify("장소 발견 · " + found)
	nearest = ""
	var closest := 3.6
	for key in spots:
		var distance := pos.distance_to(spots[key])
		if distance < closest:
			closest = distance
			nearest = key
	prompt.visible = not nearest.is_empty()
	prompt.text = nearest if DisplayServer.is_touchscreen_available() else "E   " + nearest
	remaining -= delta
	message.visible = remaining > 0
	var now := Time.get_ticks_usec()
	if previous_tick > 0:
		_measure((now-previous_tick)/1000.0,pos)
	previous_tick = now


func toggle_stats() -> void:
	stats.visible = not stats.visible
	record_button.visible = stats.visible
	message.position.y = get_viewport().get_visible_rect().size.y/2 - (195 if stats.visible else 225)


func _toggle_log() -> void:
	var starting: bool = field.budget.log_file == null
	field.budget.toggle_log()
	if starting and not field.budget.log_file:
		_notify("성능 기록 파일을 열 수 없습니다.")
	record_button.text = "기록 중지" if field.budget.log_file else "20분 기록 시작"


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED,NOTIFICATION_UNPAUSED,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_RESUMED]:
		previous_tick = 0
		if is_instance_valid(field):
			field.budget.interrupt()


func _measure(ms: float, pos: Vector3) -> void:
	var budget = field.budget
	if not budget.sample(ms,field.stream_ms):
		return
	var memory := OS.get_static_memory_usage()/1048576.0
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var scale_3d := get_viewport().scaling_3d_scale
	if budget.log_file:
		budget.record(scale_3d,memory,draws,primitives,pos)
		if budget.log_file:
			record_button.text = "기록 중지 · %02d:%02d" % [int(budget.recorded/60),int(budget.recorded)%60]
		else:
			record_button.text = "20분 기록 시작"
			_notify("20분 성능 기록을 저장했습니다.")
	stats.text = "%.0f FPS · 평균 %.1f ms · P95 %.1f · P99 %.1f
최대 %.1f ms · 스트리밍 %.1f ms · 3D %.0f%% · %.0f MiB
드로우콜 %d · 프리미티브 %d · 지형 %d · 풀 %d
X %.0f  Z %.0f" % [
		1000.0/budget.average,budget.average,budget.p95,budget.p99,budget.worst,budget.stream_peak,scale_3d*100,memory,
		draws,primitives,field.terrain.near_tiles.size(),field.grass.active.size(),pos.x,pos.z]
	if budget.adjust():
		budget.apply(get_viewport(),field.sun)
	budget.reset_window()


func _keeps() -> void:
	const Keep := preload("res://scripts/world/watch_keep.gd")
	for i in Terrain.REGIONS.size():
		var site: Vector2 = Terrain.REGIONS[i].post
		var keep := MeshInstance3D.new()
		keep.name = "Keep%d" % i
		keep.mesh = Keep.new().build(i)
		keep.position = Vector3(site.x,0,site.y)+Keep.OFFSET[i]
		keep.rotation.y = Keep.YAW[i]
		add_child(keep)
		var h: float = Keep.HEIGHTS[i]
		_solid(keep.position+Vector3.UP*(h-6)/2,Vector3(6,h+6,6),2,keep.rotation.y)
		for side in [-1,1]:
			_solid(keep.position+keep.basis.z*side*5.85,Vector3(5.4,12,5.6),2,keep.rotation.y)


func _landmarks() -> void:
	for i in Terrain.OUTER.size():
		var site: Vector2 = Terrain.OUTER[i]
		var base := Vector3(site.x,0,site.y)
		match i:
			0: # 동쪽 관문
				for arch in [-1,1]:
					for side in [-1,1]:
						var column := base+Vector3(6*side,9,6*arch)
						_part(column,Vector3(3,18,3),ASH)
						_solid(column,Vector3(3,18,3))
						var front := column+Vector3(0,1,arch*1.55)
						_part(front,Vector3(1.95,10,0.15),RED)
						_part(front+Vector3(0,1,arch*0.12),Vector3(1.18,1.18,0.15),GOLD,Vector3(0,0,PI/4))
						_part(front+Vector3(0,-4.4,arch*0.12),Vector3(1.95,0.26,0.15),GOLD)
						for y in [1,16,18]:
							_part(column+Vector3.UP*(y-9),Vector3(4,1,4),CLAY)
						_part(column+Vector3(-3*side,11.6,0),Vector3(8.8,2,3),ASH,Vector3(0,0,-side*0.7))
					_part(base+Vector3(0,23.5,6*arch),Vector3(3,3,3),GOLD,Vector3(0,0,PI/4))
			1: # 서쪽 환상 열석
				for j in 12:
					var angle := j*TAU/12
					var foot := base+Vector3(sin(angle),0,cos(angle))*13
					var h := 9.0+4*cos(angle*3)
					_part(foot+Vector3.UP*h/2,Vector3(3,h,2.5),ASH,Vector3(0,angle,0))
					_solid(foot+Vector3.UP*h/2,Vector3(3,h,2.5),2,angle)
					_part(foot+Vector3.UP*(h+0.6),Vector3(3.5,1.2,3),GOLD)
			2: # 북쪽 수정군
				for j in 7:
					var angle := j*TAU/7
					var foot := base+Vector3(sin(angle),0,cos(angle))*9
					var h := 26.0+14*cos(angle*2)
					_part(foot+Vector3.UP*h/2,Vector3(8,h,8),Color("#49c6d7"),Vector3.ZERO,cone)
					_solid(foot+Vector3.UP*3,Vector3(4,6,4))
			3: # 남쪽 신전
				for side in [-1,1]:
					for j in 5:
						var column := base+Vector3(side*8,6,j*5-10)
						_part(column,Vector3(2,12,2),LIME)
						_solid(column,Vector3(2,12,2))
						_part(column+Vector3.UP*6,Vector3(3,1,3),GOLD)
					_part(base+Vector3(side*5,15,0),Vector3(12,1,25),CLAY,Vector3(0,0,-side*0.45))
		field._flush_scenery(field.player.camera.far+30.0,self)
