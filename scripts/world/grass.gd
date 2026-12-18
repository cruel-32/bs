extends Node3D
## 16m 청크 단위 MultiMesh 풀밭. 청크로 나눠 화면 밖/먼 거리 청크는 그리지 않는다.

const CHUNK := 16.0


var terrain: Node
var mesh: Mesh
var per_chunk: int
var radius: float
var fade_end: float
var holes: Array[Vector3]
var active := {}
var pending: Array[Vector2i] = []
var focus := Vector2i(999,999)


func generate(ground: Node, material: Material, density: float, extent: float, exclusions: Array[Vector3]) -> void:
    terrain = ground
    radius = extent
    holes = exclusions
    mesh = _make_clump_mesh()
    mesh.surface_set_material(0, material)
    per_chunk = int(CHUNK * CHUNK * density * 0.45)
    material.set_shader_parameter("fade_start", radius * 0.55)
    fade_end = radius * 0.85
    material.set_shader_parameter("fade_end", fade_end)
    stream(Vector3.ZERO)
    for i in 12:
        _load_next()


func stream(pos: Vector3, load_chunk := true) -> void:
    var key := Vector2i((Vector2(pos.x, pos.z) / CHUNK).floor())
    if key != focus:
        focus = key
        var cells := ceili(radius / CHUNK)
        for old in active.keys():
            if Vector2(old).distance_to(Vector2(focus)) > cells + 2:
                if active[old]:
                    active[old].queue_free()
                active.erase(old)
        pending.clear()
        for z in range(-cells, cells+1):
            for x in range(-cells, cells+1):
                var next := focus + Vector2i(x,z)
                if not active.has(next) and x*x + z*z <= cells*cells:
                    pending.append(next)
        pending.sort_custom(func(a,b): return a.distance_squared_to(focus) < b.distance_squared_to(focus))
    if load_chunk:
        _load_next()


func _load_next() -> void:
    if pending.is_empty():
        return
    var key: Vector2i = pending.pop_front()
    var rng := RandomNumberGenerator.new()
    rng.seed = hash(key) + terrain.noise_seed
    var chunk := _chunk((Vector2(key) + Vector2.ONE * 0.5) * CHUNK, rng)
    active[key] = chunk
    if chunk:
        add_child(chunk)


func _chunk(center: Vector2, rng: RandomNumberGenerator) -> MultiMeshInstance3D:
    var buf := PackedFloat32Array()
    buf.resize(per_chunk * 12)
    var count := 0
    var min_y := INF
    var max_y := -INF

    for i in per_chunk:
        var lx := rng.randf_range(-CHUNK * 0.5, CHUNK * 0.5)
        var lz := rng.randf_range(-CHUNK * 0.5, CHUNK * 0.5)
        var wx := center.x + lx
        var wz := center.y + lz
        if absf(wx) >= terrain.HALF-2 or absf(wz) >= terrain.HALF-2 or terrain.is_path(wx, wz):
            continue
        if _in_hole(wx, wz, holes):
            continue
        var slope: float = terrain.get_slope(wx, wz)
        if slope > 0.3:
            continue
        var h: float = terrain.get_height(wx, wz)
        if h > 18.0:
            continue

        var rot := rng.randf() * TAU
        var s := rng.randf_range(0.7, 1.3)
        var sy := s * rng.randf_range(0.68, 1.28) * (0.87 + 0.21 * sin(wx*0.62+wz*0.37))
        var c := cos(rot)
        var sn := sin(rot)
        var o := count * 12
        # Transform3D 행 우선 3x4: [basis 행 | origin]
        buf[o + 0] = c * s;   buf[o + 1] = 0.0; buf[o + 2] = sn * s;  buf[o + 3] = lx
        buf[o + 4] = 0.0;     buf[o + 5] = sy;  buf[o + 6] = 0.0;     buf[o + 7] = h - 0.05
        buf[o + 8] = -sn * s; buf[o + 9] = 0.0; buf[o + 10] = c * s;  buf[o + 11] = lz
        count += 1
        min_y = minf(min_y, h)
        max_y = maxf(max_y, h)

    if count == 0:
        return null
    buf.resize(count * 12)

    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.mesh = mesh
    mm.instance_count = count
    mm.buffer = buf

    var mmi := MultiMeshInstance3D.new()
    mmi.multimesh = mm
    mmi.position = Vector3(center.x, 0.0, center.y)
    mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    mmi.custom_aabb = AABB(Vector3(-CHUNK * 0.5 - 1.0, min_y - 1.0, -CHUNK * 0.5 - 1.0),
            Vector3(CHUNK + 2.0, max_y - min_y + 3.0, CHUNK + 2.0))
    # 셰이더는 뿌리, 엔진은 AABB 중심을 기준으로 거리를 계산한다.
    mmi.visibility_range_end = fade_end + mmi.custom_aabb.size.length() * 0.5
    return mmi



## holes: Vector3(x, z, 반지름) 원 안엔 풀을 심지 않음 (동굴 자리)
static func _in_hole(x: float, z: float, holes: Array[Vector3]) -> bool:
    for h in holes:
        if Vector2(x - h.x, z - h.y).length() < h.z:
            return true
    return false


## 가닥 3개를 120°씩 돌려 묶은 풀 덩어리. UV.y: 뿌리 1 → 끝 0
func _make_clump_mesh() -> ArrayMesh:
    var verts := PackedVector3Array()
    var uvs := PackedVector2Array()
    var normals := PackedVector3Array()
    var idx := PackedInt32Array()

    var offsets: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0.08, 0, 0.05), Vector3(-0.06, 0, 0.07)]
    var blade_heights: Array[float] = [0.55, 0.45, 0.62]
    var rows: Array[float] = [0.0, 0.35, 0.7]
    var width := 0.095

    for b in 3:
        var rot := Basis(Vector3.UP, b * TAU / 3.0 + 0.3)
        var hgt := blade_heights[b]
        var start := verts.size()
        for t in rows:
            var half_w := width * (1.0 - t) * 0.5
            var bend_z := t * t * 0.12
            for side: float in [-1.0, 1.0]:
                verts.append(offsets[b] + rot * Vector3(side * half_w, t * hgt, bend_z))
                uvs.append(Vector2((side + 1.0) * 0.5, 1.0 - t))
                normals.append(Vector3.UP)
        verts.append(offsets[b] + rot * Vector3(0.0, hgt, 0.12))
        uvs.append(Vector2(0.5, 0.0))
        normals.append(Vector3.UP)

        for r in 2:
            var a := start + r * 2
            idx.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
        idx.append_array(PackedInt32Array([start + 4, start + 6, start + 5]))

    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_INDEX] = idx
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return mesh
