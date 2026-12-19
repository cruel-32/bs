extends MeshInstance3D
## 발 궤적: 차는 발끝이 지나간 길을 띠로 그리고 천천히 사라진다 (발이 안 닿아도 이 궤적 근처는 공격 판정, hero_combat.gd)
## add_point(발끝, 발목) 를 프레임마다 넣는다. 점은 LIFE 초 뒤 사라짐

const LIFE := 0.24
var color := Color(1.0, 1.0, 1.0, 0.88)
var _pts: Array = []        # [끝, 안쪽, 넣은 시각, stroke_id]
var _t := 0.0
var _stroke := 0
var _im := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = false
	material_override = mat
	global_transform = Transform3D.IDENTITY


func new_stroke() -> void:
	_stroke += 1


func add_point(tip: Vector3, inner: Vector3) -> void:
	_pts.append([tip, tip.lerp(inner, 0.78), _t, _stroke])


## 반듯한 호(슬래시 아크)용: 바깥·안쪽 좌표를 그대로 넣어 두께를 일정하게 유지
func add_exact(outer: Vector3, inner: Vector3) -> void:
	_pts.append([outer, inner, _t, _stroke])


## 최근 점들 (판정용)
func recent_points(within := 0.12) -> Array:
	var out: Array = []
	for p in _pts:
		if _t - float(p[2]) <= within:
			out.append(p[0])
	return out


func _process(delta: float) -> void:
	_t += delta
	while not _pts.is_empty() and _t - float(_pts[0][2]) > LIFE:
		_pts.pop_front()
	_im.clear_surfaces()
	if _pts.size() < 2:
		return
	var run: Array = []
	var cur_id := int(_pts[0][3])
	for p in _pts:
		var sid := int(p[3])
		if sid != cur_id:
			_draw_strip(run)
			run = []
			cur_id = sid
		run.append(p)
	_draw_strip(run)


func _draw_strip(run: Array) -> void:
	if run.size() < 2:
		return
	var n := run.size()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n:
		var p: Array = run[i]
		var a := clampf(1.0 - (_t - float(p[2])) / LIFE, 0.0, 1.0)
		var edge := 1.0
		if i == 0:
			edge = 0.25
		elif i == n - 1:
			edge = 0.85
		var c := Color(color.r, color.g, color.b, color.a * a * a * edge)
		_im.surface_set_color(c)
		_im.surface_add_vertex(p[0])
		_im.surface_set_color(Color(c.r, c.g, c.b, 0.0))
		_im.surface_add_vertex(p[1])
	_im.surface_end()
