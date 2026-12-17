extends "res://scripts/combat/goblin.gd"
## 원거리 고블린: 새총꾼 (12-17 사용자 선택). 근접 고블린과 같은 부족(얼굴·피부·그림체)이고 고글 모자·노란 스카프로 구분.
## 겉모습: assets/enemies/goblin_slinger/goblin_slinger.glb (키 1.2m, Meshy rig → idle walk run shoot224 hit knockdown die).
## 행동: 주인공과 5.5~9m 를 유지하며 옆걸음. 원거리 공격권(EnemyDirector ranged_tokens, 보통 1개)을 받으면
##       돌을 꺼내 새총을 길게 당김(준비 1.4초, 끝 0.35초는 조준 고정) → 쏜 순간 주인공 가슴 쪽으로 돌이 날아감(따라가지 않음).
## 새총·고무줄·돌은 코드로 만들어 왼손(새총)·오른손(돌 주머니)에 붙임.

const RockScript := preload("res://scripts/combat/sling_rock.gd")
const SLINGER_MODEL := "res://assets/enemies/goblin_slinger/goblin_slinger.glb"
const KEEP_NEAR := 5.5      ## 이보다 가까우면 물러남
const KEEP_FAR := 9.0       ## 이보다 멀면 다가감
const SHOOT_MAX := 11.0     ## 이 거리 안에서만 쏨
const SLINGER_KINDS := {
	## shoot224: 0.3~ 어깨 뒤로 손을 뻗어 돌을 꺼냄 → 2.4~ 왼팔을 앞으로 뻗고 오른손으로 당김 → 3.9 놓음
	"shoot": {"anim": "shoot", "windup": 1.4, "raise": 0.8, "strike": 0.15, "recover": 0.7,
		"raise_from": 0.3, "raise_to": 3.8, "strike_to": 4.1, "recover_to": 4.9},
}
const ROCK_DMG := 12.0
const FORK_TIP := Vector3(0.11, 0.24, 0.0)   ## 새총 오른쪽 가지 끝 (화면에서 잘 보이게 실제보다 크게)

var _fork: Node3D
var _bands: Array[MeshInstance3D] = []
var _held_rock: MeshInstance3D
var _lfa := -1


func _init() -> void:
	model_path = SLINGER_MODEL
	kinds = SLINGER_KINDS
	heavy_every = 0
	lunge = 0.0
	attack_range = SHOOT_MAX
	display_name = "새총 고블린"


func _begin_attack() -> void:
	_attack_n += 1
	_heavy = false
	_state = "windup"
	_t = 0.0
	_flashed = false
	_clip = "shoot"
	var kd: Dictionary = kinds[_clip]
	_windup = float(kd.windup) * windup_scale * _dir.setting("windup")
	_pre_done = true
	_play(kd.anim, true)
	_set_clip(kd.raise_from, kd.raise_to, _windup * float(kd.raise))


## shoot224 는 활 쏘는 자세라 왼팔이 몸 왼쪽 약 67° 로 뻗음 → 쏘는 동안 몸을 오른쪽으로 돌려 왼팔이 주인공을 향하게
const AIM_YAW := -1.17


func _face_offset() -> float:
	if _state == "windup":
		return AIM_YAW * smoothstep(0.3, 0.6, _t / _windup)
	return AIM_YAW if _state in ["attack", "recover"] else 0.0


## 거리 유지 + 원거리 공격권
func _engage(to_t: Vector3, delta: float) -> Vector3:
	var d := to_t.length()
	var hv := Vector3.ZERO
	var want: bool = _cool <= 0.0 and d > 3.5 and d < SHOOT_MAX
	var has: bool = _dir.holds(self) or (want and _dir.request(self, 1, "ranged"))
	_face(to_t, delta, 8.0)
	if has:
		if d >= SHOOT_MAX:
			hv = to_t.normalized() * SPEED
			_play("walk")
		else:
			_play("idle")
			if _dir.can_start(self):
				_dir.started(self)
				_begin_attack()
				return Vector3.ZERO
		_approach_t += delta
		if _approach_t > APPROACH_GIVE_UP:
			_dir.release(self)
			_approach_t = 0.0
		return hv
	_approach_t = 0.0
	var dir := to_t / maxf(d, 0.01)
	if d < KEEP_NEAR:
		hv = -dir * SPEED * 0.75
	elif d > KEEP_FAR:
		hv = dir * SPEED
	else:
		_strafe_t -= delta
		if _strafe_t <= 0.0:
			_strafe_t = randf_range(1.5, 3.5)
			_strafe = -_strafe if randf() < 0.6 else _strafe
		hv = dir.cross(Vector3.UP) * _strafe * STRAFE_SPEED * 0.7
	_play("walk" if hv.length() > 0.3 else "idle")
	return hv


## '판정' 순간 = 돌을 놓는 순간
func _try_hit_target(_to_t: Vector3) -> void:
	if _attack_hit or target == null:
		return
	_attack_hit = true
	var rock: Node3D = RockScript.new()
	rock.target = target
	rock.info = {"dmg": ROCK_DMG * _dir.setting("damage"), "push": 0.15, "hitstop": 0.06, "strong": false, "heavy": false}
	get_parent().add_child(rock)
	var from := _pouch_pos() if _skel else global_position + Vector3.UP * 1.0
	rock.launch(from, target.global_position + Vector3.UP * 1.0)
	if _held_rock:
		_held_rock.visible = false


# ---------------------------------------------------------------- 새총
func _make_weapon(m: Node) -> void:
	var sks := m.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	_skel = sks[0]
	_rh = _skel.find_bone("RightHand")
	_lh = _skel.find_bone("LeftHand")
	_rfa = _skel.find_bone("RightForeArm")
	_lfa = _skel.find_bone("LeftForeArm")
	var hb := _skel.find_bone("Head")
	if hb >= 0:
		hurt_height = clampf((_skel.global_transform * _skel.get_bone_global_rest(hb)).origin.y - global_position.y + 0.22, 0.8, 1.8)
	if _lh < 0 or _rh < 0:
		return
	var wood := Toon.make(Color(0.5, 0.33, 0.18), {"outline": 1.4})
	_fork = Node3D.new()
	_fork.top_level = true
	add_child(_fork)
	_fork.add_child(_stick(Vector3(0, -0.17, 0), Vector3(0, 0.0, 0), 0.032, wood))
	_fork.add_child(_stick(Vector3(0, 0.0, 0), -FORK_TIP * Vector3(1, -1, 1), 0.024, wood))
	_fork.add_child(_stick(Vector3(0, 0.0, 0), FORK_TIP, 0.024, wood))
	var band_mat := Toon.make(Color(0.25, 0.18, 0.14), {"outline": 0.0})
	for i in 2:
		var b := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.006
		cy.bottom_radius = 0.006
		cy.height = 1.0
		cy.radial_segments = 4
		cy.rings = 1
		b.mesh = cy
		b.material_override = band_mat
		b.top_level = true
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)
		_bands.append(b)
	_held_rock = MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.07
	sp.height = 0.13
	_held_rock.mesh = sp
	_held_rock.material_override = Toon.make(Color(0.55, 0.52, 0.48), {"outline": 1.4})
	_held_rock.top_level = true
	_held_rock.visible = false
	add_child(_held_rock)
	_skel.skeleton_updated.connect(_update_sling)


func _stick(a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = r
	cy.bottom_radius = r * 1.15
	cy.height = a.distance_to(b)
	cy.radial_segments = 6
	mi.mesh = cy
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	var d := (b - a).normalized()
	if absf(d.dot(Vector3.UP)) < 0.999:
		mi.basis = Basis(Quaternion(Vector3.UP, d))
	return mi


func _bone_pos(i: int) -> Vector3:
	return (_skel.global_transform * _skel.get_bone_global_pose(i)).origin


func _pouch_pos() -> Vector3:
	var t := _skel.global_transform * _skel.get_bone_global_pose(_rh)
	return t.origin + t.basis.y.normalized() * 0.06


func _update_sling() -> void:
	if _fork == null:
		return
	var vis := _visual.visible and _state != "dead"
	_fork.visible = vis
	for b in _bands:
		b.visible = vis
	if not vis:
		_held_rock.visible = false
		return
	var lt := _skel.global_transform * _skel.get_bone_global_pose(_lh)
	var grip := lt.origin + lt.basis.y.normalized() * 0.06
	var pouch := _pouch_pos()
	var drawing := _state == "windup" and _t > _windup * 0.45
	var up: Vector3
	if drawing and grip.distance_to(pouch) > 0.15:
		up = (grip - pouch).normalized()         # 당길 때: 새총이 조준 방향을 향함
	else:
		var elbow := _bone_pos(_lfa) if _lfa >= 0 else grip + Vector3.UP * 0.25
		up = (grip - elbow).normalized().lerp(Vector3.UP, 0.5).normalized()
	var side := up.cross(Vector3.UP)
	if side.length() < 0.1:
		side = up.cross(_fwd())
	side = side.normalized()
	var z := side.cross(up).normalized()
	_fork.global_transform = Transform3D(Basis(side, up, z), grip)
	var tips := [_fork.global_transform * (FORK_TIP * Vector3(-1, 1, 1)), _fork.global_transform * FORK_TIP]
	var end: Vector3 = pouch if drawing else (tips[0] + tips[1]) * 0.5 - up * 0.02
	for i in 2:
		_seg(_bands[i], tips[i], end)
	# 손에 든 돌: 준비 동작 동안 (돌을 꺼낸 뒤부터) 오른손에
	_held_rock.visible = _state == "windup" and _t > _windup * 0.2
	_held_rock.global_position = pouch


func _seg(m: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := maxf(d.length(), 0.001)
	var y := d / l
	var x := y.cross(Vector3.UP)
	if x.length() < 0.1:
		x = y.cross(Vector3.FORWARD)
	x = x.normalized()
	var z := x.cross(y).normalized()
	m.global_transform = Transform3D(Basis(x, y * l, z), (a + b) * 0.5)
