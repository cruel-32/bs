extends StaticBody3D
## 원경 높이만 상주하고 정밀 지형과 충돌은 64m 단위로 교체한다.
var roads := preload("res://scripts/world/roads.gd").new()
const TILE := 64
const STEP := 2
const FAR_STEP := 8
const HALF := 2048
const EDGE := HALF / TILE
const N := HALF * 2 / FAR_STEP + 1
const WIDTH := TILE / STEP + 1
var collisions := {}
const REGIONS := [
	preload("res://scripts/world/regions/east.tres"),
	preload("res://scripts/world/regions/west.tres"),
	preload("res://scripts/world/regions/north.tres"),
	preload("res://scripts/world/regions/south.tres")
]
var _samples := {}
const OUTER := [Vector2(1536,352), Vector2(-1480,-480), Vector2(416,-1600), Vector2(-352,1440)]
const VILLAGE := Vector2(-46, 0)
const CAMP := Vector2(92,-73)
const LAKE := Vector2(116, 82)

@export var noise_seed := 1337
@export var flat_half := 22.0
var flat_spots: Array[Vector3] = []
var heights := PackedFloat32Array()
var near_tiles := {}
var installed_this_frame := false
var _tiles := {}
var _coarse := {}
const GROUP := 4
var blocks := {}
var _counts := {}
var _queue: Array[Vector2i] = []
var _focus := Vector2i(999, 999)
var _jobs := {}
var _hills := FastNoiseLite.new()
var _detail := FastNoiseLite.new()


func generate(material: Material) -> void:
	_hills.seed = noise_seed
	_hills.frequency = 0.005
	_hills.fractal_octaves = 4
	_detail.seed = noise_seed + 1
	_detail.frequency = 0.035
	heights.resize(N * N)
	for z in N:
		for x in N:
			heights[z*N+x] = _height(x*FAR_STEP-HALF,z*FAR_STEP-HALF)
	var distant := _distant_indices()
	for z in range(-EDGE, EDGE, GROUP):
		for x in range(-EDGE, EDGE, GROUP):
			var key := Vector2i(x,z)
			var block := MeshInstance3D.new()
			block.material_override = material
			block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			block.mesh = _mesh(_arrays(key,FAR_STEP,GROUP),{0.85:distant})
			blocks[key] = block
			_counts[key] = 0
			add_child(block)
	for z in [-1,0]:
		for x in [-1,0]:
			var key := Vector2i(x,z)
			_install(key, _arrays(key, STEP))
	for axis in [Vector3.RIGHT, Vector3.BACK]:
		for side in [-1, 1]:
			var wall := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(HALF*2, 400, HALF*2) - axis * (HALF*2-2)
			wall.position = axis * side * (HALF-2)
			wall.shape = box
			add_child(wall)


func _height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d := p.abs().max_axis_index()
	var edge := absf(p[d])
	var h := _hills.get_noise_2d(x, z) * 24.0 + _detail.get_noise_2d(x, z) * 1.3
	h *= smoothstep(flat_half, 85.0, edge)
	h += smoothstep(1780, 2044, edge) * (74 + 52 * _hills.get_noise_2d(x*2, z*2))
	h += 78 * (1.0 - smoothstep(0, 125, p.distance_to(Vector2(145,-295))))
	if edge < 110:
		for spot in flat_spots:
			h *= smoothstep(spot.z, spot.z + 10, p.distance_to(Vector2(spot.x, spot.y)))
	h *= smoothstep(24, 36, p.distance_to(VILLAGE))
	h *= smoothstep(10, 22, p.distance_to(CAMP))
	if edge > 1300:
		for site in OUTER:
			h *= smoothstep(25,60,p.distance_to(site))
	elif edge > 400:
		for region in REGIONS:
			h *= smoothstep(15,30,p.distance_to(region.post))
	var lake := (p - LAKE) * Vector2(0.8, 1.15)
	return lerpf(lerpf(-1.4, 1.0, smoothstep(18, 26, lake.length())), h, smoothstep(27, 55, lake.length()))


static func at_post(p: Vector2, radius: float) -> bool:
	for site in OUTER:
		if p.distance_squared_to(site) < radius*radius:
			return true
	for region in REGIONS:
		if p.distance_squared_to(region.post) < radius*radius:
			return true
	return false


func is_path(x: float, z: float) -> bool:
	return roads.contains(x,z) or at_post(Vector2(x,z),10) or Vector2(x,z).distance_to(CAMP) < 8 or Vector2(x,z).distance_to(VILLAGE) < 17 or (Vector2(x,z)-LAKE).length() < 30


func _grid(x: int, z: int) -> float:
	# 경계의 중간 점은 양쪽 LOD 모두 같은 선분을 공유한다.
	if x % TILE != 0 and z % TILE != 0:
		return _height(x,z)
	return _coarse_height(x,z)


func _coarse_height(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / FAR_STEP, 0, N - 1.001)
	var fz := clampf((z + HALF) / FAR_STEP, 0, N - 1.001)
	var i := int(fz) * N + int(fx)
	return lerpf(lerpf(heights[i], heights[i+1], fx-int(fx)),
		lerpf(heights[i+N], heights[i+N+1], fx-int(fx)), fz-int(fz))


func get_height(x: float, z: float) -> float:
	var a := floori(x/STEP)*STEP
	var b := floori(z/STEP)*STEP
	var key := Vector2i(floori(x/TILE),floori(z/TILE))
	var t := (x-a)/STEP
	if _samples.has(key):
		var v: PackedVector3Array = _samples[key]
		var i := ((b-key.y*TILE)/STEP)*WIDTH + (a-key.x*TILE)/STEP
		return lerpf(lerpf(v[i].y,v[i+1].y,t),lerpf(v[i+WIDTH].y,v[i+WIDTH+1].y,t),(z-b)/STEP)
	return lerpf(lerpf(_grid(a,b),_grid(a+STEP,b),t),
		lerpf(_grid(a,b+STEP),_grid(a+STEP,b+STEP),t),(z-b)/STEP)


func get_slope(x: float, z: float) -> float:
	return 1.0 - get_normal(x, z).y


func get_normal(x: float, z: float) -> Vector3:
	return Vector3(get_height(x-2,z)-get_height(x+2,z), 4, get_height(x,z-2)-get_height(x,z+2)).normalized()


func _arrays(key: Vector2i, stride: int, span := 1) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var width := TILE * span / stride + 1
	# 한 칸씩 여유를 두어 법선 계산에서 높이 노이즈를 반복하지 않는다.
	var pitch := width+2
	var grid := PackedFloat32Array()
	grid.resize(pitch*pitch)
	for row in pitch:
		for col in pitch:
			var x := key.x*TILE + (col-1)*stride
			var z := key.y*TILE + (row-1)*stride
			grid[row*pitch+col] = _coarse_height(x,z) if stride == FAR_STEP else _grid(x,z)
	for row in width:
		for col in width:
			var i := (row+1)*pitch+col+1
			verts.append(Vector3(key.x*TILE+col*stride,grid[i],key.y*TILE+row*stride))
			normals.append(Vector3(grid[i-1]-grid[i+1],stride*2,grid[i-pitch]-grid[i+pitch]).normalized())
			if row < width-1 and col < width-1:
				var a := row * width + col
				indices.append_array(PackedInt32Array([a,a+1,a+width,a+1,a+width+1,a+width]))
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = verts
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_INDEX] = indices
	return data


# 16m 원경 격자. 외곽은 8m 간격을 유지해 옆 블록과 틈이 생기지 않게 한다.
static func _distant_indices() -> PackedInt32Array:
	var out := PackedInt32Array()
	var last := TILE*GROUP/FAR_STEP
	var width := last+1
	for z in range(0,last,2):
		for x in range(0,last,2):
			var a := z*width+x
			var b := a+2
			var c := a+2*width
			var d := c+2
			if x>0 and z>0 and x+2<last and z+2<last:
				out.append_array(PackedInt32Array([a,b,c,b,d,c]))
				continue
			var mid := a+width+1
			for edge in [[a,b,z==0],[b,d,x+2==last],[d,c,z+2==last],[c,a,x==0]]:
				var start: int = edge[0]
				var end: int = edge[1]
				if edge[2]:
					var half := (start+end)/2
					out.append_array(PackedInt32Array([start,half,mid,half,end,mid]))
				else:
					out.append_array(PackedInt32Array([start,end,mid]))
	return out


func _mesh(data: Array, lods := {}) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], lods)
	return mesh


# 한 블록에 정밀 타일이 하나라도 있으면 그 블록만 16개 타일로 나눈다.
func _update_block(key: Vector2i, delta: int) -> void:
	var origin := Vector2i((Vector2(key)/GROUP).floor())*GROUP
	_counts[origin] += delta
	var split: bool = _counts[origin] > 0
	if blocks[origin].visible != split:
		return
	blocks[origin].visible = not split
	for z in GROUP:
		for x in GROUP:
			var cell := origin+Vector2i(x,z)
			if split:
				var tile := MeshInstance3D.new()
				tile.material_override = blocks[origin].material_override
				tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_coarse[cell] = _mesh(_arrays(cell,FAR_STEP))
				tile.mesh = _coarse[cell]
				_tiles[cell] = tile
				add_child(tile)
			else:
				_tiles[cell].hide()
				_tiles[cell].queue_free()
				_tiles.erase(cell)
				_coarse.erase(cell)


func _inside(key: Vector2i) -> bool:
	return key.x >= -EDGE and key.x < EDGE and key.y >= -EDGE and key.y < EDGE


func _install(key: Vector2i, data: Array) -> void:
	if collisions.has(key):
		return
	var shape := HeightMapShape3D.new()
	shape.map_width = WIDTH
	shape.map_depth = WIDTH
	var values := PackedFloat32Array()
	values.resize(WIDTH*WIDTH)
	for i in values.size():
		values[i] = data[Mesh.ARRAY_VERTEX][i].y / STEP
	shape.map_data = values
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(key.x+0.5,0,key.y+0.5)*TILE
	col.scale = Vector3.ONE*STEP
	add_child(col)
	collisions[key] = col
	_samples[key] = data[Mesh.ARRAY_VERTEX]
	_update_block(key,1)
	_tiles[key].mesh = _mesh(data)
	_tiles[key].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	near_tiles[key] = true
	installed_this_frame = true


func _distance(key: Vector2i) -> int:
	var diff := (key - _focus).abs()
	return maxi(diff.x, diff.y)


func ground_loaded(pos: Vector3) -> bool:
	return collisions.has(Vector2i(floori(pos.x/TILE),floori(pos.z/TILE)))


func stream(pos: Vector3, velocity: Vector3) -> void:
	installed_this_frame = false
	var focus := Vector2i(((Vector2(pos.x,pos.z) + Vector2(velocity.x,velocity.z).limit_length(8)) / TILE).floor())
	if focus != _focus:
		_focus = focus
		_queue.clear()
		for key in near_tiles.keys():
			if _distance(key) > 3:
				_tiles[key].mesh = _coarse[key]
				_tiles[key].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				collisions[key].queue_free()
				collisions.erase(key)
				_samples.erase(key)
				near_tiles.erase(key)
				_update_block(key,-1)
		for x in range(-2,3):
			for z in range(-2,3):
				var key := focus+Vector2i(x,z)
				if _inside(key) and not near_tiles.has(key) and not _jobs.has(key):
					_queue.append(key)
		_queue.sort_custom(func(a,b): return _distance(a) < _distance(b))
	# 순간 이동 시 발밑은 작업 스레드를 기다리지 않는다.
	var foot := Vector2i((Vector2(pos.x,pos.z)/TILE).floor())
	if _inside(foot) and not collisions.has(foot):
		_queue.erase(foot)
		_install(foot,_arrays(foot,STEP))
		return
	for key in _jobs.keys():
		var job: Dictionary = _jobs[key]
		if WorkerThreadPool.is_task_completed(job.id):
			WorkerThreadPool.wait_for_task_completion(job.id)
			_jobs.erase(key)
			if _distance(key) <= 3:
				_install(key, job.data)
			break
	if _queue.is_empty() or _jobs.size() >= 2:
		return
	var next := _queue.pop_front() as Vector2i
	if OS.has_feature("web") and not OS.has_feature("threads"):
		_install(next, _arrays(next, STEP))
	else:
		var job := {}
		job.id = WorkerThreadPool.add_task(func(): job.data = _arrays(next, STEP))
		_jobs[next] = job


func _exit_tree() -> void:
	for job in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(job.id)
