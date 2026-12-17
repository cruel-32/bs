extends StaticBody3D
## 충돌 높이는 상시 유지하고 64m 타일의 시각 메시만 교체한다.
const TILE := 64
const STEP := 2
const FAR_STEP := 8
const HALF := 512
const EDGE := 8
const N := 513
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
			var wx := x * STEP - HALF
			var wz := z * STEP - HALF
			# 경계는 양쪽 해상도가 같은 직선 구간을 공유한다.
			if wx % TILE == 0 and wz % FAR_STEP != 0:
				var dz := posmod(wz, FAR_STEP)
				heights[z*N+x] = lerpf(_height(wx, wz-dz), _height(wx, wz-dz+FAR_STEP), dz / 8.0)
			elif wz % TILE == 0 and wx % FAR_STEP != 0:
				var dx := posmod(wx, FAR_STEP)
				heights[z*N+x] = lerpf(_height(wx-dx, wz), _height(wx-dx+FAR_STEP, wz), dx / 8.0)
			else:
				heights[z*N+x] = _height(wx, wz)
	var shape := HeightMapShape3D.new()
	shape.map_width = N
	shape.map_depth = N
	var scaled := heights.duplicate()
	for i in scaled.size():
		scaled[i] /= STEP
	shape.map_data = scaled
	var col := CollisionShape3D.new()
	col.shape = shape
	col.scale = Vector3.ONE * STEP
	add_child(col)
	for z in range(-EDGE, EDGE):
		for x in range(-EDGE, EDGE):
			var key := Vector2i(x, z)
			var tile := MeshInstance3D.new()
			tile.material_override = material
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_coarse[key] = _mesh(_arrays(key, FAR_STEP))
			tile.mesh = _coarse[key]
			_tiles[key] = tile
			add_child(tile)
			if x in [-1, 0] and z in [-1, 0]:
				_install(key, _arrays(key, STEP))
	for axis in [Vector3.RIGHT, Vector3.BACK]:
		for side in [-1, 1]:
			var wall := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1024, 300, 1024) - axis * 1022
			wall.position = axis * side * 510
			wall.shape = box
			add_child(wall)


func _height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d := p.abs().max_axis_index()
	var edge := absf(p[d])
	var h := _hills.get_noise_2d(x, z) * 24.0 + _detail.get_noise_2d(x, z) * 1.3
	h *= smoothstep(flat_half, 85.0, edge)
	h += smoothstep(340, 508, edge) * (74 + 52 * _hills.get_noise_2d(x*2, z*2))
	h += 78 * (1.0 - smoothstep(0, 125, p.distance_to(Vector2(145,-295))))
	if edge < 110:
		for spot in flat_spots:
			h *= smoothstep(spot.z, spot.z + 10, p.distance_to(Vector2(spot.x, spot.y)))
	h *= smoothstep(24, 36, p.distance_to(VILLAGE))
	h *= smoothstep(10, 22, p.distance_to(CAMP))
	var lake := (p - LAKE) * Vector2(0.8, 1.15)
	return lerpf(lerpf(-1.4, 1.0, smoothstep(18, 26, lake.length())), h, smoothstep(27, 55, lake.length()))


func is_path(x: float, z: float) -> bool:
	return Vector2(x,z).distance_to(CAMP) < 8 or (x > -66 and x < -4 and absf(z - 1.6*sin(x*0.15)) < 2.1) or Vector2(x,z).distance_to(VILLAGE) < 17 or (Vector2(x,z)-LAKE).length() < 30


func get_height(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / STEP, 0, N - 1.001)
	var fz := clampf((z + HALF) / STEP, 0, N - 1.001)
	var i := int(fz) * N + int(fx)
	return lerpf(lerpf(heights[i], heights[i+1], fx-int(fx)),
		lerpf(heights[i+N], heights[i+N+1], fx-int(fx)), fz-int(fz))


func get_slope(x: float, z: float) -> float:
	return 1.0 - get_normal(x, z).y


func get_normal(x: float, z: float) -> Vector3:
	return Vector3(get_height(x-2,z)-get_height(x+2,z), 4, get_height(x,z-2)-get_height(x,z+2)).normalized()


func _arrays(key: Vector2i, stride: int) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var width := TILE / stride + 1
	for row in width:
		for col in width:
			var x := key.x * TILE + col * stride
			var z := key.y * TILE + row * stride
			verts.append(Vector3(x, heights[((z+HALF)/STEP)*N + (x+HALF)/STEP], z))
			normals.append(get_normal(x,z))
			if row < width-1 and col < width-1:
				var a := row * width + col
				indices.append_array(PackedInt32Array([a,a+1,a+width,a+1,a+width+1,a+width]))
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = verts
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_INDEX] = indices
	return data


func _mesh(data: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh


func _install(key: Vector2i, data: Array) -> void:
	_tiles[key].mesh = _mesh(data)
	_tiles[key].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	near_tiles[key] = true
	installed_this_frame = true


func _distance(key: Vector2i) -> int:
	var diff := (key - _focus).abs()
	return maxi(diff.x, diff.y)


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
				near_tiles.erase(key)
		for key in _tiles:
			if _distance(key) <= 2 and not near_tiles.has(key) and not _jobs.has(key):
				_queue.append(key)
		_queue.sort_custom(func(a,b): return _distance(a) < _distance(b))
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
