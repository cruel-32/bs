extends Node3D
## 임시 미소녀 캐릭터 (VRoid 모델이 준비되기 전까지 쓰는 툰 캐릭터, 키 약 1.55m)
## 기본 도형을 spw 툰 재질(Toon.make: 2단 명암 + 외곽선)로 조립하고, 관절 피벗을 코드로 움직여 걷기·달리기·점프를 연출한다.
## 모델 앞 = -Z. 이 파일의 디자인은 특정 작품 캐릭터를 따라 하지 않은 오리지널이다.

const Toon := preload("res://scripts/world/toon.gd")

const SKIN := Color(0.98, 0.82, 0.74)
const HAIR := Color(0.95, 0.62, 0.74)       # 벚꽃색 머리
const HAIR_DARK := Color(0.86, 0.52, 0.64)
const BLOUSE := Color(0.97, 0.97, 1.0)
const NAVY := Color(0.20, 0.23, 0.42)
const RIBBON := Color(0.90, 0.25, 0.33)
const SOCK := Color(0.13, 0.13, 0.18)
const SHOE := Color(0.36, 0.22, 0.17)
const IRIS := Color(0.42, 0.27, 0.62)       # 보랏빛 눈
const LASH := Color(0.16, 0.10, 0.13)

const HIP_Y := 0.80

var hips: Node3D
var spine: Node3D
var head: Node3D
var leg_l: Node3D
var leg_r: Node3D
var knee_l: Node3D
var knee_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
var tails: Array[Node3D] = []
var eyes: Array[Node3D] = []

var _phase := 0.0
var _t := 0.0
var _blink_in := 2.5
var _tail_angle := 0.0
var _tail_vel := 0.0
var _pose := {}       # 부드럽게 바뀌는 관절 각도


func _ready() -> void:
	_build()


# ---------------------------------------------------------------- 조립
func _mat(c: Color, params: Dictionary = {}) -> Material:
	return Toon.make(c, params)


func _flat_mat(c: Color, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _sphere(parent: Node3D, r: float, scale_v: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 20
	mesh.rings = 12
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scale_v
	parent.add_child(mi)
	return mi


func _capsule(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = r
	mesh.height = h
	mesh.radial_segments = 14
	mesh.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _pivot(parent: Node3D, pos: Vector3, name_: String) -> Node3D:
	var p := Node3D.new()
	p.name = name_
	p.position = pos
	parent.add_child(p)
	return p


func _build() -> void:
	var skin := _mat(SKIN, {"rim_strength": 0.2, "shadow_tint": Color(1.0, 0.62, 0.62), "shadow_strength": 0.78, "shade_softness": 0.12})
	var hair := _mat(HAIR, {"rim_strength": 0.5, "shade_softness": 0.04, "shadow_tint": Color(0.85, 0.55, 0.85), "shadow_strength": 0.7})
	var blouse := _mat(BLOUSE, {"rim_strength": 0.2, "shadow_strength": 0.7})
	var navy := _mat(NAVY)
	var ribbon := _mat(RIBBON)
	var sock := _mat(SOCK)
	var shoe := _mat(SHOE)

	hips = _pivot(self, Vector3(0, HIP_Y, 0), "Hips")

	# 치마 (12각 원뿔대 = 주름치마 느낌)
	var skirt_mesh := CylinderMesh.new()
	skirt_mesh.top_radius = 0.125
	skirt_mesh.bottom_radius = 0.27
	skirt_mesh.height = 0.27
	skirt_mesh.radial_segments = 12
	skirt_mesh.rings = 1
	var skirt := MeshInstance3D.new()
	skirt.mesh = skirt_mesh
	skirt.material_override = navy
	skirt.position.y = -0.09
	hips.add_child(skirt)
	_sphere(hips, 0.13, Vector3(1.0, 0.7, 0.85), Vector3(0, 0.02, 0), navy)

	# 몸통
	spine = _pivot(hips, Vector3(0, 0.05, 0), "Spine")
	var waist := CylinderMesh.new()
	waist.top_radius = 0.125
	waist.bottom_radius = 0.11
	waist.height = 0.2
	var wmi := MeshInstance3D.new()
	wmi.mesh = waist
	wmi.material_override = blouse
	wmi.position.y = 0.09
	spine.add_child(wmi)
	_sphere(spine, 0.135, Vector3(1.0, 0.95, 0.8), Vector3(0, 0.23, 0), blouse)
	# 세일러 칼라 (등) + 가슴 리본
	var collar := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.27, 0.015, 0.15)
	collar.mesh = cm
	collar.material_override = navy
	collar.position = Vector3(0, 0.33, 0.07)
	collar.rotation.x = deg_to_rad(28.0)
	spine.add_child(collar)
	for side in [-1.0, 1.0]:
		var bow := MeshInstance3D.new()
		var bm := PrismMesh.new()
		bm.size = Vector3(0.05, 0.04, 0.012)
		bow.mesh = bm
		bow.material_override = ribbon
		bow.position = Vector3(0.026 * side, 0.3, -0.114)
		bow.rotation.z = -PI * 0.5 * side
		spine.add_child(bow)
		var tail_r := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.016, 0.06, 0.008)
		tail_r.mesh = tm
		tail_r.material_override = ribbon
		tail_r.position = Vector3(0.012 * side, 0.265, -0.116)
		tail_r.rotation.z = 0.3 * side
		spine.add_child(tail_r)
	_sphere(spine, 0.011, Vector3(1, 1, 0.7), Vector3(0, 0.3, -0.12), ribbon)
	_capsule(spine, 0.038, 0.12, Vector3(0, 0.37, 0), skin)

	# 머리
	head = _pivot(spine, Vector3(0, 0.40, 0), "Head")
	head.scale = Vector3.ONE * 1.12
	_build_head(skin, hair)

	# 팔
	arm_l = _pivot(spine, Vector3(-0.155, 0.31, 0), "ArmL")
	arm_r = _pivot(spine, Vector3(0.155, 0.31, 0), "ArmR")
	elbow_l = _build_arm(arm_l, skin, blouse)
	elbow_r = _build_arm(arm_r, skin, blouse)

	# 다리
	leg_l = _pivot(hips, Vector3(-0.075, -0.03, 0), "LegL")
	leg_r = _pivot(hips, Vector3(0.075, -0.03, 0), "LegR")
	knee_l = _build_leg(leg_l, skin, sock, shoe)
	knee_r = _build_leg(leg_r, skin, sock, shoe)


func _build_arm(arm: Node3D, skin: Material, blouse: Material) -> Node3D:
	_sphere(arm, 0.055, Vector3(1.0, 1.1, 1.0), Vector3(0, -0.03, 0), blouse)    # 퍼프 소매
	_capsule(arm, 0.032, 0.22, Vector3(0, -0.11, 0), skin)
	var elbow := _pivot(arm, Vector3(0, -0.22, 0), "Elbow")
	_capsule(elbow, 0.029, 0.2, Vector3(0, -0.095, 0), skin)
	_sphere(elbow, 0.034, Vector3(0.9, 1.1, 0.8), Vector3(0, -0.205, 0), skin)
	return elbow


func _build_leg(leg: Node3D, skin: Material, sock: Material, shoe: Material) -> Node3D:
	_capsule(leg, 0.056, 0.38, Vector3(0, -0.18, 0), skin)
	var knee := _pivot(leg, Vector3(0, -0.36, 0), "Knee")
	_capsule(knee, 0.046, 0.36, Vector3(0, -0.17, 0), sock)     # 니삭스
	_sphere(knee, 0.05, Vector3(1.0, 0.8, 2.0), Vector3(0, -0.365, -0.035), shoe)
	return knee


func _build_head(skin: Material, hair: Material) -> void:
	_sphere(head, 0.135, Vector3(1.0, 1.0, 0.97), Vector3(0, 0.12, 0), skin)
	var hair_dark := _mat(HAIR_DARK, {"rim_strength": 0.3})

	# 얼굴 (외곽선 없는 평면 재질)
	var white := _flat_mat(Color(1, 1, 1))
	var iris := _flat_mat(IRIS)
	var pupil := _flat_mat(IRIS.darkened(0.55))
	var lash := _flat_mat(LASH)
	var blush := _flat_mat(Color(1.0, 0.45, 0.55), 0.45)
	for side in [-1.0, 1.0]:
		var eye := _pivot(head, Vector3(0.05 * side, 0.105, -0.117), "Eye")
		eye.rotation.y = -0.38 * side       # 얼굴 곡면을 따라 살짝 옆을 봄
		_sphere(eye, 0.036, Vector3(0.95, 1.3, 0.18), Vector3.ZERO, white)
		_sphere(eye, 0.031, Vector3(0.88, 1.38, 0.2), Vector3(0, -0.004, -0.002), iris)
		_sphere(eye, 0.016, Vector3(0.9, 1.35, 0.2), Vector3(0, -0.008, -0.004), pupil)
		_sphere(eye, 0.01, Vector3(1, 1.1, 0.3), Vector3(0.011 * side, 0.018, -0.007), white)    # 반짝임
		_sphere(eye, 0.005, Vector3(1, 1, 0.3), Vector3(-0.01 * side, -0.024, -0.007), white)
		var l := _sphere(eye, 0.042, Vector3(1.05, 0.14, 0.2), Vector3(0.004 * side, 0.045, -0.003), lash, Vector3(0, 0, -0.16 * side))
		l.name = "Lash"
		eyes.append(eye)
		# 눈썹·볼터치
		_sphere(head, 0.024, Vector3(1.25, 0.11, 0.3), Vector3(0.054 * side, 0.188, -0.12), hair_dark, Vector3(0, -0.35 * side, 0.1 * side))
		_sphere(head, 0.022, Vector3(1.4, 0.55, 0.3), Vector3(0.078 * side, 0.068, -0.108), blush, Vector3(0, -0.6 * side, 0))
	_sphere(head, 0.012, Vector3(1.2, 0.45, 0.3), Vector3(0, 0.045, -0.131), _flat_mat(Color(0.78, 0.33, 0.38)))

	# 머리카락: 정수리 → 뒷머리(긴 생머리) → 앞머리 → 옆머리 → 트윈테일
	_sphere(head, 0.148, Vector3(1.03, 0.98, 1.0), Vector3(0, 0.15, 0.025), hair)
	_sphere(head, 0.14, Vector3(1.0, 1.9, 0.6), Vector3(0, -0.02, 0.075), hair)
	for i in 5:
		var x := (i - 2) * 0.045
		_sphere(head, 0.05, Vector3(0.75, 1.5, 0.45), Vector3(x, 0.2 - absf(x) * 0.3, -0.115 + absf(x) * 0.2),
				hair, Vector3(-0.25, 0, -x * 3.0))
	for side in [-1.0, 1.0]:
		_sphere(head, 0.04, Vector3(0.6, 2.6, 0.6), Vector3(0.118 * side, 0.04, -0.06), hair, Vector3(0.1, 0, 0.08 * side))
		var tail := _pivot(head, Vector3(0.13 * side, 0.21, 0.04), "Tail")
		_sphere(tail, 0.05, Vector3(1.0, 1.0, 1.0), Vector3(0.03 * side, -0.01, 0), hair)
		_sphere(tail, 0.055, Vector3(0.8, 3.0, 0.8), Vector3(0.085 * side, -0.17, 0.02), hair, Vector3(0, 0, 0.35 * side))
		_sphere(tail, 0.045, Vector3(0.75, 3.2, 0.75), Vector3(0.12 * side, -0.43, 0.03), hair, Vector3(0, 0, 0.05 * side))
		_sphere(tail, 0.028, Vector3(0.7, 2.6, 0.7), Vector3(0.105 * side, -0.64, 0.035), hair, Vector3(0, 0, -0.2 * side))
		# 리본
		var rib := _mat(RIBBON)
		_sphere(tail, 0.04, Vector3(1.5, 0.9, 0.5), Vector3(0.0, 0.02, -0.02), rib, Vector3(0, 0, 0.5))
		_sphere(tail, 0.04, Vector3(1.5, 0.9, 0.5), Vector3(0.0, 0.02, 0.03), rib, Vector3(0, 0, -0.5))
		tails.append(tail)


# ---------------------------------------------------------------- 연출
func _ease(key: String, target: float, rate: float, delta: float) -> float:
	var v: float = _pose.get(key, target)
	v = lerpf(v, target, 1.0 - exp(-rate * delta))
	_pose[key] = v
	return v


## move01: 0 멈춤 ~ 1 걷기 속도, run01: 0 걷기 ~ 1 달리기, vy: 세로 속도
func animate(move01: float, run01: float, on_floor: bool, vy: float, delta: float) -> void:
	if hips == null:
		return
	_t += delta
	var freq := lerpf(1.7, 2.7, run01)
	_phase = fmod(_phase + delta * TAU * freq * maxf(move01, 0.0001), TAU)
	var amp := move01 * (0.55 + run01 * 0.4)
	var s := sin(_phase)

	var leg_target_l := s * amp
	var leg_target_r := -s * amp
	var knee_target_l := -amp * 1.3 * maxf(0.0, sin(_phase + 1.9))
	var knee_target_r := -amp * 1.3 * maxf(0.0, sin(_phase + PI + 1.9))
	var arm_target_l := -s * amp * 0.85
	var arm_target_r := s * amp * 0.85
	var elbow_target := 0.15 + run01 * 1.1
	var lean := -0.06 * move01 - 0.16 * run01
	var bob := absf(cos(_phase)) * 0.035 * amp
	if not on_floor:
		leg_target_l = 0.55
		knee_target_l = -0.9
		leg_target_r = -0.15
		knee_target_r = -0.35
		arm_target_l = -0.3
		arm_target_r = -0.3
		elbow_target = 0.5
		lean = 0.05 if vy > 0.0 else -0.05
		bob = 0.0
	var r := 14.0
	leg_l.rotation.x = _ease("ll", leg_target_l, r, delta)
	leg_r.rotation.x = _ease("lr", leg_target_r, r, delta)
	knee_l.rotation.x = _ease("kl", knee_target_l, r, delta)
	knee_r.rotation.x = _ease("kr", knee_target_r, r, delta)
	arm_l.rotation.x = _ease("al", arm_target_l, r, delta)
	arm_r.rotation.x = _ease("ar", arm_target_r, r, delta)
	arm_l.rotation.z = _ease("alz", -0.14 - run01 * 0.1, r, delta)
	arm_r.rotation.z = _ease("arz", 0.14 + run01 * 0.1, r, delta)
	elbow_l.rotation.x = _ease("el", elbow_target, r, delta)
	elbow_r.rotation.x = _ease("er", elbow_target, r, delta)
	spine.rotation.x = _ease("lean", lean, 8.0, delta)
	spine.rotation.y = s * 0.1 * amp
	hips.position.y = HIP_Y + _ease("bob", bob, 20.0, delta) + sin(_t * 2.0) * 0.004 * (1.0 - move01)
	head.rotation.x = -spine.rotation.x * 0.6

	# 트윈테일: 스프링으로 뒤로 휘날리고 통통 튐
	var want := -0.25 * move01 - 0.45 * run01 + (0.35 if (not on_floor and vy < 0.0) else 0.0)
	_tail_vel += ((want - _tail_angle) * 60.0 - _tail_vel * 7.0) * delta
	_tail_vel += -cos(_phase * 2.0) * amp * 3.0 * delta
	_tail_angle += _tail_vel * delta
	for i in tails.size():
		tails[i].rotation.x = _tail_angle
		tails[i].rotation.z = (0.12 + sin(_t * 1.7 + i) * 0.03) * (-1.0 if i == 0 else 1.0)

	# 눈 깜빡임
	_blink_in -= delta
	var open := 1.0
	if _blink_in < 0.12:
		open = 0.12
		if _blink_in < 0.0:
			_blink_in = randf_range(2.0, 5.0)
	for e in eyes:
		e.scale.y = open
