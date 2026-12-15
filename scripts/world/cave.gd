extends Node3D
## 걸어 들어갈 수 있는 깊은 바위 동굴 (입구에서 안쪽 방 가운데까지 약 55m).
##   ① 입구 구간: 햇빛이 조금 들어와 점점 어두워짐
##   ② 굽은 통로: 바깥 빛이 꺾여 들어오지 못하는 완전히 깜깜한 구간
##   ③ 안쪽 방: 등불 몇 개가 켜져 있어 어느 정도 밝음
## 모양은 CSG(길쭉한 언덕 − 통로 − 방)로 한 번 만들고 굳힌 뒤, 노이즈로 찌그러뜨려
## 면 단위 노멀의 로우폴리 바위(procedural.gd 의 바위와 같은 느낌)로 만든다.
## 화면 조명 전환은 darkness_at() 값을 받아 field.gd 가 한다.

const Toon := preload("res://scripts/world/toon.gd")
const Procedural := preload("res://scripts/world/procedural.gd")

## 길쭉한 바위 언덕 반지름 (x 폭, 높이, z 길이)
const MOUND := Vector3(17.0, 13.0, 31.0)
const TUNNEL_RADIUS := 2.3      # 통로 아치 반지름 (폭 약 4.6m)
const TUNNEL_Y := 1.0           # 아치 중심 높이 → 천장 약 3.3m
const ROOM_RADIUS := 7.5        # 안쪽 방
const ROOM_HEIGHT := 6.0
const WARP := 0.85              # 바위 표면을 찌그러뜨리는 정도(m)

## 통로 중심선 (로컬 x, z). 입구 바깥 → 오른쪽으로 꺾고 → 왼쪽으로 꺾어 → 방 가운데
const PATH: Array[Vector2] = [
	Vector2(0, 34), Vector2(0, 20), Vector2(5, 8), Vector2(-4, -6), Vector2(0, -14), Vector2(0, -20)]
const MOUTH_Z := 31.0           # 바닥 높이에서 언덕 앞면 (입구) z

## 구간 경계: 입구에서 통로를 따라 잰 거리(m)
const ZONE_LIGHT_END := 14.0    # 여기까지 햇빛이 조금 남음 (어둠 0 → 0.55)
const ZONE_DARK_START := 22.0   # 여기부터 완전히 깜깜 (어둠 1)

const ROCK_COLOR := Color(0.47, 0.45, 0.47)
const FLOOR_COLOR := Color(0.36, 0.33, 0.31)
const LAMP_COLOR := Color(1.0, 0.76, 0.48)

var rng := RandomNumberGenerator.new()
var _noise: FastNoiseLite
var _path_s: Array[float] = []   # PATH 각 점까지 입구에서 잰 거리 (입구 바깥 점은 음수)


func _init() -> void:
	var s := MOUTH_Z - PATH[0].y
	_path_s.append(s)
	for i in range(1, PATH.size()):
		s += PATH[i - 1].distance_to(PATH[i])
		_path_s.append(s)


func build(seed_value: int = 4242) -> void:
	rng.seed = seed_value
	_noise = FastNoiseLite.new()
	_noise.seed = seed_value
	_noise.frequency = 0.16
	_noise.fractal_octaves = 2

	var faces := await _bake_shape()
	_warp(faces)
	_add_rock_body(faces)
	_add_floor()
	_add_entrance_rocks()
	_add_lamps()


## 0 = 바깥 밝기, 1 = 완전히 깜깜. (p: 월드 좌표)
func darkness_at(p: Vector3) -> float:
	var l := to_local(p)
	if l.y > MOUND.y or l.y < -2.0:
		return 0.0
	if Vector2(l.x / (MOUND.x + 1.0), l.z / (MOUND.z + 1.0)).length() > 1.0:
		return 0.0
	var s := path_distance(Vector2(l.x, l.z))
	return 0.55 * smoothstep(1.0, ZONE_LIGHT_END, s) \
			+ 0.45 * smoothstep(ZONE_LIGHT_END, ZONE_DARK_START, s)


## 로컬 (x, z) 에서 가장 가까운 통로 중심선 위 점까지, 입구에서 잰 거리
func path_distance(q: Vector2) -> float:
	var best := INF
	var best_s := 0.0
	for i in range(1, PATH.size()):
		var a := PATH[i - 1]
		var ab := PATH[i] - a
		var t := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := q.distance_to(a + ab * t)
		if d < best:
			best = d
			best_s = lerpf(_path_s[i - 1], _path_s[i], t)
	return best_s


## 지형을 평평하게 다질 원들 (월드 x, z, 반지름): 통로 바닥이 지형에 묻히지 않게
func flat_spots() -> Array[Vector3]:
	return _along_path(5.0, 4.0, ROOM_RADIUS + 1.0)


## 풀을 심지 않을 원들 (통로·방 바닥에 풀이 삐져나오지 않게)
func grass_holes() -> Array[Vector3]:
	return _along_path(2.5, TUNNEL_RADIUS + 1.2, ROOM_RADIUS + 1.5)


## 나무·바위를 놓지 않을 자리인지 (월드 x, z)
func blocks(x: float, z: float) -> bool:
	var l := Vector2(x - position.x, z - position.z)
	return Vector2(l.x / (MOUND.x + 4.0), l.y / (MOUND.z + 6.0)).length() < 1.0


func _along_path(step: float, radius: float, room_radius: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in range(1, PATH.size()):
		var a := PATH[i - 1]
		var b := PATH[i]
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n + 1:
			var q := a.lerp(b, float(k) / n)
			out.append(Vector3(position.x + q.x, position.z + q.y, radius))
	out.append(Vector3(position.x + PATH[-1].x, position.z + PATH[-1].y, room_radius))
	return out


# ------------------------------------------------------------------ 모양
func _bake_shape() -> PackedVector3Array:
	var csg := CSGCombiner3D.new()
	add_child(csg)

	var mound := CSGSphere3D.new()
	mound.radius = 1.0
	mound.radial_segments = 32
	mound.rings = 18
	mound.scale = MOUND
	csg.add_child(mound)

	# 통로: 구간마다 원기둥 + 꺾이는 곳마다 구 (이음매가 매끄럽게). 마지막 구간은 방이 덮음
	for i in range(1, PATH.size() - 1):
		var a := Vector3(PATH[i - 1].x, TUNNEL_Y, PATH[i - 1].y)
		var b := Vector3(PATH[i].x, TUNNEL_Y, PATH[i].y)
		var cyl := CSGCylinder3D.new()
		cyl.operation = CSGShape3D.OPERATION_SUBTRACTION
		cyl.radius = TUNNEL_RADIUS
		cyl.height = a.distance_to(b)
		cyl.sides = 14
		var dir := (b - a).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		cyl.basis = Basis(side, dir, side.cross(dir))   # 원기둥 축(Y)을 구간 방향으로 눕힘
		cyl.position = (a + b) * 0.5
		csg.add_child(cyl)
		if i > 1:
			var joint := CSGSphere3D.new()
			joint.operation = CSGShape3D.OPERATION_SUBTRACTION
			joint.radius = TUNNEL_RADIUS
			joint.radial_segments = 14
			joint.rings = 8
			joint.position = a
			csg.add_child(joint)

	var room := CSGSphere3D.new()
	room.operation = CSGShape3D.OPERATION_SUBTRACTION
	room.radius = 1.0
	room.radial_segments = 24
	room.rings = 12
	room.scale = Vector3(ROOM_RADIUS, ROOM_HEIGHT, ROOM_RADIUS)
	room.position = Vector3(PATH[-1].x, 0.0, PATH[-1].y)
	csg.add_child(room)

	# CSG 는 다음 프레임에 계산되므로 한 프레임 기다렸다가 굳힌다
	await get_tree().process_frame
	var baked := csg.bake_static_mesh()
	if baked == null:
		await get_tree().process_frame
		baked = csg.bake_static_mesh()
	var faces: PackedVector3Array = baked.get_faces()
	csg.queue_free()

	# 땅 아래(y < -0.6) 면은 지형에 가려 안 보이니 버린다
	var kept := PackedVector3Array()
	for t in range(0, faces.size(), 3):
		if maxf(faces[t].y, maxf(faces[t + 1].y, faces[t + 2].y)) < -0.6:
			continue
		kept.append(faces[t])
		kept.append(faces[t + 1])
		kept.append(faces[t + 2])
	return kept


## 로컬 점에서 통로 중심선(높이 TUNNEL_Y)까지 3D 거리
func _tunnel_axis_distance(v: Vector3) -> float:
	var q := Vector2(v.x, v.z)
	var best := INF
	for i in range(1, PATH.size() - 1):
		var a := PATH[i - 1]
		var ab := PATH[i] - a
		var t := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, q.distance_to(a + ab * t))
	return Vector2(best, v.y - TUNNEL_Y).length()


## 위치만 보고 밀기 때문에 맞닿은 면끼리 틈이 생기지 않는다.
## 바닥 근처와 통로 안쪽은 덜 밀어서 걸어 다닐 길을 지킨다.
func _warp(faces: PackedVector3Array) -> void:
	var cache := {}
	for i in faces.size():
		var v := faces[i]
		if cache.has(v):
			faces[i] = cache[v]
			continue
		var amp := WARP * smoothstep(-0.2, 1.2, v.y)
		amp *= lerpf(0.35, 1.0, smoothstep(TUNNEL_RADIUS + 0.3, TUNNEL_RADIUS + 2.5, _tunnel_axis_distance(v)))
		var off := Vector3(_noise.get_noise_3d(v.x, v.y, v.z),
				_noise.get_noise_3d(v.x + 31.7, v.y, v.z) * 0.7,
				_noise.get_noise_3d(v.x, v.y + 57.1, v.z))
		var w := v + off * amp * 1.6
		cache[v] = w
		faces[i] = w


func _add_rock_body(faces: PackedVector3Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, faces.size(), 3):
		var a := faces[t]
		var b := faces[t + 1]
		var c := faces[t + 2]
		var nrm := (b - a).cross(c - a)
		if nrm.length() < 0.00001:
			continue
		nrm = -nrm.normalized()   # Godot 앞면은 시계 방향 → cross 반대가 바깥
		for v in [a, b, c]:
			st.set_normal(nrm)
			st.add_vertex(v)
	var mesh := st.commit()

	var body := StaticBody3D.new()
	body.name = "CaveRock"
	add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	# 외곽선 껍데기는 안쪽에서 보면 시야를 덮으므로 동굴 벽엔 안 붙인다
	mi.material_override = Toon.make(ROCK_COLOR, {
		"outline": 0.0, "shade_softness": 0.04, "rim_strength": 0.2,
		"detail": 0.3, "detail_scale": 0.45, "shadow_strength": 0.22})
	body.add_child(mi)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)


## 흙빛 바닥 (지형 위로 살짝 띄워 지형 풀색을 가림). 걷는 건 다져 둔 지형 위
func _add_floor() -> void:
	var mat := Toon.make(FLOOR_COLOR, {"outline": 0.0, "detail": 0.35, "detail_scale": 0.7,
			"rim_strength": 0.0, "shadow_strength": 0.22})
	var w := TUNNEL_RADIUS * 2.0 + 0.8
	for i in range(1, PATH.size()):
		var a := Vector3(PATH[i - 1].x, 0.0, PATH[i - 1].y)
		var b := Vector3(PATH[i].x, 0.0, PATH[i].y)
		if i == 1:
			a.z = MOUTH_Z - 0.5   # 입구 바깥 풀밭까지는 깔지 않음
		var strip := BoxMesh.new()
		strip.size = Vector3(w, 0.1, a.distance_to(b))
		var smi := MeshInstance3D.new()
		smi.mesh = strip
		smi.material_override = mat
		smi.position = (a + b) * 0.5
		smi.rotation.y = atan2(b.x - a.x, b.z - a.z)
		add_child(smi)
		var joint := CylinderMesh.new()
		joint.top_radius = w * 0.5
		joint.bottom_radius = w * 0.5
		joint.height = 0.1
		joint.radial_segments = 12
		var jmi := MeshInstance3D.new()
		jmi.mesh = joint
		jmi.material_override = mat
		jmi.position = b
		add_child(jmi)
	var disc := CylinderMesh.new()
	disc.top_radius = ROOM_RADIUS + 0.6
	disc.bottom_radius = ROOM_RADIUS + 0.6
	disc.height = 0.1
	disc.radial_segments = 24
	var dmi := MeshInstance3D.new()
	dmi.mesh = disc
	dmi.material_override = mat
	dmi.position = Vector3(PATH[-1].x, 0.0, PATH[-1].y)
	add_child(dmi)


func _add_entrance_rocks() -> void:
	var mats: Array[ShaderMaterial] = [
		Toon.make(ROCK_COLOR.darkened(0.05), {"shade_softness": 0.04, "rim_strength": 0.25}),
		Toon.make(Color(0.52, 0.49, 0.46), {"shade_softness": 0.04, "rim_strength": 0.25}),
	]
	# (x, z, 크기): 입구 양옆, 그리고 언덕 위 (실루엣)
	var spots: Array[Vector3] = [
		Vector3(-3.7, MOUTH_Z - 0.6, 1.6), Vector3(3.9, MOUTH_Z - 0.8, 1.9),
		Vector3(-5.6, MOUTH_Z - 2.6, 1.2), Vector3(6.0, MOUTH_Z - 3.0, 1.0),
		Vector3(-3.0, MOUTH_Z + 1.3, 0.7), Vector3(3.3, MOUTH_Z + 1.0, 0.6),
		Vector3(-5.0, 14.0, 2.6), Vector3(6.0, 2.0, 2.2), Vector3(-2.0, -10.0, 3.0),
		Vector3(7.5, -20.0, 2.0), Vector3(-8.0, -2.0, 1.8),
	]
	for i in spots.size():
		var s := spots[i]
		var body := StaticBody3D.new()
		body.collision_layer = 2   # 소품 층: 카메라는 막지 않고 비쳐 보이게 (field.gd PROPS_LAYER)
		var mesh := Procedural.make_rock_mesh(300 + i)
		body.position = Vector3(s.x, _mound_top(s.x, s.y) - 0.3 * s.z, s.y)
		body.rotation.y = rng.randf() * TAU
		body.scale = Vector3.ONE * s.z
		add_child(body)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mats[i % mats.size()]
		body.add_child(mi)
		var col := CollisionShape3D.new()
		col.shape = mesh.create_convex_shape()
		body.add_child(col)


## 찌그러뜨리기 전 언덕 겉면 높이 (바위 얹을 자리)
func _mound_top(x: float, z: float) -> float:
	var q := Vector2(x / MOUND.x, z / MOUND.z).length_squared()
	return MOUND.y * sqrt(maxf(0.0, 1.0 - q))


## 안쪽 방의 등불: 나무 기둥 위 따뜻한 등 + 점광원. 방 입구에도 하나
func _add_lamps() -> void:
	var wood := Toon.make(Color(0.36, 0.25, 0.17), {"rim_strength": 0.1})
	var glow := StandardMaterial3D.new()
	glow.albedo_color = LAMP_COLOR
	glow.emission_enabled = true
	glow.emission = LAMP_COLOR
	glow.emission_energy_multiplier = 3.0
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var frame := Toon.make(Color(0.18, 0.16, 0.15), {"rim_strength": 0.0, "outline": 1.4})

	var post := CylinderMesh.new()
	post.top_radius = 0.07
	post.bottom_radius = 0.1
	post.height = 1.7
	post.radial_segments = 6
	var lamp := BoxMesh.new()
	lamp.size = Vector3(0.28, 0.36, 0.28)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.02
	cap.bottom_radius = 0.26
	cap.height = 0.16
	cap.radial_segments = 4

	var room := Vector3(PATH[-1].x, 0.0, PATH[-1].y)
	var spots: Array[Vector3] = []
	for k in 4:
		var a := deg_to_rad(45.0 + 90.0 * k)
		spots.append(room + Vector3(sin(a), 0.0, cos(a)) * (ROOM_RADIUS - 2.0))
	spots.append(Vector3(PATH[-2].x + 2.3, 0.0, PATH[-2].y + 0.5))   # 방 입구

	for i in spots.size():
		var p := spots[i]
		var mp := MeshInstance3D.new()
		mp.mesh = post
		mp.material_override = wood
		mp.position = p + Vector3.UP * 0.85
		add_child(mp)
		var ml := MeshInstance3D.new()
		ml.mesh = lamp
		ml.material_override = glow
		ml.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ml.position = p + Vector3.UP * 1.85
		add_child(ml)
		var mc := MeshInstance3D.new()
		mc.mesh = cap
		mc.material_override = frame
		mc.position = p + Vector3.UP * 2.11
		add_child(mc)
		var light := OmniLight3D.new()
		light.position = p + Vector3.UP * 1.9
		light.light_color = LAMP_COLOR
		light.light_energy = 1.8 if i < 4 else 1.2
		light.omni_range = 7.5 if i < 4 else 5.0
		light.omni_attenuation = 1.2
		light.shadow_enabled = false
		add_child(light)
