extends Node3D
## VRoid(VRM) 모델 겉모습. 모델에는 애니메이션이 없으므로 휴머노이드 뼈를 코드로 움직여 걷기·달리기·점프를 연출한다.
## - 뼈 찾기: 가져오기 플러그인(addons/vrm_import)이 남긴 휴머노이드 표(meta "vrm_humanoid")를 먼저 쓰고,
##   없으면(.glb 로 이름만 바꾼 경우) VRoid 뼈 이름(J_Bip_L_UpperLeg 등)으로 찾는다.
## - 재질: spw 툰 조명(shaders/toon_tex.gdshader)으로 바꾸고, 불투명 재질에만 외곽선을 붙인다.
## - 흔들림: J_Sec_* 뼈 사슬(VRoid 머리카락·치마, 기본 캐릭터의 옆머리·치마)을 SpringBoneSimulator3D 로 흔들고,
##   허벅지·머리에 충돌 구를 달아 치마·머리카락이 몸을 뚫지 않게 한다.
## - 눈 깜빡임: 이름에 EYE_Close / Blink 가 들어간 블렌드셰이프를 몇 초마다 잠깐 켠다.
## 모델 앞 = -Z (VRM 1.0 은 +Z 를 보고 있어 180° 돌린다).

const Toon := preload("res://scripts/world/toon.gd")
const TOON_TEX := preload("res://shaders/toon_tex.gdshader")
const STOCKING := preload("res://shaders/stocking.gdshader")
const TOON_CHAR := preload("res://shaders/toon_char.gdshader")   # 텍스처 캐릭터용 3단 셀 명암
const OUTLINE_COLOR := Color(0.36, 0.22, 0.22)

## 이 뼈들만 움직인다 (VRM 휴머노이드 이름 → VRoid 기본 뼈 이름)
const BONES := {
	"hips": "J_Bip_C_Hips", "spine": "J_Bip_C_Spine", "chest": "J_Bip_C_Chest", "head": "J_Bip_C_Head",
	"leftUpperLeg": "J_Bip_L_UpperLeg", "rightUpperLeg": "J_Bip_R_UpperLeg",
	"leftLowerLeg": "J_Bip_L_LowerLeg", "rightLowerLeg": "J_Bip_R_LowerLeg",
	"leftUpperArm": "J_Bip_L_UpperArm", "rightUpperArm": "J_Bip_R_UpperArm",
	"leftLowerArm": "J_Bip_L_LowerArm", "rightLowerArm": "J_Bip_R_LowerArm",
	"leftShoulder": "J_Bip_L_Shoulder", "rightShoulder": "J_Bip_R_Shoulder",
	"leftFoot": "J_Bip_L_Foot", "rightFoot": "J_Bip_R_Foot",
	"neck": "J_Bip_C_Neck", "upperChest": "J_Bip_C_UpperChest",
}
## 손가락 (VRoid 이름 J_Bip_L_Index1 …). 없는 모델이면 그냥 건너뜀
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Little"]
## 주먹 쥘 때 마디별 굽힘 각도(라디안): 뿌리·가운데·끝
const CURL := {"Thumb": [0.6, 0.7, 0.7], "Index": [1.35, 1.6, 1.0], "Middle": [1.45, 1.65, 1.0],
	"Ring": [1.5, 1.65, 1.0], "Little": [1.55, 1.6, 1.0]}

## 주먹 쥐기 정도 0(편 손)~1(주먹). 0 이상으로 정하면 그 값으로 고정, -1 이면 걸음에 맞춰 자동
var grip_override := -1.0

var root_scene: Node3D
var skel: Skeleton3D
var _idx := {}          # 휴머노이드 이름 → 뼈 번호
var _rest_global := {}  # 뼈 번호 → 휴식 자세 전역 Basis
var _hips_rest_pos := Vector3.ZERO
var _fwd := -1.0        # 스켈레톤 공간에서 모델 앞이 -Z 면 -1, +Z 면 +1
var _phase := 0.0
var _t := 0.0
var _pose := {}
var _blink_shapes: Array = []   # [MeshInstance3D, 블렌드셰이프 번호]
var _blink_in := 2.0
var _blink_t := -1.0
var springs: SpringBoneSimulator3D


func setup(scene_root: Node) -> void:
	root_scene = scene_root as Node3D
	add_child(scene_root)
	var spec := int(scene_root.get_meta("vrm_spec", 0))
	var meta_bones: Dictionary = scene_root.get_meta("vrm_humanoid", {})
	skel = _find_skeleton(scene_root)
	if skel == null:
		push_warning("VRM: Skeleton3D 를 찾지 못했습니다 (움직임 없음)")
		return
	for key in BONES:
		var name_: String = meta_bones.get(key, BONES[key])
		var i := skel.find_bone(name_)
		if i < 0:
			i = skel.find_bone(BONES[key])
		if i >= 0:
			_idx[key] = i
			_rest_global[i] = skel.get_bone_global_rest(i).basis.orthonormalized()
	for side in ["L", "R"]:
		for f in FINGERS:
			for n in [1, 2, 3]:
				var fi := skel.find_bone("J_Bip_%s_%s%d" % [side, f, n])
				if fi >= 0:
					_idx["%s_%s%d" % [side, f, n]] = fi
					_rest_global[fi] = skel.get_bone_global_rest(fi).basis.orthonormalized()
	if _idx.has("hips"):
		_hips_rest_pos = skel.get_bone_rest(_idx.hips).origin

	# 앞 방향: 메타가 있으면 VRM 버전으로, 없으면 발가락/코 쪽 대신 VRoid 관례(0.x = -Z)로 본다
	_fwd = 1.0 if spec == 1 else -1.0
	if _fwd > 0.0:
		root_scene.rotation.y = PI
	_apply_toon(scene_root)
	_find_blink(scene_root)
	_setup_springs()


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null


func _apply_toon(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			if src is BaseMaterial3D:
				mi.set_surface_override_material(s, _toon_from(src))
	for c in n.get_children():
		_apply_toon(c)


func _toon_from(src: BaseMaterial3D) -> Material:
	var mname := src.resource_name.to_lower()
	if "stocking" in mname or "tights" in mname:
		var sm := ShaderMaterial.new()
		sm.shader = STOCKING
		sm.set_shader_parameter("albedo", src.albedo_color)
		sm.set_shader_parameter("shade_softness", 0.08)
		sm.set_shader_parameter("rim_strength", 0.3)
		if Toon.outline_enabled:
			sm.next_pass = Toon.outline(src.albedo_color, 1.6)
		return sm
	var m := ShaderMaterial.new()
	var textured := src.albedo_texture != null
	m.shader = TOON_CHAR if textured else TOON_TEX
	m.set_shader_parameter("albedo", src.albedo_color)
	var tex := src.albedo_texture
	if tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		tex = ImageTexture.create_from_image(img)
	m.set_shader_parameter("albedo_tex", tex)
	if not textured:
		m.set_shader_parameter("shade_softness", 0.08)
		m.set_shader_parameter("rim_strength", 0.25)
	var opaque := src.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	m.set_shader_parameter("alpha_cut", 0.0 if opaque else 0.5)
	if src.cull_mode == BaseMaterial3D.CULL_DISABLED:
		m.render_priority = 0
	if opaque and Toon.outline_enabled:
		# 텍스처 없는 단색 재질(기본 캐릭터)은 바탕색에 맞춘 진한 선, 텍스처 재질(VRoid)은 공통 선
		if textured:
			m.next_pass = Toon.outline(OUTLINE_COLOR, 1.1)   # 텍스처 캐릭터: 가는 갈색 선
		else:
			m.next_pass = Toon.outline(src.albedo_color, 1.6)
	return m


# ---------------------------------------------------------------- 눈 깜빡임
func _find_blink(n: Node) -> void:
	if n is MeshInstance3D and n.mesh is ArrayMesh:
		var am := n.mesh as ArrayMesh
		for i in am.get_blend_shape_count():
			var bn := String(am.get_blend_shape_name(i)).to_lower()
			if bn.ends_with("eye_close") or bn == "blink" or bn.ends_with("_blink"):
				_blink_shapes.append([n, i])
	for c in n.get_children():
		_find_blink(c)


func _update_blink(delta: float) -> void:
	if _blink_shapes.is_empty():
		return
	var w := 0.0
	if _blink_t >= 0.0:
		_blink_t += delta
		const DUR := 0.16
		w = sin(clampf(_blink_t / DUR, 0.0, 1.0) * PI)
		if _blink_t >= DUR:
			_blink_t = -1.0
			_blink_in = randf_range(1.8, 5.0)
	else:
		_blink_in -= delta
		if _blink_in <= 0.0:
			_blink_t = 0.0
	for e in _blink_shapes:
		(e[0] as MeshInstance3D).set_blend_shape_value(e[1], w)


# ---------------------------------------------------------------- 흔들림 (스프링 본)
## J_Sec_* 사슬마다 하나씩: 부모가 J_Sec 가 아닌 뼈가 뿌리, 첫 자식을 따라 내려간 끝이 끝 뼈
func _setup_springs() -> void:
	var roots: Array[int] = []
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		var p := skel.get_bone_parent(i)
		if n.begins_with("J_Sec_") and (p < 0 or not skel.get_bone_name(p).begins_with("J_Sec_")):
			roots.append(i)
	if roots.is_empty():
		return
	springs = SpringBoneSimulator3D.new()
	springs.name = "Springs"
	skel.add_child(springs)
	# 충돌 구: 허벅지(치마), 머리·가슴(머리카락)
	var cols := []
	for side in ["left", "right"]:
		if _idx.has(side + "UpperLeg") and _idx.has(side + "LowerLeg"):
			for t in [0.12, 0.42, 0.72]:
				cols.append(_add_sphere(_idx[side + "UpperLeg"], _idx[side + "LowerLeg"], t, 0.078 - t * 0.03))
	if _idx.has("head"):
		cols.append(_add_sphere(_idx.head, -1, 0.0, 0.10, Vector3(0, 0.09, 0)))
	if _idx.has("upperChest"):
		cols.append(_add_sphere(_idx.upperChest, -1, 0.0, 0.11, Vector3.ZERO))

	springs.setting_count = roots.size()
	for k in roots.size():
		var r: int = roots[k]
		var e := r
		while true:
			var ch := skel.get_bone_children(e)
			if ch.is_empty():
				break
			e = ch[0]
		var skirt := "skirt" in skel.get_bone_name(r).to_lower()
		springs.set_root_bone(k, r)
		springs.set_end_bone(k, e)
		springs.set_extend_end_bone(k, true)
		springs.set_end_bone_length(k, 0.03)
		springs.set_stiffness(k, 1.6 if skirt else 0.9)
		springs.set_drag(k, 0.45 if skirt else 0.35)
		springs.set_gravity(k, 0.4 if skirt else 0.25)
		springs.set_radius(k, 0.02 if skirt else 0.012)
		springs.set_enable_all_child_collisions(k, true)


## 뼈 a 에서 b 쪽으로 t 만큼 간 곳(또는 a 의 offset 위치)에 충돌 구
func _add_sphere(a: int, b: int, t: float, radius: float, offset := Vector3.ZERO) -> Node:
	var c := SpringBoneCollisionSphere3D.new()
	springs.add_child(c)
	c.bone = a
	c.radius = radius
	var ga := skel.get_bone_global_rest(a)
	var at := ga.origin + offset
	if b >= 0:
		at = ga.origin.lerp(skel.get_bone_global_rest(b).origin, t)
	c.position_offset = ga.affine_inverse() * at
	return c


# ---------------------------------------------------------------- 뼈 움직임
## 스켈레톤 공간에서의 회전 rm 을 뼈 휴식 자세에 얹는다 (부모가 휴식 자세일 때 정확, 사슬에선 근사)
func _rot(key: String, rm: Basis) -> void:
	if not _idx.has(key):
		return
	var i: int = _idx[key]
	var g: Basis = _rest_global[i]
	var rest := skel.get_bone_rest(i).basis
	skel.set_bone_pose_rotation(i, (rest * (g.inverse() * rm * g)).get_rotation_quaternion())


## 손가락 굽히기: 손등이 바깥, 손바닥이 몸 쪽인 차렷 자세 기준. 네 손가락은 앞뒤 축(Z),
## 엄지는 좌우 축(X)으로 돌려 손바닥 쪽으로 감는다. f = 모델 앞 방향 부호
func _curl_fingers(grip: float, f: float) -> void:
	for side in ["L", "R"]:
		var sgn := 1.0 if side == "L" else -1.0
		for fname in FINGERS:
			var angs: Array = CURL[fname]
			for n in [1, 2, 3]:
				var key := "%s_%s%d" % [side, fname, n]
				if not _idx.has(key):
					continue
				var a: float = angs[n - 1] * grip
				if fname == "Thumb":
					_rot(key, Basis(Vector3.RIGHT, -a * f) * Basis(Vector3.BACK, a * 0.6 * sgn * f))
				else:
					_rot(key, Basis(Vector3.BACK, a * sgn * f))


func _ease(key: String, target: float, rate: float, delta: float) -> float:
	var v: float = _pose.get(key, target)
	v = lerpf(v, target, 1.0 - exp(-rate * delta))
	_pose[key] = v
	return v


## 팔을 T자세에서 몸 옆으로 내리는 회전 (위팔 → 아래팔 방향을 아래쪽으로)
func _arm_down(upper: String, lower: String, side: float, inward := 0.0) -> Basis:
	if not (_idx.has(upper) and _idx.has(lower)):
		return Basis.IDENTITY
	var a := skel.get_bone_global_rest(_idx[upper]).origin
	var b := skel.get_bone_global_rest(_idx[lower]).origin
	var dir := (b - a).normalized()
	var out := signf(dir.x) if absf(dir.x) > 0.01 else side
	var want := Vector3((0.16 - inward) * out, -1.0, 0.0).normalized()
	return Basis(Quaternion(dir, want))


func animate(move01: float, run01: float, on_floor: bool, vy: float, delta: float) -> void:
	if skel == null:
		return
	_t += delta
	_update_blink(delta)
	var freq := lerpf(1.75, 2.7, run01)
	_phase = fmod(_phase + delta * TAU * freq * maxf(move01, 0.0001), TAU)
	var amp := move01 * (0.42 + run01 * 0.48)
	var s := sin(_phase)
	var c := cos(_phase)
	# 앞으로 차는 회전 = 스켈레톤 X축 기준, 앞 방향 부호에 맞춤
	var f := -_fwd
	var idle := 1.0 - move01
	var breath := sin(_t * 2.2)

	var ll := s * amp
	var lr := -s * amp
	var kl := -amp * 1.35 * maxf(0.0, sin(_phase + 1.9)) - 0.06 * move01
	var kr := -amp * 1.35 * maxf(0.0, sin(_phase + PI + 1.9)) - 0.06 * move01
	# 발목: 힐이라 발끝이 땅을 향하게, 차고 나갈 때 살짝 더 폄
	var fl := 0.25 * amp * maxf(0.0, -sin(_phase + 0.6))
	var fr := 0.25 * amp * maxf(0.0, sin(_phase + 0.6))
	var al := -s * amp * (0.55 + run01 * 0.4)
	var ar := s * amp * (0.55 + run01 * 0.4)
	var el := 0.12 + 0.08 * move01 + run01 * 1.0
	var lean := -0.03 * move01 - 0.15 * run01
	var bob := absf(c) * 0.025 * amp
	var sway := s * 0.05 * move01 * (1.0 - run01 * 0.6)     # 걸을 때 골반 좌우 기울기 (힐 걸음)
	var twist := s * 0.10 * amp                              # 어깨는 골반과 반대로 비틈
	var arm_in := 0.05 * idle                                 # 서 있을 땐 팔을 몸 쪽으로
	if not on_floor:
		ll = 0.55; kl = -0.9; lr = -0.15; kr = -0.35
		al = -0.3; ar = -0.3; el = 0.5; fl = 0.3; fr = 0.2
		lean = 0.05 if vy > 0.0 else -0.05
		bob = 0.0; sway = 0.0; twist = 0.0
	var r := 14.0
	ll = _ease("ll", ll, r, delta); lr = _ease("lr", lr, r, delta)
	kl = _ease("kl", kl, r, delta); kr = _ease("kr", kr, r, delta)
	fl = _ease("fl", fl, r, delta); fr = _ease("fr", fr, r, delta)
	al = _ease("al", al, r, delta); ar = _ease("ar", ar, r, delta)
	el = _ease("el", el, r, delta)
	lean = _ease("lean", lean, 8.0, delta)
	bob = _ease("bob", bob, 20.0, delta)
	sway = _ease("sway", sway, 12.0, delta)
	twist = _ease("twist", twist, 12.0, delta)
	arm_in = _ease("arm_in", arm_in, 4.0, delta)

	_rot("leftUpperLeg", Basis(Vector3.RIGHT, ll * f) * Basis(Vector3.BACK, -sway * f))
	_rot("rightUpperLeg", Basis(Vector3.RIGHT, lr * f) * Basis(Vector3.BACK, -sway * f))
	_rot("leftLowerLeg", Basis(Vector3.RIGHT, kl * f))
	_rot("rightLowerLeg", Basis(Vector3.RIGHT, kr * f))
	# 손가락: 서 있거나 걸을 땐 살짝 구부린 편한 손, 달릴수록 주먹
	var g_target := grip_override if grip_override >= 0.0 else lerpf(0.18, 0.9, run01)
	_pose["grip"] = g_target if not _pose.has("grip") else _pose["grip"]
	var grip := _ease("grip", g_target, 10.0, delta)
	_curl_fingers(grip, f)
	_rot("leftFoot", Basis(Vector3.RIGHT, fl * f))
	_rot("rightFoot", Basis(Vector3.RIGHT, fr * f))
	var down_l := _arm_down("leftUpperArm", "leftLowerArm", 1.0, arm_in)
	var down_r := _arm_down("rightUpperArm", "rightLowerArm", 1.0, arm_in)
	_rot("leftUpperArm", Basis(Vector3.RIGHT, al * f) * down_l)
	_rot("rightUpperArm", Basis(Vector3.RIGHT, ar * f) * down_r)
	_rot("leftLowerArm", Basis(Vector3.RIGHT, el * f))
	_rot("rightLowerArm", Basis(Vector3.RIGHT, el * f))
	_rot("spine", Basis(Vector3.RIGHT, lean * f) * Basis(Vector3.UP, twist) * Basis(Vector3.BACK, sway * 0.6 * f))
	_rot("upperChest", Basis(Vector3.RIGHT, breath * 0.012 * idle * f))
	_rot("head", Basis(Vector3.RIGHT, -lean * 0.6 * f) * Basis(Vector3.UP, -twist * 0.6)
			* Basis(Vector3.BACK, sin(_t * 0.7) * 0.03 * idle))
	if _idx.has("hips"):
		_rot("hips", Basis(Vector3.BACK, -sway * f) * Basis(Vector3.UP, -twist * 0.5))
		skel.set_bone_pose_position(_idx.hips, _hips_rest_pos + Vector3.UP * (bob + breath * 0.002 * idle))
