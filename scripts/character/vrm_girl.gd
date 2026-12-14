extends Node3D
## VRoid(VRM) 모델 겉모습. 모델에는 애니메이션이 없으므로 휴머노이드 뼈를 코드로 움직여 걷기·달리기·점프를 연출한다.
## - 뼈 찾기: 가져오기 플러그인(addons/vrm_import)이 남긴 휴머노이드 표(meta "vrm_humanoid")를 먼저 쓰고,
##   없으면(.glb 로 이름만 바꾼 경우) VRoid 뼈 이름(J_Bip_L_UpperLeg 등)으로 찾는다.
## - 재질: spw 툰 조명(shaders/toon_tex.gdshader)으로 바꾸고, 불투명 재질에만 외곽선을 붙인다.
## 모델 앞 = -Z (VRM 1.0 은 +Z 를 보고 있어 180° 돌린다).

const Toon := preload("res://scripts/world/toon.gd")
const TOON_TEX := preload("res://shaders/toon_tex.gdshader")
const OUTLINE_COLOR := Color(0.36, 0.22, 0.22)

## 이 뼈들만 움직인다 (VRM 휴머노이드 이름 → VRoid 기본 뼈 이름)
const BONES := {
	"hips": "J_Bip_C_Hips", "spine": "J_Bip_C_Spine", "chest": "J_Bip_C_Chest", "head": "J_Bip_C_Head",
	"leftUpperLeg": "J_Bip_L_UpperLeg", "rightUpperLeg": "J_Bip_R_UpperLeg",
	"leftLowerLeg": "J_Bip_L_LowerLeg", "rightLowerLeg": "J_Bip_R_LowerLeg",
	"leftUpperArm": "J_Bip_L_UpperArm", "rightUpperArm": "J_Bip_R_UpperArm",
	"leftLowerArm": "J_Bip_L_LowerArm", "rightLowerArm": "J_Bip_R_LowerArm",
}

var root_scene: Node3D
var skel: Skeleton3D
var _idx := {}          # 휴머노이드 이름 → 뼈 번호
var _rest_global := {}  # 뼈 번호 → 휴식 자세 전역 Basis
var _hips_rest_pos := Vector3.ZERO
var _fwd := -1.0        # 스켈레톤 공간에서 모델 앞이 -Z 면 -1, +Z 면 +1
var _phase := 0.0
var _t := 0.0
var _pose := {}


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
	if _idx.has("hips"):
		_hips_rest_pos = skel.get_bone_rest(_idx.hips).origin

	# 앞 방향: 메타가 있으면 VRM 버전으로, 없으면 발가락/코 쪽 대신 VRoid 관례(0.x = -Z)로 본다
	_fwd = 1.0 if spec == 1 else -1.0
	if _fwd > 0.0:
		root_scene.rotation.y = PI
	_apply_toon(scene_root)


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
	var m := ShaderMaterial.new()
	m.shader = TOON_TEX
	m.set_shader_parameter("albedo", src.albedo_color)
	var tex := src.albedo_texture
	if tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		tex = ImageTexture.create_from_image(img)
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("shade_softness", 0.08)
	m.set_shader_parameter("rim_strength", 0.25)
	var opaque := src.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	m.set_shader_parameter("alpha_cut", 0.0 if opaque else 0.5)
	if src.cull_mode == BaseMaterial3D.CULL_DISABLED:
		m.render_priority = 0
	if opaque and Toon.outline_enabled:
		m.next_pass = Toon.outline(OUTLINE_COLOR.lightened(0.6), 1.6)
	return m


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
func _arm_down(upper: String, lower: String, side: float) -> Basis:
	if not (_idx.has(upper) and _idx.has(lower)):
		return Basis.IDENTITY
	var a := skel.get_bone_global_rest(_idx[upper]).origin
	var b := skel.get_bone_global_rest(_idx[lower]).origin
	var dir := (b - a).normalized()
	var out := signf(dir.x) if absf(dir.x) > 0.01 else side
	var want := Vector3(0.18 * out, -1.0, 0.0).normalized()
	return Basis(Quaternion(dir, want))


func animate(move01: float, run01: float, on_floor: bool, vy: float, delta: float) -> void:
	if skel == null:
		return
	_t += delta
	var freq := lerpf(1.7, 2.7, run01)
	_phase = fmod(_phase + delta * TAU * freq * maxf(move01, 0.0001), TAU)
	var amp := move01 * (0.5 + run01 * 0.4)
	var s := sin(_phase)
	# 앞으로 차는 회전 = 스켈레톤 X축 기준, 앞 방향 부호에 맞춤
	var f := -_fwd

	var ll := s * amp
	var lr := -s * amp
	var kl := -amp * 1.3 * maxf(0.0, sin(_phase + 1.9))
	var kr := -amp * 1.3 * maxf(0.0, sin(_phase + PI + 1.9))
	var al := -s * amp * 0.8
	var ar := s * amp * 0.8
	var el := 0.15 + run01 * 1.0
	var lean := -0.05 * move01 - 0.15 * run01
	var bob := absf(cos(_phase)) * 0.03 * amp
	if not on_floor:
		ll = 0.55; kl = -0.9; lr = -0.15; kr = -0.35
		al = -0.3; ar = -0.3; el = 0.5
		lean = 0.05 if vy > 0.0 else -0.05
		bob = 0.0
	var r := 14.0
	ll = _ease("ll", ll, r, delta); lr = _ease("lr", lr, r, delta)
	kl = _ease("kl", kl, r, delta); kr = _ease("kr", kr, r, delta)
	al = _ease("al", al, r, delta); ar = _ease("ar", ar, r, delta)
	el = _ease("el", el, r, delta)
	lean = _ease("lean", lean, 8.0, delta)
	bob = _ease("bob", bob, 20.0, delta)

	_rot("leftUpperLeg", Basis(Vector3.RIGHT, ll * f))
	_rot("rightUpperLeg", Basis(Vector3.RIGHT, lr * f))
	_rot("leftLowerLeg", Basis(Vector3.RIGHT, kl * f))
	_rot("rightLowerLeg", Basis(Vector3.RIGHT, kr * f))
	_rot("leftUpperArm", Basis(Vector3.RIGHT, al * f) * _arm_down("leftUpperArm", "leftLowerArm", 1.0))
	_rot("rightUpperArm", Basis(Vector3.RIGHT, ar * f) * _arm_down("rightUpperArm", "rightLowerArm", 1.0))
	_rot("leftLowerArm", Basis(Vector3.RIGHT, el * f))
	_rot("rightLowerArm", Basis(Vector3.RIGHT, el * f))
	_rot("spine", Basis(Vector3.RIGHT, lean * f) * Basis(Vector3.UP, s * 0.08 * amp))
	_rot("head", Basis(Vector3.RIGHT, -lean * 0.6 * f))
	if _idx.has("hips"):
		skel.set_bone_pose_position(_idx.hips, _hips_rest_pos + Vector3.UP * (bob + sin(_t * 2.0) * 0.003 * (1.0 - move01)))
