extends Node3D
## 가드 이펙트: 몸 앞에 반투명 육각 무늬 방패가 가운데서 퍼지며 나타났다가, 가드가 풀리면 조각으로 흩어진다.
## hero_combat 가 show_shield() / hide_shield() 를 부름. 퍼펙트 가드면 set_perfect(true) 로 금빛 번쩍임.

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
uniform float appear = 1.0;      // 0..1 가운데서 퍼지며 나타남
uniform float dissolve = 0.0;    // 0..1 칸마다 흩어져 사라짐
uniform float flash = 0.0;       // 막은 순간·퍼펙트 번쩍임
uniform vec4 tint : source_color = vec4(0.55, 0.82, 1.0, 1.0);
uniform vec4 gold : source_color = vec4(1.0, 0.86, 0.45, 1.0);
uniform float perfect = 0.0;
uniform float faint = 0.3;      // 평소 방패 진하기 (12-16 사용자: 거의 안 보이게)

void vertex() {
	// 몸을 감싸듯 가장자리가 뒤로 휘어진 방패
	VERTEX.z += VERTEX.x * VERTEX.x * 0.55 + VERTEX.y * VERTEX.y * 0.12;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// 육각 격자: xy = 칸 번호, z = 칸 가장자리까지 거리
vec3 hexgrid(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 id = p - g;
	vec2 q = abs(g);
	float edge = 0.5 - max(dot(q, normalize(r)), q.x);
	return vec3(id, edge);
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0;   // 위 = +1
	// 방패 모양: 위는 둥글고 아래는 뾰족
	float hw = p.y > 0.05 ? 0.92 * sqrt(clamp(1.0 - pow((p.y - 0.05) / 0.95, 2.0), 0.0, 1.0))
	                      : 0.92 * (1.0 - pow(clamp((0.05 - p.y) / 1.05, 0.0, 1.0), 1.3));
	float d = abs(p.x) - hw;
	if (d > 0.0 || p.y < -1.0) discard;
	vec3 hx = hexgrid(p * 5.5);
	float cell = hash(hx.xy);
	float r = length(p * vec2(1.0, 0.85));
	// 나타남: 가운데서 바깥으로
	float show = smoothstep(r - 0.15, r, appear * 1.35);
	// 흩어짐: 칸마다 다른 때에 꺼짐 (바깥 칸부터 조금 먼저)
	float keep = smoothstep(dissolve - 0.08, dissolve + 0.02, cell * 0.85 + (1.0 - r) * 0.15);
	float line = 1.0 - smoothstep(0.0, 0.06, hx.z);
	float rim = smoothstep(-0.14, 0.0, d);
	float sweep = smoothstep(0.1, 0.0, abs(r - mod(TIME * 1.6, 1.6)));
	vec3 col = mix(tint.rgb, gold.rgb, perfect);
	float a = (0.05 + 0.12 * line + 0.55 * rim + 0.08 * sweep) * faint + 0.8 * flash * (0.3 + 0.7 * line + rim);
	ALBEDO = col * (1.0 + rim * 0.6 + flash * 0.8) + vec3(flash * 0.4);
	ALPHA = clamp(a * show * keep, 0.0, 1.0);
}
"""

const APPEAR_TIME := 0.09
const DELAY := 0.15          ## 누르고 이만큼 뒤에 나타남 (12-16 사용자: 따닥 점프 땐 안 보이게 늦게)
const DISSOLVE_TIME := 0.32
const SHARDS := 14

var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _t := 0.0
var _state := "off"        ## off | on | out
var _flash := 0.0
var _shards: Array = []    ## [{node, vel, spin, t}]
var _shard_mat: StandardMaterial3D
var fx_root: Node          ## 조각을 붙일 곳 (월드). hero_combat 가 넣음


func _ready() -> void:
	_mesh = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.05, 1.25)
	q.subdivide_width = 12
	q.subdivide_depth = 12
	_mesh.mesh = q
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# QuadMesh 앞면은 +Z. 모델 앞(-Z)을 보게 뒤집음 → 휘어진 가장자리가 몸 쪽으로
	_mesh.rotation.y = PI
	add_child(_mesh)
	_shard_mat = StandardMaterial3D.new()
	_shard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shard_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shard_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	visible = false


func show_shield() -> void:
	_state = "on"
	_t = -DELAY
	_flash = 0.0
	_mat.set_shader_parameter("perfect", 0.0)
	_mat.set_shader_parameter("dissolve", 0.0)
	_mat.set_shader_parameter("appear", 0.0)
	visible = true


func set_perfect(on: bool) -> void:
	_mat.set_shader_parameter("perfect", 1.0 if on else 0.0)
	if on:
		_flash = 1.0


## 막았을 때: 몸을 감싼 마나 실드가 번쩍 드러나고 맞은 곳에서 물결이 퍼짐
func block_flash(hit_at: Vector3) -> void:
	_mesh.visible = true
	_flash = maxf(_flash, 0.9)
	_spawn_bubble(hit_at, false)


## 퍼펙트 가드: 금빛 실드 + 큰 물결 + 바닥 충격파 고리 + 조각 폭발
func perfect_burst(hit_at: Vector3) -> void:
	_mesh.visible = true
	set_perfect(true)
	_spawn_bubble(hit_at, true)
	_spawn_ring()
	_spawn_shards(26, true)


func hide_shield() -> void:
	if _state != "on":
		return
	if _t < 0.0:        # 나타나기 전에 풀림 (따닥 점프): 흔적 없이
		_state = "off"
		visible = not _shards.is_empty() or not _bubbles.is_empty()
		return
	_state = "out"
	_t = 0.0
	_spawn_shards(6, false)


func _process(delta: float) -> void:
	_t += delta
	_flash = maxf(0.0, _flash - delta * 4.0)
	if _state == "on":
		var k := clampf(_t / APPEAR_TIME, 0.0, 1.0)
		_mesh.visible = _t >= 0.0
		_mat.set_shader_parameter("appear", k)
		var pop := 1.0 + 0.18 * (1.0 - k) * (1.0 - k)
		_mesh.scale = Vector3(pop, pop, 1.0)
	elif _state == "out":
		var k := clampf(_t / DISSOLVE_TIME, 0.0, 1.0)
		_mat.set_shader_parameter("dissolve", k)
		_mesh.scale = Vector3.ONE * (1.0 + 0.12 * k)
		if k >= 1.0:
			_state = "off"
			visible = _shards.size() > 0
	_mat.set_shader_parameter("flash", _flash)
	_update_shards(delta)
	_update_bubbles(delta)


## 흩어지는 조각: 방패 위 아무 곳에서 바깥·위로 날아가며 돌고 옅어짐 (월드에 남음)
func _spawn_shards(count := SHARDS, big := false) -> void:
	var col: Color = Color(1.0, 0.86, 0.45) if float(_mat.get_shader_parameter("perfect")) > 0.5 else Color(0.6, 0.85, 1.0)
	var parent: Node = fx_root if fx_root else get_parent()
	_shard_mat.albedo_color = Color(col, 0.9 if big else 0.35)
	for i in count:
		var m := MeshInstance3D.new()
		var pm := PrismMesh.new()
		var sz := randf_range(0.05, 0.11) * (1.6 if big else 1.0)
		pm.size = Vector3(sz, sz * 1.15, 0.005)
		m.mesh = pm
		m.material_override = _shard_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var local := Vector3(randf_range(-0.42, 0.42), randf_range(-0.5, 0.5), 0.0)
		parent.add_child(m)
		m.global_position = global_transform * local
		var out: Vector3 = global_basis * Vector3(local.x * 2.2, local.y * 1.2 + 0.6, -randf_range(0.6, 1.4)) * (2.2 if big else 1.0)
		_shards.append({"node": m, "vel": out, "spin": randf_range(-14.0, 14.0), "t": 0.0, "life": randf_range(0.3, 0.5)})
	visible = true


func _update_shards(delta: float) -> void:
	var keep: Array = []
	for s in _shards:
		s.t += delta
		var n: MeshInstance3D = s.node
		if s.t >= s.life or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			continue
		s.vel *= exp(-3.0 * delta)
		n.global_position += s.vel * delta
		n.rotation.z += s.spin * delta
		var k: float = s.t / s.life
		n.scale = Vector3.ONE * (1.0 - k * 0.6)
		n.transparency = k
		keep.append(s)
	_shards = keep
	if _shards.is_empty() and _bubbles.is_empty() and _state == "off":
		visible = false


const BUBBLE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;
uniform vec4 col : source_color = vec4(0.35, 0.7, 1.0, 1.0);
uniform vec3 hit = vec3(0.0, 0.0, -1.0);   // 맞은 곳 (공 기준 방향)
uniform float t = 0.0;                     // 0..1 진행
uniform float power = 1.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	vec3 n = normalize(lp);
	float ang = acos(clamp(dot(n, normalize(hit)), -1.0, 1.0));    // 맞은 곳에서 떨어진 각도
	float wave = smoothstep(0.35, 0.0, abs(ang - t * 3.4)) * (1.0 - t);
	float near = smoothstep(1.2, 0.0, ang) * (1.0 - t);
	// 육각 느낌 격자
	vec2 g = vec2(atan(n.z, n.x) * 4.0, n.y * 7.0);
	vec2 f = abs(fract(g) - 0.5);
	float line = smoothstep(0.42, 0.5, max(f.x, f.y));
	float fade = 1.0 - smoothstep(0.55, 1.0, t);
	float a = (fres * 0.9 + line * 0.35 * (0.4 + near) + wave * 1.4 + near * 0.5) * fade * power;
	ALBEDO = col.rgb * (1.0 + wave * 1.5);
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

var _bubbles: Array = []   ## [{node, mat, t, life, big}]


func _spawn_bubble(hit_at: Vector3, big: bool) -> void:
	var parent: Node = fx_root if fx_root else get_parent()
	var m := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.85
	sp.height = 1.9
	sp.radial_segments = 32
	sp.rings = 16
	m.mesh = sp
	var sh := Shader.new()
	sh.code = BUBBLE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("col", Color(1.0, 0.8, 0.35) if big else Color(0.35, 0.7, 1.0))
	mat.set_shader_parameter("power", 1.25 if big else 1.0)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	var body := get_parent() as Node3D       # 모델 (발 기준)
	var center := body.global_position + Vector3.UP * 0.95 if body else global_position
	m.global_position = center
	mat.set_shader_parameter("hit", (hit_at - center).normalized())
	_bubbles.append({"node": m, "mat": mat, "t": 0.0, "life": 0.55 if big else 0.4, "big": big, "center": center})
	visible = true


func _spawn_ring() -> void:
	var parent: Node = fx_root if fx_root else get_parent()
	var m := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 6
	m.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.85, 0.45, 1.0)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	var body := get_parent() as Node3D
	m.global_position = (body.global_position if body else global_position) + Vector3.UP * 0.15
	m.scale = Vector3(0.3, 0.05, 0.3)
	_bubbles.append({"node": m, "mat": mat, "t": 0.0, "life": 0.45, "ring": true})


func _update_bubbles(delta: float) -> void:
	var keep: Array = []
	for b in _bubbles:
		b.t += delta
		var n: MeshInstance3D = b.node
		var k: float = b.t / b.life
		if k >= 1.0 or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			continue
		if b.get("ring", false):
			var r := lerpf(0.3, 3.0, 1.0 - pow(1.0 - k, 3.0))
			n.scale = Vector3(r, 0.05, r)
			(b.mat as StandardMaterial3D).albedo_color.a = 1.0 - k
		else:
			b.mat.set_shader_parameter("t", k)
			var s := lerpf(0.92, 1.08 if not b.big else 1.25, 1.0 - pow(1.0 - k, 2.0))
			n.scale = Vector3.ONE * s
			var body := get_parent() as Node3D
			if body:
				n.global_position = body.global_position + Vector3.UP * 0.95
		keep.append(b)
	_bubbles = keep


func _exit_tree() -> void:
	for b in _bubbles:
		if is_instance_valid(b.node):
			b.node.queue_free()
	for s in _shards:
		if is_instance_valid(s.node):
			s.node.queue_free()
