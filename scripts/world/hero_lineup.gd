extends Node3D
## 시작점 앞 의상 비교대. 원본 포즈와 비율을 유지하고 높이만 통일한다.
const Toon := preload("res://scripts/ui/toon.gd")
const TRIPO := preload("res://shaders/tripo.gdshader")
const SHADER := preload("res://shaders/toon_char.gdshader")
const HEIGHT := 1.62
const ROW := 2.0
const MODELS := [
	["tripo_idol","Tripo 아이돌",-90],
	["plaid","Meshy 체크",0],
	["tripo_chic","Tripo 미시룩",-90],
	["tripo_sailor","Tripo 세일러",-90],
	["tripo_china","Tripo 치파오",-90],
]
# 시작 시 화면 중앙부터 한 번에 하나씩 읽는다.
static var center_index := floori(MODELS.size()*0.5)
var cursor := 0
var pending := ""
var active := false


# 플레이어 시야 중앙은 비워 두고 좌우로 번갈아 배치한다.
static func load_index(step: int) -> int:
	var offset := floori(step*0.5)
	return center_index+offset if step%2==0 else center_index-1-offset


static func location(index: int) -> Vector3:
	return Vector3((index-center_index+0.5)*1.78,0,ROW)


func _process(_delta):
	var distance := global_position.distance_to(get_parent().player.global_position)
	if not pending.is_empty():
		if ResourceLoader.load_threaded_get_status(pending)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		var scene := ResourceLoader.load_threaded_get(pending) as PackedScene
		if scene:
			_display(scene,load_index(cursor))
		else:
			push_error("의상 불러오기 실패 "+pending)
		cursor += 1
		pending = ""
	if distance>42 and active:
		for child in get_children():
			child.queue_free()
		cursor = 0
		active = false
	if distance<30:
		active = true
	if active and cursor<MODELS.size():
		var path := "res://assets/lineup/%s.gltf" % MODELS[load_index(cursor)][0]
		if ResourceLoader.load_threaded_request(path)==OK:
			pending = path
		else:
			push_error("의상 요청 실패 "+path)
			cursor += 1


func _display(scene: PackedScene, index: int):
	var entry: Array = MODELS[index]
	var mannequin := scene.instantiate() as Node3D
	mannequin.name = entry[0]
	var body := mannequin.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	var mat := ShaderMaterial.new()
	mat.shader = TRIPO if entry[0].begins_with("tripo_") else SHADER
	if mat.shader == TRIPO:
		mat.set_shader_parameter("outfit",["tripo_chic","tripo_idol","tripo_sailor","tripo_china"].find(entry[0]))
	mat.set_shader_parameter("albedo",Color(0.72,0.72,0.72))
	# 밝은 초원에서 피부와 흰 옷의 디테일을 보존한다. 전시 전체에 같은 조명을 쓴다.
	mat.set_shader_parameter("lit_energy",0.41)
	mat.set_shader_parameter("rim_strength",0.10)
	var src := body.get_active_material(0) as StandardMaterial3D
	mat.set_shader_parameter("albedo_tex",src.albedo_texture)
	mat.set_shader_parameter("alpha_cut",0.5)
	body.material_override = mat
	mannequin.rotation.y = deg_to_rad(entry[2])
	var size := HEIGHT / body.get_aabb().size.y
	mannequin.scale = Vector3.ONE*size
	var bounds: AABB = mannequin.transform * (body.transform * body.get_aabb())
	var center := bounds.get_center()
	mannequin.position = location(index)-Vector3(center.x,bounds.position.y,center.z)
	add_child(mannequin)
	var label := Label3D.new()
	label.text = "%02d  %s" % [index+1,entry[1]]
	label.font = Toon.BODY
	label.font_size = 42
	label.pixel_size = 0.0033
	label.outline_size = 14
	label.modulate = Toon.PAPER
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.visibility_range_end = 15
	label.position = location(index)+Vector3.UP*(HEIGHT+0.20)
	add_child(label)
