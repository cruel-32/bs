extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")
const IDS := ["village","cave","camp","lake","east","west","north","south","arches","circle","spire","shrine"]
const TITLES := ["바람꽃 마을","초원 동굴","절벽 야영지","푸른 호수","동부 초소","서부 초소","북부 초소","남부 초소","일출의 아치","돌고리 제단","서리 첨탑","햇살 신전"]
var points := [Terrain.VILLAGE,Vector2(0,-26),Terrain.CAMP,Terrain.LAKE]
var discovered := {}
var save_path := "user://atlas.cfg"
var texture: ImageTexture
var save_failed := false


func _init(path := "user://atlas.cfg") -> void:
	save_path = path
	if path.is_empty():
		return
	for region in Terrain.REGIONS:
		points.append(region.post)
	points.append_array(Terrain.OUTER)
	var cfg := ConfigFile.new()
	if cfg.load(save_path) == OK:
		for id in IDS:
			if cfg.get_value("discovery",id,false) == true:
				discovered[id] = true


func visit(pos: Vector2) -> String:
	for i in points.size():
		if pos.distance_squared_to(points[i]) > 22*22 or discovered.has(IDS[i]):
			continue
		discovered[IDS[i]] = true
		var cfg := ConfigFile.new()
		for id in discovered:
			cfg.set_value("discovery",id,true)
		save_failed = not save_path.is_empty() and cfg.save(save_path) != OK
		return TITLES[i]
	return ""


func relief(terrain: Node) -> Texture2D:
	if texture:
		return texture
	var n := Terrain.N
	var heights: PackedFloat32Array = terrain.heights
	var image := Image.create(n,n,false,Image.FORMAT_RGB8)
	var palette := [Color("#357865"),Color("#619560"),Color("#9eb862"),Color("#bdd078"),Color("#d6c07b"),Color("#b18d65"),Color("#887066"),Color("#eae2cd")]
	for z in n:
		for x in n:
			var i := z*n+x
			var h := heights[i]
			var light := clampf((heights[maxi(0,i-n)]-h)*0.035,-0.2,0.2)
			var band := clampi(floori(h*1.7+3.0),0,6) if h < 38 else 7
			image.set_pixel(x,z,palette[band].lightened(light))
	texture = ImageTexture.create_from_image(image)
	return texture
