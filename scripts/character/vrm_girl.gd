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
const MotionClips := preload("res://scripts/character/motion_clips.gd")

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
	"leftHand": "J_Bip_L_Hand", "rightHand": "J_Bip_R_Hand",
	"leftToes": "J_Bip_L_ToeBase", "rightToes": "J_Bip_R_ToeBase",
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

## 갈아입는 옷 (tools/blender/dress.py 로 만든 모델): 옷 조각 메시 Outfit_<옷>__<조각>(top·bottom·legwear·shoes), 몸 메시 Body.
## 조각마다 숨김 비트(extras hide_bit)가 있고, 몸 정점의 두 번째 UV(u)에 "이 조각을 입으면 숨길" 비트들이 들어 있다
var outfits: Array[String] = []        ## 이 모델이 가진 옷 이름 (파일 순서)
var outfit := ""                       ## 지금 고른 옷 ("" = 옷 없음)
var pieces := {}                       ## 옷 이름 → 조각 이름 배열
var worn := {}                         ## 지금 입은 조각 "옷__조각" → true
var _piece_nodes := {}                 ## "옷__조각" → MeshInstance3D
var _body: MeshInstance3D
var _body_full: Mesh
var _body_variants := {}               ## 숨김 비트 → 숨길 곳을 뺀 몸 메시
var _heel_pitch := 0.0                 ## 굽 높은 신발: 발목을 세우는 각도
var _heel_toe := 0.0                   ##   발가락은 반대로 눕힘
var _heel_lift := 0.0                  ##   그만큼 몸을 띄움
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
## 동작 클립 재생 상태: [{name, t, strength}] (위에 있을수록 나중에 덮음)
var _clips: Array = []
var talking := false            ## 켜 두면 대화 손동작 반복
var extra_clips := {}           ## 개발용: 코드 밖에서 넣는 임시 클립 (motion_clips.gd 와 같은 형식)
var _idle_time := 0.0
var _fidget_in := 9.0
var _prev_speed := 0.0
var _prev_yaw := 0.0
var _accel_lean := 0.0
var _turn_lean := 0.0
var _weight := 0.0              ## 대기 중 체중 싣는 쪽 (-1 오른발 ~ 1 왼발)
var _weight_target := 1.0
var _weight_in := 5.0
var _air_t := 0.0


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
	_find_outfits(scene_root)
	_find_blink(scene_root)
	_setup_springs()


func _find_outfits(n: Node) -> void:
	if n is MeshInstance3D:
		var nm := String(n.name)
		if nm.begins_with("Outfit_") and "__" in nm:
			var full := nm.substr(7)
			var o := full.get_slice("__", 0)
			if not outfits.has(o):
				outfits.append(o)
				pieces[o] = []
			(pieces[o] as Array).append(full.get_slice("__", 1))
			_piece_nodes[full] = n
		elif nm.begins_with("Body") and _body == null:
			_body = n
			_body_full = n.mesh
	for c in n.get_children():
		_find_outfits(c)
	if n == root_scene and not outfits.is_empty():
		set_outfit("")   # 기본은 옷 없이 공통 몸(속옷)만


## 옷 한 벌 입기 (조각 전부). "" 이면 옷 없이 몸만. 없는 이름이면 무시
func set_outfit(key: String) -> void:
	if key != "" and not pieces.has(key):
		return
	outfit = key
	worn.clear()
	if key != "":
		for pc in pieces[key]:
			worn["%s__%s" % [key, pc]] = true
	_apply_view()


## 조각 하나 입기/벗기 (확인용, 섞어 입기)
func set_piece(full: String, on: bool) -> void:
	if not _piece_nodes.has(full):
		return
	if on:
		worn[full] = true
	else:
		worn.erase(full)
	_apply_view()


## 확인용 보기: 0 전체(몸+옷), 1 몸만(옷이 덮는 곳도 다 보임), 2 옷만
var view_mode := 0


func set_view(mode: int) -> void:
	view_mode = mode
	_apply_view()


func _apply_view() -> void:
	var mask := 0
	_heel_pitch = 0.0
	_heel_toe = 0.0
	_heel_lift = 0.0
	for k in _piece_nodes:
		var node: MeshInstance3D = _piece_nodes[k]
		var on := worn.has(k)
		node.visible = on and view_mode != 1
		if on:
			var ex: Dictionary = node.get_meta("extras", {})
			mask |= 1 << int(ex.get("hide_bit", 0))
			_heel_pitch = maxf(_heel_pitch, float(ex.get("heel_pitch", 0.0)))
			_heel_toe = minf(_heel_toe, float(ex.get("heel_toe", 0.0)))
			_heel_lift = maxf(_heel_lift, float(ex.get("heel_lift", 0.0)))
	if root_scene:
		root_scene.position.y = _heel_lift
	if _body == null:
		return
	_body.visible = view_mode != 2
	for c in _body.get_parent().get_children():
		if c is MeshInstance3D and String(c.name).begins_with("Eyelids"):
			c.visible = view_mode != 2
	if mask == 0 or view_mode == 1:
		_body.mesh = _body_full
	else:
		if not _body_variants.has(mask):
			_body_variants[mask] = _body_without(mask)
		_body.mesh = _body_variants[mask]


## 몸 메시에서 입은 조각들이 덮는 삼각형(세 정점 모두 숨김 비트가 겹침)을 뺀 사본
func _body_without(mask: int) -> Mesh:
	var src := _body_full as ArrayMesh
	if src == null:
		return _body_full
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var bits = arrays[Mesh.ARRAY_TEX_UV2]
		var idx = arrays[Mesh.ARRAY_INDEX]
		if bits != null and idx != null and not (bits as PackedVector2Array).is_empty():
			var keep := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				var a: int = idx[t]
				var b: int = idx[t + 1]
				var c: int = idx[t + 2]
				if (int(bits[a].x) & mask) != 0 and (int(bits[b].x) & mask) != 0 and (int(bits[c].x) & mask) != 0:
					continue
				keep.append(a)
				keep.append(b)
				keep.append(c)
			arrays[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays)
		out.surface_set_material(s, src.surface_get_material(s))
		out.surface_set_name(s, src.surface_get_name(s))
	return out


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


## 동작 클립 재생 (motion_clips.gd 의 이름). strength 는 섞는 세기(착지 충격 등)
func play_action(name_: String, strength := 1.0) -> void:
	if not _clip_def(name_):
		return
	for c in _clips:
		if c.name == name_:
			c.t = 0.0
			c.strength = strength
			return
	_clips.append({"name": name_, "t": 0.0, "strength": strength})


func stop_action(name_: String) -> void:
	for c in _clips:
		if c.name == name_ and not c.has("stopping"):
			c.stopping = true
			var clip: Dictionary = _clip_def(name_)
			c.t = maxf(c.t, float(clip.len) - float(clip.get("fade", 0.2)))


func is_playing(name_: String) -> bool:
	for c in _clips:
		if c.name == name_:
			return true
	return false


func _clip_def(name_: String) -> Dictionary:
	if extra_clips.has(name_):
		return extra_clips[name_]
	return MotionClips.CLIPS.get(name_, {})


## 회피: dir = 모델 기준 방향 (x 오른쪽, y 앞)
func dodge(dir: Vector2) -> void:
	for n in ["dodge_front", "dodge_back", "dodge_left", "dodge_right"]:
		_clips = _clips.filter(func(c): return c.name != n)
	var name_ := "dodge_front"
	if absf(dir.x) > absf(dir.y):
		name_ = "dodge_right" if dir.x > 0.0 else "dodge_left"
	elif dir.y < 0.0:
		name_ = "dodge_back"
	play_action(name_)


func jump_start() -> void:
	play_action("jump_squat")


func land(impact: float) -> void:
	play_action("land", clampf(impact, 0.25, 1.0))


## 키프레임 한 채널 값 (smoothstep 보간). 채널이 적힌 키가 없으면 null
func _sample_channel(keys: Array, ch: String, t: float):
	var prev = null
	for k in keys:
		var d: Dictionary = k[1]
		if not d.has(ch):
			continue
		if float(k[0]) >= t:
			if prev == null:
				return d[ch]
			var t0: float = prev[0]
			var u := clampf((t - t0) / maxf(float(k[0]) - t0, 0.0001), 0.0, 1.0)
			u = u * u * (3.0 - 2.0 * u)
			return lerpf(prev[1], d[ch], u)
		prev = [float(k[0]), d[ch]]
	return null if prev == null else prev[1]


## 클립들을 기본 자세 P 위에 덮는다
func _apply_clips(P: Dictionary, delta: float, moving: bool) -> void:
	var keep: Array = []
	for c in _clips:
		var clip: Dictionary = _clip_def(c.name)
		var L: float = clip.len
		var loop: bool = clip.get("loop", false)
		if moving and clip.get("cancel_on_move", true) and not c.has("stopping"):
			c.stopping = true
			c.t = maxf(c.t, L - float(clip.get("fade", 0.2)))
		c.t += delta
		if c.t >= L:
			if loop and not c.has("stopping"):
				c.t = fmod(c.t, L)
			else:
				continue
		keep.append(c)
		var fade: float = clip.get("fade", 0.2)
		var w := 1.0
		if not loop or c.has("stopping"):
			w = minf(clampf(c.t / fade, 0.0, 1.0), clampf((L - c.t) / fade, 0.0, 1.0))
		else:
			w = clampf(c.t / fade, 0.0, 1.0) if not c.has("looped") else 1.0
			if c.t + delta >= L:
				c.looped = true
		w = w * w * (3.0 - 2.0 * w) * float(c.strength)
		var chans := {}
		for k in clip["keys"]:
			for ch in k[1]:
				chans[ch] = true
		for ch in chans:
			var v = _sample_channel(clip["keys"], ch, c.t)
			if v != null:
				P[ch] = lerpf(float(P.get(ch, 0.0)), float(v), w)
	_clips = keep


## 몸 전체 동작 계산 → 뼈에 적용.
## move01 걷기 속도 비율, run01 달리기 비율, vy 세로 속도
func animate(move01: float, run01: float, on_floor: bool, vy: float, delta: float) -> void:
	if skel == null or delta <= 0.0:
		return
	_t += delta
	_update_blink(delta)
	var moving := move01 > 0.08
	var idle := 1.0 - clampf(move01 * 1.5, 0.0, 1.0)

	# --- 가속·회전에 따른 몸 기울기 (관성)
	var speed := move01 + run01 * 1.3
	var acc := (speed - _prev_speed) / delta
	_prev_speed = speed
	_accel_lean = lerpf(_accel_lean, clampf(acc * 0.05, -0.25, 0.3), 1.0 - exp(-6.0 * delta))
	var yaw := global_rotation.y
	var yaw_rate := wrapf(yaw - _prev_yaw, -PI, PI) / delta
	_prev_yaw = yaw
	_turn_lean = lerpf(_turn_lean, clampf(yaw_rate * 0.05 * speed, -0.22, 0.22), 1.0 - exp(-8.0 * delta))

	# --- 걸음 주기: 실제 속도에 맞춰 진행 (발 미끄러짐 줄이기)
	var freq := lerpf(1.7, 2.4, run01) * clampf(0.55 + move01 * 0.45, 0.0, 1.0)
	if moving:
		_phase = fmod(_phase + delta * TAU * freq, TAU)
	var amp := move01 * (0.38 + run01 * 0.5)
	var s := sin(_phase)
	var c := cos(_phase)
	var s2 := sin(_phase * 2.0)
	var breath := sin(_t * 2.1)

	var P := {}
	# ---------------- 걷기·달리기
	# 다리: 앞뒤 흔들기 + 무릎은 뒤로 찰 때 굽힘 + 디딜 때 살짝 굽혀 충격 흡수
	var swing_l := maxf(0.0, sin(_phase + 1.75))
	var swing_r := maxf(0.0, sin(_phase + PI + 1.75))
	P["lul_x"] = s * amp + run01 * 0.12 * swing_l
	P["rul_x"] = -s * amp + run01 * 0.12 * swing_r
	P["lll_x"] = amp * (1.25 - run01 * 0.05) * swing_l + 0.08 * move01 + 0.12 * run01
	P["rll_x"] = amp * (1.25 - run01 * 0.05) * swing_r + 0.08 * move01 + 0.12 * run01
	# 걸을 땐 모델처럼 다리를 몸 중심선 쪽으로 (힐 걸음), 달릴 땐 덜
	P["lul_z"] = -0.035 * move01 * (1.0 - run01)
	P["rul_z"] = -0.035 * move01 * (1.0 - run01)
	# 발목: 앞으로 내딛을 땐 발끝 들고(뒤꿈치 착지), 차고 나갈 땐 발끝 내림
	P["lft_x"] = amp * (0.35 * maxf(0.0, s) - 0.55 * maxf(0.0, -sin(_phase + 0.5))) * (1.0 - run01 * 0.3)
	P["rft_x"] = amp * (0.35 * maxf(0.0, -s) - 0.55 * maxf(0.0, sin(_phase + 0.5))) * (1.0 - run01 * 0.3)
	# 팔: 반대 다리와 함께, 달리면 팔꿈치 굽혀 힘차게
	var arm_amp := amp * (0.6 + run01 * 0.1)
	P["lua_x"] = -s * arm_amp + 0.05 * idle + run01 * 0.1
	P["rua_x"] = s * arm_amp + 0.05 * idle + run01 * 0.1
	P["lua_z"] = 0.06 * run01 - 0.04 * idle
	P["rua_z"] = 0.06 * run01 - 0.04 * idle
	P["lla_x"] = 0.15 + 0.15 * move01 + run01 * (1.0 + 0.12 * maxf(0.0, -s)) + 0.15 * maxf(0.0, -s) * move01
	P["rla_x"] = 0.15 + 0.15 * move01 + run01 * (1.0 + 0.12 * maxf(0.0, s)) + 0.15 * maxf(0.0, s) * move01
	P["lua_y"] = 0.35 * run01 + 0.15 * move01
	P["rua_y"] = 0.35 * run01 + 0.15 * move01
	P["lla_y"] = 0.25 * idle
	P["rla_y"] = 0.25 * idle
	P["lgrip"] = lerpf(0.2, 0.9, run01)
	P["rgrip"] = lerpf(0.2, 0.9, run01)
	# 몸통: 앞으로 기울기 + 가속 관성 + 좌우 골반 흔들림·비틀림
	var sway := s * 0.06 * move01 * (1.0 - run01 * 0.6)
	var twist := s * (0.1 + run01 * 0.04) * amp
	P["hips_z"] = -sway + _turn_lean * 0.4
	P["hips_y"] = -twist * 0.6
	P["hips_x"] = 0.04 * run01
	P["spine_x"] = 0.04 * move01 + 0.14 * run01 + _accel_lean
	P["spine_y"] = twist
	P["spine_z"] = sway * 0.6 + _turn_lean
	P["chest_x"] = 0.02 * run01 + breath * 0.012 * idle
	P["chest_y"] = twist * 0.4
	P["head_x"] = -(0.04 * move01 + 0.13 * run01 + _accel_lean) * 0.75 + 0.03 * idle
	P["head_y"] = -twist * 0.85
	P["head_z"] = -_turn_lean * 0.6
	# 위아래 출렁임: 한 걸음에 두 번, 달리면 크게(공중에 뜨는 순간)
	P["hips_h"] = (0.5 - 0.5 * cos(_phase * 2.0)) * 0.016 * run01 + breath * 0.002 * idle
	P["lsh"] = 0.0
	P["rsh"] = 0.0

	# ---------------- 대기: 숨쉬기, 체중 옮기기(짝다리), 가끔 버릇 동작
	if idle > 0.0:
		_idle_time += delta
		_weight_in -= delta
		if _weight_in <= 0.0:
			_weight_target = -_weight_target if randf() < 0.75 else 0.0
			_weight_in = randf_range(4.0, 8.0)
		_weight = lerpf(_weight, _weight_target, 1.0 - exp(-1.6 * delta))
		var wl := maxf(0.0, _weight)     # 왼발에 체중 → 오른 무릎 풀림
		var wr := maxf(0.0, -_weight)
		P["hips_z"] += (-0.05 * wl + 0.05 * wr) * idle
		P["hips_y"] += (0.03 * wl - 0.03 * wr) * idle
		P["spine_z"] += (0.06 * wl - 0.06 * wr) * idle
		P["head_z"] += (-0.03 * wl + 0.03 * wr + sin(_t * 0.6) * 0.025) * idle
		P["head_y"] += sin(_t * 0.37) * 0.06 * idle
		P["rll_x"] += 0.2 * wl * idle
		P["rul_x"] += 0.08 * wl * idle
		P["rft_x"] += -0.1 * wl * idle
		P["lll_x"] += 0.2 * wr * idle
		P["lul_x"] += 0.08 * wr * idle
		P["lft_x"] += -0.1 * wr * idle
		P["hips_h"] += -0.008 * absf(_weight) * idle
		P["lsh"] += breath * 0.015 * idle
		P["rsh"] += breath * 0.015 * idle
		_fidget_in -= delta
		if _fidget_in <= 0.0 and idle > 0.95 and on_floor and _clips.is_empty() and not talking:
			play_action("glasses" if randf() < 0.5 else "hair")
			_fidget_in = randf_range(9.0, 16.0)
	else:
		_idle_time = 0.0
		_fidget_in = maxf(_fidget_in, 4.0)

	# ---------------- 공중: 오를 땐 한쪽 무릎 당기고 팔 벌림, 떨어질 땐 다리 뻗어 착지 준비
	if not on_floor:
		_air_t += delta
		var up := clampf(vy / 5.0, -1.0, 1.0)
		var rise := maxf(0.0, up)
		var fall := maxf(0.0, -up)
		P["lul_x"] = 0.75 * rise + 0.35 * fall + 0.15
		P["lll_x"] = 1.3 * rise + 0.35 * fall + 0.2
		P["rul_x"] = -0.25 * rise + 0.1 * fall
		P["rll_x"] = 0.55 * rise + 0.25 * fall + 0.1
		P["lft_x"] = -0.3 * rise
		P["rft_x"] = -0.5 * rise - 0.2 * fall
		P["lua_z"] = 0.22 + 0.25 * fall
		P["rua_z"] = 0.22 + 0.25 * fall
		P["lua_x"] = -0.35 * rise + 0.25 * fall
		P["rua_x"] = 0.5 * rise + 0.2 * fall
		P["lla_x"] = 0.6
		P["rla_x"] = 0.9 * rise + 0.4
		P["spine_x"] = -0.12 * rise + 0.12 * fall
		P["head_x"] = -0.1 * rise + 0.05 * fall
		P["hips_h"] = 0.0
		P["hips_z"] = 0.0
		P["spine_z"] = 0.0
	else:
		_air_t = 0.0

	# ---------------- 클립(대기 버릇·대화·감정·회피·점프 준비·착지)
	if talking and not is_playing("talk"):
		play_action("talk")
	elif not talking and is_playing("talk"):
		stop_action("talk")
	_apply_clips(P, delta, moving or not on_floor)
	if grip_override >= 0.0:
		P["lgrip"] = grip_override
		P["rgrip"] = grip_override

	# ---------------- 부드럽게 따라가기 (채널마다 감쇠)
	var rate := 22.0 if on_floor else 12.0
	for k in P:
		P[k] = _ease(k, P[k], rate, delta)
	# 바닥에 있으면 무릎·허벅지 굽힌 만큼 골반을 내려 발이 땅에 붙게 (더 펴진 다리 = 디딘 다리 기준)
	var drop := 0.0
	if on_floor or _air_t < 0.05:
		var dl := _leg_drop(float(P.get("lul_x", 0.0)), float(P.get("lll_x", 0.0)))
		var dr := _leg_drop(float(P.get("rul_x", 0.0)), float(P.get("rll_x", 0.0)))
		drop = minf(dl, dr)
	P["hips_h"] = float(P.get("hips_h", 0.0)) - drop
	_apply_pose(P)


## 다리를 굽혔을 때 엉덩이~발 높이가 줄어드는 양 (허벅지 0.33m, 종아리 0.41m 근사)
func _leg_drop(ul: float, ll: float) -> float:
	return 0.33 * (1.0 - cos(ul)) + 0.41 * (1.0 - cos(ul - ll))


func _apply_pose(P: Dictionary) -> void:
	var f := -_fwd
	var g := func(k: String) -> float: return float(P.get(k, 0.0))
	if _idx.has("hips"):
		_rot("hips", Basis(Vector3.UP, g.call("hips_y")) * Basis(Vector3.BACK, g.call("hips_z") * f) * Basis(Vector3.RIGHT, -g.call("hips_x") * f))
		skel.set_bone_pose_position(_idx.hips, _hips_rest_pos + Vector3.UP * g.call("hips_h"))
	_rot("spine", Basis(Vector3.RIGHT, -g.call("spine_x") * f) * Basis(Vector3.UP, g.call("spine_y")) * Basis(Vector3.BACK, g.call("spine_z") * f))
	_rot("upperChest", Basis(Vector3.RIGHT, -g.call("chest_x") * f) * Basis(Vector3.UP, g.call("chest_y")) * Basis(Vector3.BACK, g.call("chest_z") * f))
	_rot("neck", Basis(Vector3.RIGHT, -g.call("neck_x") * f))
	_rot("head", Basis(Vector3.UP, g.call("head_y")) * Basis(Vector3.RIGHT, -g.call("head_x") * f) * Basis(Vector3.BACK, g.call("head_z") * f))
	for side in ["l", "r"]:
		var m := 1.0 if side == "l" else -1.0
		var full := "left" if side == "l" else "right"
		var down := _arm_down(full + "UpperArm", full + "LowerArm", 1.0, 0.0)
		_rot(full + "Shoulder", Basis(Vector3.BACK, -g.call(side + "sh") * m * f))
		_rot(full + "UpperArm", Basis(Vector3.RIGHT, g.call(side + "ua_x") * f) * Basis(Vector3.BACK, -g.call(side + "ua_z") * m * f)
				* down * Basis(Vector3.UP, -g.call(side + "ua_y") * m))
		_rot(full + "LowerArm", Basis(Vector3.RIGHT, g.call(side + "la_x") * f) * Basis(Vector3.BACK, -g.call(side + "la_z") * m * f)
				* Basis(Vector3.UP, g.call(side + "la_y") * m))
		_rot(full + "Hand", Basis(Vector3.BACK, g.call(side + "hd_x") * m * f) * Basis(Vector3.RIGHT, g.call(side + "hd_z") * f))
		_rot(full + "UpperLeg", Basis(Vector3.RIGHT, g.call(side + "ul_x") * f) * Basis(Vector3.BACK, -g.call(side + "ul_z") * m * f))
		_rot(full + "LowerLeg", Basis(Vector3.RIGHT, -g.call(side + "ll_x") * f))
		_rot(full + "Foot", Basis(Vector3.RIGHT, (g.call(side + "ft_x") - _heel_pitch) * f))
		if _heel_toe != 0.0:
			_rot(full + "Toes", Basis(Vector3.RIGHT, -_heel_toe * f))
		_curl_side(side.to_upper(), clampf(g.call(side + "grip"), 0.0, 1.0), f)


func _curl_side(side: String, grip: float, f: float) -> void:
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
