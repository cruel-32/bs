extends RefCounted
## 150m 단위로 4단계 숲 HLOD 한 묶음을 생성한다.
const Scenery := preload("res://scripts/world/scenery_lod.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const SIZE := 150
var active := {}
var pending: Array[Vector2i] = []
var focus := Vector2i(999,999)
var pines: Array[Mesh] = []
const PALETTE := [Color(0.92,1,1),Color(1.36,1.06,0.73),Color(0.95,1.08,1.32),Color(1.63,1.08,0.62)]
var cards: Array[Mesh] = []
var needles: Array[ShaderMaterial] = []
var treelines: Array[ShaderMaterial] = []


func stream(parent: Node, field: Node, pos: Vector3) -> void:
	var p := Vector2(pos.x,pos.z)
	var cell := Vector2i((p/50).floor())
	if cell != focus:
		focus = cell
		for key in active.keys():
			if _center(key).distance_to(p) > 820:
				active[key].queue_free()
				active.erase(key)
		pending.clear()
		for x in range(-14,14):
			for z in range(-14,14):
				var key := Vector2i(x,z)
				if not active.has(key) and _center(key).distance_to(p) < 750:
					pending.append(key)
		pending.sort_custom(func(a,b): return _center(a).distance_squared_to(p) < _center(b).distance_squared_to(p))
	if not pending.is_empty():
		_build(parent,field,pending.pop_front())


func _center(key: Vector2i) -> Vector2:
	return (Vector2(key)+Vector2.ONE*0.5)*SIZE


func _build(parent: Node, field: Node, key: Vector2i) -> void:
	if pines.is_empty():
		for tint in PALETTE:
			var mat: ShaderMaterial = field.vegetation.duplicate()
			mat.set_shader_parameter("needle_tint",Vector3(tint.r,tint.g,tint.b))
			needles.append(mat)
			var card := Scenery.silhouette()
			card.surface_get_material(0).albedo_color = tint
			cards.append(card)
			var far := ShaderMaterial.new()
			far.shader = preload("res://shaders/far_forest.gdshader")
			far.set_shader_parameter("tint",Vector3(tint.r,tint.g,tint.b))
			treelines.append(far)
		for i in 3:
			pines.append(preload("res://scripts/world/grove.gd").new(873+i).pine(i))
	var tree := pines[absi(key.x+2*key.y)%3]
	var region := Node3D.new()
	parent.add_child(region)
	active[key] = region
	var rng := RandomNumberGenerator.new()
	var c := _center(key)
	var index := (0 if c.x > 0 else 1) if absf(c.x) >= absf(c.y) else (2 if c.y < 0 else 3)
	var settings = Terrain.REGIONS[index]
	rng.seed = settings.seed_offset + 1734 + (key.x+7)*14 + key.y+7
	if absi(key.x)>6 or absi(key.y)>6:
		rng.seed = settings.seed_offset+22000+(key.x+14)*28+key.y+14
	var extra := RandomNumberGenerator.new()
	extra.seed = rng.seed+104729
	for i in settings.groves:
		var grove := _center(key)+Vector2(rng.randf_range(-47,47),rng.randf_range(-47,47))
		for j in (13 if field.quality==1 else 17):
			# 추가 나무가 기존 숲의 위치를 바꾸지 않게 별도 시드를 쓴다.
			var source := rng if j<13 else extra
			var p := grove+Vector2(source.randf_range(-27,27),source.randf_range(-27,27))
			if field.terrain.roads.contains(p.x,p.y,2) or p.length() < 100 or p.abs().x > 1980 or p.abs().y > 1980:
				continue
			if p.distance_to(Terrain.CAMP)<14 or p.distance_to(Terrain.LAKE)<54 or Terrain.at_post(p,18):
				continue
			var root := Vector3(p.x,field.terrain.get_height(p.x,p.y),p.y)
			if root.y > 45:
				continue
			var h := source.randf_range(4,10)
			field._add_scenery(tree,needles[index],Transform3D(Basis.from_scale(Vector3.ONE*h),root))
	field._flush_scenery(138.0,region,cards[index],0.0,treelines[index])
