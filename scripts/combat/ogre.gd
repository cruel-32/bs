extends "res://scripts/combat/goblin.gd"
## 보스: 오우거 (docs/design/06_적.md 6.2.2). 키 2.8m(주인공 1.62m 의 1.7배, 12-17 사용자), 통나무 몽둥이.
## 패턴 6개를 거리에 따라 고름. 모두 바닥 경고 없이 '동작'으로 알아봄 (사용자 규칙):
##   smash  내려찍기      — 몽둥이를 머리 위로 천천히 들었다가 앞으로 내려침. 가드 됨
##   sweep  옆 휘두르기   — 몸을 비틀어 몽둥이를 들었다가 앞쪽을 넓게 휩씀. 가드 됨 (넉백 큼)
##   leap   도약 두손찍기 — 웅크려 두 손으로 치켜들고 → 살짝 뛰어 주인공 쪽으로 날아와 착지하며 찍음. 가드 불가, 착지 범위
##   charge 웅크렸다 돌진 — 웅크려 땅을 긁다가 일직선으로 들이받음 (방향 고정 → 옆으로 피함). 가드 불가. 벽에 박으면 휘청
##   throw  바위 던지기   — 멀리 있으면 몸을 숙여 바위를 주워 높은 포물선으로 던짐 (그림자 보고 피함). 가드 됨
##   stomp  발 구르기     — 가까이(특히 옆·뒤) 붙어 있으면 발을 들었다 쾅. 주변 충격파 → 대시로 빨리 멀어져 피함 (12-17 사용자: 점프 대신 대시)
## + 포효(roar): 처음 주인공을 봤을 때, HP 절반 이하가 될 때(분노: 준비 동작 짧아짐·쉬는 시간 짧아짐).
## 보스는 공격권(EnemyDirector)과 따로 공격하고, 보스가 공격하는 동안 일반 몹 근접 공격권이 1개 줄어듦(director.boss_busy).
## 슈퍼아머: 맞아도 끊기지 않음(번쩍만). CC 무시. 퍼펙트 가드(반려)에만 휘청(스턴).
## 겉모습: assets/enemies/ogre/ogre.glb — Meshy 그림(/mnt/project-files/bs/enemy/ogre_concept_A.png) → A포즈 무기 없이 → image-to-3d →
##         remesh 19000 → rig 2.4m(게임에서 SCALE 배로 키움) → idle0 smash128 sweep238 slam239 charge512 throw280 stomp257 roar386 walk119 hit178 die189 + run.
##         tools/blender/build_goblin.py 로 합침. 몽둥이는 코드(_make_club). 원본 /mnt/project-files/bs/enemy/ogre_src/

const ROCK_SCRIPT := preload("res://scripts/combat/ogre_rock.gd")
const OGRE_MODEL := "res://assets/enemies/ogre/ogre.glb"
const OGRE_HP := 1400.0
const SCALE := 2.8 / 2.4        ## 모델은 2.4m 로 리깅됨 → 2.8m 로 키움 (판정·몽둥이도 같이)
const WALK_SPEED := 2.2
const TURN := 2.6              ## 몸 돌리는 빠르기 (느려서 옆·뒤로 돌면 따라오기 힘듦 → 발 구르기로 떼어냄)
const MELEE_RANGE := 3.4       ## 내려찍기·휘두르기를 시작하는 거리
const LEAP_T := 0.75           ## 도약 체공 시간
const LEAP_H := 1.4            ## 도약 높이 (m)
const CHARGE_SPEED := 10.5
const CHARGE_MAX := 1.5        ## 돌진 최대 시간
## 패턴별 박자 (초). windup = 준비(보고 대응할 시간), raise = 준비 중 꼭대기 닿는 비율(나머지는 든 채 부들부들),
## strike = 치는 동작, recover = 후딜(반격 기회). a0~a1 준비 구간, a1~a2 치는 구간, a2~a3 후딜 구간 (동작 안 시간)
## hit_at = strike 시작 몇 초 뒤 판정. dmg·cc·heavy(가드 불가)
const PATTERNS := {
	"smash":  {"anim": "smash", "windup": 1.3, "raise": 0.85, "strike": 0.22, "recover": 1.1, "a0": 0.3, "a1": 1.2, "a2": 1.62, "a3": 1.79,
		"hit_at": 0.14, "range": 3.9, "cone": 0.3, "dmg": 30.0, "heavy": false, "cc": {"type": "knockback", "dist": 1.6, "dur": 0.4}},
	"sweep":  {"anim": "sweep", "windup": 1.15, "raise": 0.9, "strike": 0.26, "recover": 1.0, "a0": 0.15, "a1": 0.7, "a2": 1.1, "a3": 2.4,
		"hit_at": 0.12, "range": 4.1, "cone": -0.15, "dmg": 26.0, "heavy": false, "cc": {"type": "knockback", "dist": 3.0, "dur": 0.45}},
	"leap":   {"anim": "slam", "windup": 1.3, "raise": 0.8, "strike": LEAP_T, "recover": 1.4, "a0": 3.05, "a1": 3.95, "a2": 4.5, "a3": 5.3,
		"hit_at": LEAP_T, "range": 3.0, "dmg": 38.0, "heavy": true, "cc": {"type": "airborne", "height": 1.1, "dur": 0.7}},
	"charge": {"anim": "slam", "windup": 1.4, "raise": 1.0, "strike": CHARGE_MAX, "recover": 1.0, "a0": 0.0, "a1": 1.0, "a2": 0.0, "a3": 0.0,
		"range": 1.6, "dmg": 34.0, "heavy": true, "cc": {"type": "knockback", "dist": 4.5, "dur": 0.55}},
	"throw":  {"anim": "throw", "windup": 2.1, "raise": 1.0, "strike": 0.25, "recover": 1.4, "a0": 0.3, "a1": 2.3, "a2": 2.62, "a3": 4.8,
		"hit_at": 0.1, "dmg": 28.0, "heavy": false, "cc": {"type": "knockback", "dist": 2.2, "dur": 0.4}},
	"stomp":  {"anim": "stomp", "windup": 0.9, "raise": 0.75, "strike": 0.13, "recover": 0.85, "a0": 0.0, "a1": 0.5, "a2": 0.74, "a3": 1.7,
		"hit_at": 0.13, "range": 2.7, "dmg": 18.0, "heavy": true, "cc": {"type": "airborne", "height": 0.9, "dur": 0.6}},
}
const ROCK_PICK := 0.95        ## throw 동작에서 손이 땅에 닿는 시간 (이때부터 바위를 쥠)
## 통나무 몽둥이 (오른손). handle = 쥔 곳에서 끝까지 길이
const CLUB := {"length": 1.55, "grip": 0.28, "r0": 0.065, "r1": 0.17}

var is_boss := true
var max_hp := OGRE_HP            ## HUD 가 MAX_HP(고블린 상수) 대신 씀
var _planted := 0.0             ## 던지기 동안 몽둥이를 땅에 꽂아 둠 (0~1 섞기)
var _plant_xf := Transform3D()
var _pat := ""
var _last_pat := ""
var _phase := 1
var _roared := false
var _rest := 0.0
var _approach := 0.0
var _leap_from := Vector3.ZERO
var _leap_to := Vector3.ZERO
var _charge_dir := Vector3.ZERO
var _charge_hit := false
var _rock: Node3D               ## 손에 든 바위 (던지기 전)
var _stun := 0.0
var _hips := -1
var _rush_t := 0.0
var _rush_end := 0.0


func _init() -> void:
	model_path = OGRE_MODEL
	display_name = "오우거"
	level = 12
	hp = OGRE_HP
	heavy_every = 0


func _ready() -> void:
	add_to_group("enemy")
	spawn_pos = global_position
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	var shape := CapsuleShape3D.new()
	shape.radius = 0.72
	shape.height = 2.7
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 1.35
	add_child(col)
	floor_snap_length = 0.4
	hurt_radius = 0.95
	_make_visual()
	_visual.scale = Vector3.ONE * SCALE
	hurt_height = 2.7
	_make_hpbar()
	_dir = EnemyDirector.of(self)
	_rest = 1.0
	if _anim and _anim.has_animation("charge"):
		_anim.get_animation("charge").loop_mode = Animation.LOOP_LINEAR
	_level_hips()


## 동작마다 골반 앞뒤·좌우 시작 위치가 달라서(내려찍기는 0.5m 뒤) 쉬는 자세 위치로 맞춤 → 동작 바뀔 때 미끄러지지 않음
func _level_hips() -> void:
	if _anim == null or _skel == null:
		return
	_hips = _skel.find_bone("Hips")
	if _hips < 0:
		return
	var rest := _skel.get_bone_rest(_hips).origin
	for lib_name in _anim.get_animation_library_list():
		var lib := _anim.get_animation_library(lib_name)
		if lib.has_meta("ogre_level"):
			continue
		lib.set_meta("ogre_level", true)
		for an in lib.get_animation_list():
			if an == "die":
				continue
			var a := lib.get_animation(an)
			for ti in a.get_track_count():
				if a.track_get_type(ti) != Animation.TYPE_POSITION_3D or not str(a.track_get_path(ti)).ends_with(":Hips"):
					continue
				for k in a.track_get_key_count(ti):
					var v: Vector3 = a.track_get_key_value(ti, k)
					a.track_set_key_value(ti, k, Vector3(rest.x, v.y, rest.z))


# ---------------------------------------------------------------- 몽둥이
func _make_weapon(m: Node) -> void:
	var sks := m.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	_skel = sks[0]
	_rh = _skel.find_bone("RightHand")
	_lh = _skel.find_bone("LeftHand")
	_rfa = _skel.find_bone("RightForeArm")
	if _rh < 0:
		return
	_mallet = Node3D.new()
	_mallet.top_level = true
	add_child(_mallet)
	var wood := Toon.make(Color(0.46, 0.3, 0.17), {"outline": 1.8})
	var iron := Toon.make(Color(0.32, 0.33, 0.36), {"outline": 1.8})
	var L := float(CLUB.length)
	var log_ := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.bottom_radius = float(CLUB.r0)
	cy.top_radius = float(CLUB.r1)
	cy.height = L
	cy.radial_segments = 10
	log_.mesh = cy
	log_.material_override = wood
	log_.position.y = L * 0.5 - float(CLUB.grip)
	_mallet.add_child(log_)
	var cap := MeshInstance3D.new()          # 끝 마구리 (둥글게)
	var sp := SphereMesh.new()
	sp.radius = float(CLUB.r1)
	sp.height = float(CLUB.r1) * 1.2
	sp.radial_segments = 10
	sp.rings = 5
	cap.mesh = sp
	cap.material_override = wood
	cap.position.y = L - float(CLUB.grip)
	_mallet.add_child(cap)
	for f in [0.62, 0.86]:                    # 쇠 띠 두 줄
		var band := MeshInstance3D.new()
		var c2 := CylinderMesh.new()
		var r := lerpf(float(CLUB.r0), float(CLUB.r1), f) + 0.018
		c2.top_radius = r
		c2.bottom_radius = r
		c2.height = 0.07
		c2.radial_segments = 10
		band.mesh = c2
		band.material_override = iron
		band.position.y = L * f - float(CLUB.grip)
		_mallet.add_child(band)
	for i in 3:                               # 나뭇가지 혹
		var knot := MeshInstance3D.new()
		var k2 := CylinderMesh.new()
		k2.top_radius = 0.02
		k2.bottom_radius = 0.045
		k2.height = 0.16
		k2.radial_segments = 6
		knot.mesh = k2
		knot.material_override = wood
		var y := L * (0.4 + 0.17 * i) - float(CLUB.grip)
		var ang := i * 2.2
		var r2 := lerpf(float(CLUB.r0), float(CLUB.r1), 0.4 + 0.17 * i)
		knot.position = Vector3(cos(ang) * r2, y, sin(ang) * r2)
		knot.rotation = Vector3(sin(ang) * 1.1, 0.0, -cos(ang) * 1.1)
		_mallet.add_child(knot)
	_skel.skeleton_updated.connect(_update_mallet)


## 몽둥이를 오른손에. 두 손이 가까우면(두손찍기) 두 손 잇는 방향, 아니면 팔뚝을 몸 뒤로 65° 꺾은 방향
func _update_mallet() -> void:
	if _mallet == null or not _visual.visible:
		if _mallet:
			_mallet.visible = false
		return
	_mallet.visible = true
	var st := _skel.global_transform
	var rt := st * _skel.get_bone_global_pose(_rh)
	var grip := rt.origin + rt.basis.y.normalized() * 0.12 * SCALE
	var up := _hang_dir()
	if _lh >= 0:
		var lp := (st * _skel.get_bone_global_pose(_lh)).origin
		var d := grip - lp
		var two := 1.0 - smoothstep(0.3, 0.55, d.length())
		if d.length() > 0.01:
			up = up.lerp(d.normalized(), two).normalized()
	var fwd := rt.basis.y.normalized()
	var x := up.cross(fwd).normalized()
	if x.length() < 0.1:
		x = rt.basis.z.normalized()
	var z := x.cross(up).normalized()
	var hand_xf := Transform3D(Basis(x, up, z).scaled(Vector3.ONE * SCALE), grip)
	_mallet.global_transform = hand_xf.interpolate_with(_plant_xf, _planted) if _planted > 0.0 else hand_xf
	if _rock and is_instance_valid(_rock) and _rock.get_meta("held", false):
		_rock.global_position = rt.origin + rt.basis.y.normalized() * 0.22 * SCALE


## 몽둥이 끝 위치 (판정·먼지)
func _club_tip() -> Vector3:
	if _mallet == null:
		return global_position + _fwd() * 2.5
	return _mallet.global_transform * Vector3(0.0, float(CLUB.length) - float(CLUB.grip), 0.0)   # 변환에 SCALE 이 들어 있음


# ---------------------------------------------------------------- 매 틱
func _physics_process(delta: float) -> void:
	if _anim:
		_anim.speed_scale = 0.0 if _hitstop > 0.0 else _anim_speed
	if _hitstop > 0.0:
		_hitstop -= delta
		return
	_t += delta
	var want_plant := 1.0 if _pat == "throw" and _state in ["windup", "attack"] or _pat == "throw" and _state == "recover" and _t < _recover_len() * 0.6 else 0.0
	_planted = move_toward(_planted, want_plant, delta / 0.3)
	var hv := Vector3.ZERO
	var to_t := Vector3.ZERO
	if target:
		to_t = target.global_position - global_position
		to_t.y = 0.0
	var dist := to_t.length()
	var grav := true
	match _state:
		"idle", "chase":
			_rest -= delta
			if target == null or dist > SIGHT * 1.6:
				_state = "idle"
				_play("idle")
			elif not _roared and dist < SIGHT:
				_roared = true
				_begin_roar()
			else:
				_state = "chase"
				hv = _think(to_t, delta)
		"roar":
			if _t >= 0.85 and not _flashed:
				_flashed = true
				_shake(0.25, true, 30.0)
				HitFx.ring(get_parent(), global_position, 4.0, Color(1, 0.95, 0.85, 0.5), 0.6)
			if _t >= _windup:
				_end_pattern(0.4)
		"windup":
			_windup_tick(to_t, delta)
		"attack":
			var r := _attack_tick(to_t, delta)
			hv = r.v
			grav = r.grav
		"recover":
			if _pat == "charge":
				hv = _charge_dir * CHARGE_SPEED * maxf(0.0, 0.35 - _t) * 2.0     # 미끄러지며 멈춤
			if _t >= _recover_len():
				_end_pattern(_rest_len())
		"stun":
			if _t >= _stun:
				_end_pattern(0.3)
		"dead":
			_dead_t += delta
			if _dead_t > 3.0:
				_visual.visible = int(_dead_t * 10.0) % 2 == 0
			if _dead_t > 4.0:
				_visual.visible = false
				collision_layer = 0
			if _dead_t > 4.4:
				queue_free()
	if grav and not is_on_floor():
		velocity.y -= GRAVITY * delta
	if _state != "attack" or _pat != "leap":
		velocity.x = hv.x
		velocity.z = hv.z
	move_and_slide()


## 다음 패턴 고르기 + 다가가기. 돌려줌: 이동 속도
func _think(to_t: Vector3, delta: float) -> Vector3:
	var dist := to_t.length()
	_face(to_t, delta, TURN)
	if _rest > 0.0:
		if dist > 2.8:
			_play("walk")
			return to_t.normalized() * WALK_SPEED * 0.7
		_play("idle")
		return Vector3.ZERO
	if _pat == "":
		_pat = _pick(to_t)
		_approach = 0.0
	# 내려찍기·휘두르기는 가까이 가서
	if _pat in ["smash", "sweep"] and dist > MELEE_RANGE:
		_approach += delta
		if _approach > 3.0:
			_pat = ""      # 너무 오래 못 붙으면 다시 고름 (멀어졌으면 도약·돌진·던지기)
			return Vector3.ZERO
		_play("walk")
		return to_t.normalized() * WALK_SPEED
	_begin(_pat, to_t)
	return Vector3.ZERO


func _pick(to_t: Vector3) -> String:
	var dist := to_t.length()
	var facing := _fwd().dot(to_t.normalized()) if dist > 0.05 else 1.0
	var w := {}
	if dist < 3.2:
		w = {"smash": 3.0, "sweep": 3.0, "stomp": 4.0 if facing < 0.5 else 1.5}
	elif dist < 5.6:
		w = {"smash": 2.0, "sweep": 2.0, "leap": 2.0, "charge": 1.0}
	elif dist < 10.0:
		w = {"leap": 3.0, "charge": 3.0, "throw": 1.5}
	else:
		w = {"throw": 3.0, "charge": 2.0, "leap": 0.5}
	if w.has(_last_pat) and w.size() > 1:
		w[_last_pat] = float(w[_last_pat]) * 0.25      # 같은 패턴 연달아 덜 나오게
	var sum := 0.0
	for k in w:
		sum += float(w[k])
	var r := randf() * sum
	for k in w:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return w.keys()[0]


func _begin_roar() -> void:
	_state = "roar"
	_t = 0.0
	_flashed = false
	_play("roar", true, 0.25)
	_windup = _anim.get_animation("roar").length if _anim and _anim.has_animation("roar") else 2.0
	_anim_speed = 1.0
	HitFx.tag(get_parent(), global_position + Vector3.UP * 3.3, "오우거" if _phase == 1 else "분노!", Color(1, 0.45, 0.3), 1.6)


func _pd() -> Dictionary:
	return PATTERNS[_pat]


func _speed_mul() -> float:
	return (0.85 if _phase == 2 else 1.0) * _dir.setting("windup")


func _begin(p: String, to_t: Vector3) -> void:
	_pat = p
	_last_pat = p
	var pd := _pd()
	_state = "windup"
	_t = 0.0
	_flashed = false
	_attack_hit = false
	_charge_hit = false
	_windup = float(pd.windup) * _speed_mul()
	_dir.boss_busy(self, true)
	_play(pd.anim, true, 0.25)
	_set_clip(pd.a0, pd.a1, _windup * float(pd.raise))
	if p == "throw":
		_rock = null
		# 몽둥이를 왼쪽 땅에 세워 꽂고 오른손으로 바위를 주움
		var side := Vector3.UP.cross(_fwd()).normalized()
		var base := global_position + (side * 0.95 + _fwd() * 0.35 + Vector3.UP * (float(CLUB.grip) - 0.25)) * SCALE
		_plant_xf = Transform3D((Basis(Vector3.UP, _visual.rotation.y + 0.4) * Basis(Vector3.RIGHT, 0.12)).scaled(Vector3.ONE * SCALE), base)


func _windup_tick(to_t: Vector3, delta: float) -> void:
	var pd := _pd()
	var left := _windup - _t
	if left > float(ATK.lock):
		_face(to_t, delta, TURN * (1.6 if _pat in ["charge", "leap", "throw"] else 1.0))
	if _t >= _windup * float(pd.raise) and float(pd.raise) < 1.0:
		_anim_speed = 0.04 * sin(_t * 40.0)          # 꼭대기에서 든 채 부들부들
	if pd.heavy and int(_t * 10.0) % 2 == 0:
		HitFx.flash(_visual, Color(1, 0.15, 0.05), 0.05)  # 가드 불가 = 몸이 빨갛게 깜빡 (고블린 강공격과 같은 규칙)
	if _pat == "charge" and int(_t * 6.0) != int((_t - delta) * 6.0):
		HitFx.spark(get_parent(), global_position + _fwd() * 0.6 + Vector3.UP * 0.1, false, Color(0.75, 0.68, 0.55))   # 땅 긁는 흙먼지
	if _pat == "throw":
		_hold_rock()
	if left <= float(ATK.flash) and not _flashed:
		_flashed = true
		HitFx.flash(_visual, Color(1, 0.95, 0.7), float(ATK.flash))
	if _t >= _windup:
		_start_strike(to_t)


func _start_strike(to_t: Vector3) -> void:
	var pd := _pd()
	_state = "attack"
	_t = 0.0
	match _pat:
		"leap":
			_leap_from = global_position
			var d := minf(to_t.length() - 1.5, 8.5)
			_leap_to = global_position + to_t.normalized() * maxf(d, 0.0)
			velocity = Vector3.ZERO
			_set_clip(pd.a1, pd.a2, LEAP_T)
		"charge":
			_charge_dir = _fwd()
			_rush_t = 0.0
			_rush_end = minf(CHARGE_MAX, (to_t.length() + 3.5) / CHARGE_SPEED)   # 주인공 자리를 3.5m 지나칠 만큼
			collision_mask = 1 | 2          # 돌진 중엔 고블린을 밀고 지나감
			_play("charge", true, 0.1)
			_anim_speed = 1.5
		_:
			_set_clip(pd.a1, pd.a2, float(pd.strike))


## 돌려줌 {v: 이동 속도, grav: 중력 적용}
func _attack_tick(to_t: Vector3, delta: float) -> Dictionary:
	var pd := _pd()
	var out := {"v": Vector3.ZERO, "grav": true}
	match _pat:
		"leap":
			var u := clampf(_t / LEAP_T, 0.0, 1.0)
			var p := _leap_from.lerp(_leap_to, u)
			p.y = _leap_from.y + 4.0 * LEAP_H * u * (1.0 - u)
			velocity = (p - global_position) / maxf(delta, 0.001)
			out.grav = false
			if _t >= LEAP_T:
				velocity = Vector3.ZERO
				_impact(global_position + _fwd() * 1.4, float(pd.range), 0.4)
				_to_recover()
		"charge":
			_rush_t += delta
			out.v = _charge_dir * CHARGE_SPEED
			if not _charge_hit and target and _touching(to_t, float(pd.range)):
				_charge_hit = true
				_rush_end = minf(_rush_end, _rush_t + 0.3)     # 들이받은 뒤 조금만 더 달리고 멈춤
				_hit_player(_charge_dir)
			var blocked := _rush_t > 0.2 and get_real_velocity().length() < CHARGE_SPEED * 0.35 and to_t.length() > 1.8
			var passed := to_t.dot(_charge_dir) < -2.5
			if blocked:
				_shake(0.3, true, 25.0)
				HitFx.spark(get_parent(), global_position + _charge_dir * 0.8 + Vector3.UP * 1.4, true, Color(0.9, 0.85, 0.7))
				_stun_for(1.8, "벽에 쾅!")       # 벽에 박으면 휘청 = 큰 반격 기회
			elif _rush_t >= _rush_end or passed:
				_to_recover()
		"throw":
			_hold_rock()
			if _t >= float(pd.hit_at) and not _attack_hit:
				_attack_hit = true
				_release_rock()
			if _t >= float(pd.strike):
				_to_recover()
		_:
			if not _attack_hit and _t >= float(pd.hit_at):
				_attack_hit = true
				if _pat == "stomp":
					_impact(global_position + _fwd() * 0.4, float(pd.range), 0.25)
				else:
					_melee_hit(to_t)
			if _t >= float(pd.strike):
				_to_recover()
	return out


func _to_recover() -> void:
	var pd := _pd()
	_state = "recover"
	_t = 0.0
	_dir.boss_busy(self, false)
	collision_mask = 1 | 2 | 4
	if _pat == "charge":
		_play("idle", false, 0.35)
		_anim_speed = 0.6
	else:
		_set_clip(pd.a2, pd.a3, _recover_len())


func _recover_len() -> float:
	return float(PATTERNS[_pat].recover) if _pat != "" else 0.5


func _rest_len() -> float:
	return randf_range(0.6, 1.2) if _phase == 2 else randf_range(1.0, 1.8)


func _end_pattern(rest: float) -> void:
	_dir.boss_busy(self, false)
	_state = "chase"
	_t = 0.0
	_rest = rest
	_pat = ""
	_anim_speed = 1.0
	_play("idle", false, 0.3)
	if _rock and is_instance_valid(_rock) and _rock.get_meta("held", false):
		_rock.queue_free()
	_rock = null
	if _phase == 1 and hp <= OGRE_HP * 0.5:
		_phase = 2
		_begin_roar()


# ---------------------------------------------------------------- 판정
## 몽둥이 내려찍기·휘두르기: 앞쪽 부채꼴
func _melee_hit(to_t: Vector3) -> void:
	var pd := _pd()
	var tip := _club_tip()
	HitFx.ring(get_parent(), Vector3(tip.x, global_position.y, tip.z), 1.2 if _pat == "smash" else 0.8, Color(0.9, 0.85, 0.7, 0.7), 0.3)
	_shake(0.16 if _pat == "smash" else 0.1, _pat == "smash", 14.0)
	if target == null:
		return
	if to_t.length() > float(pd.range) + 0.3 or _fwd().dot(to_t.normalized()) < float(pd.cone):
		return
	_hit_player(to_t.normalized())


## 바닥 충격(도약 착지·발 구르기): center 에서 radius 안이면 맞음 (대시로 범위 밖으로 빠져 피함)
func _impact(center: Vector3, radius: float, shake: float) -> void:
	HitFx.ring(get_parent(), Vector3(center.x, global_position.y, center.z), radius, Color(1, 0.92, 0.75, 0.75), 0.45)
	HitFx.spark(get_parent(), center + Vector3.UP * 0.2, true, Color(0.8, 0.72, 0.58))
	_shake(shake, true, 20.0)
	if target == null:
		return
	var d := target.global_position - center
	d.y = 0.0
	if d.length() > radius + 0.3:
		return
	_hit_player(d.normalized() if d.length() > 0.05 else _fwd())


func _hit_player(dir: Vector3) -> void:
	if target == null or not target.has_method("receive_hit"):
		return
	var pd := _pd()
	var info := {"dmg": float(pd.dmg) * _dir.setting("damage"), "dir": dir, "push": 0.4, "hitstop": 0.14,
		"strong": true, "heavy": bool(pd.heavy), "from": self, "cc": pd.cc}
	var res: Dictionary = target.receive_hit(info)
	if not res.is_empty() and not res.has("perfect"):
		_hitstop = 0.09


func _touching(to_t: Vector3, r: float) -> bool:
	return to_t.length() < r + 0.3 and absf(target.global_position.y - global_position.y) < 2.0


func _shake(amount: float, strong: bool, reach: float) -> void:
	if target and target.has_method("shake"):
		var d := target.global_position.distance_to(global_position)
		var k := clampf(1.0 - d / reach, 0.0, 1.0)
		if k > 0.0:
			target.shake(amount * (0.4 + 0.6 * k), strong and k > 0.5)


# ---------------------------------------------------------------- 바위
## 손이 땅에 닿는 순간부터 왼손에 바위가 생겨 따라다님
func _hold_rock() -> void:
	if _rock != null or _anim == null or _anim.current_animation_position < ROCK_PICK:
		return
	_rock = ROCK_SCRIPT.new()
	_rock.set_meta("held", true)
	get_parent().add_child(_rock)
	_rock.global_position = global_position + _fwd()
	HitFx.spark(get_parent(), global_position + _fwd() * 0.9 + Vector3.UP * 0.1, false, Color(0.75, 0.68, 0.55))


func _release_rock() -> void:
	if _rock == null or not is_instance_valid(_rock):
		_rock = null
		_hold_rock_now()
	_rock.set_meta("held", false)
	var aim := target.global_position if target else global_position + _fwd() * 10.0
	_rock.target = target
	_rock.info = {"dmg": float(_pd().dmg) * _dir.setting("damage"), "push": 0.4, "hitstop": 0.12, "strong": true, "cc": _pd().cc}
	_rock.launch(_rock.global_position, aim)
	_rock = null


func _hold_rock_now() -> void:
	_rock = ROCK_SCRIPT.new()
	get_parent().add_child(_rock)
	_rock.global_position = global_position + Vector3.UP * 2.6


# ---------------------------------------------------------------- 맞기
## 슈퍼아머: 피해·번쩍만. 반려(퍼펙트 가드)는 가드 되는 패턴 준비·치는 중에만 휘청
func take_hit(info: Dictionary) -> Dictionary:
	if _state == "dead":
		return {}
	var dmg := float(info.dmg)
	hp = maxf(0.0, hp - dmg)
	_hp_show = 4.0
	_hpfill.scale.x = maxf(hp / OGRE_HP, 0.001)
	_hitstop = minf(float(info.get("hitstop", 0.06)), 0.05)
	HitFx.flash(_visual, Color(1, 1, 1))
	if hp <= 0.0:
		_dir.boss_busy(self, false)
		if _rock and is_instance_valid(_rock) and _rock.get_meta("held", false):
			_rock.queue_free()
		_die(info.get("dir", -_fwd()) * 0.2)
		return {"dmg": dmg, "killed": true}
	if info.get("parry", false) and _state in ["windup", "attack"] and _pat != "" and not _pd().heavy:
		_stun_for(1.6, "휘청")
	elif _state == "stun" and _anim and _anim.has_animation("hit") and dmg > 0.0 and _cur_anim != "hit":
		_play("hit", true, 0.1)
	return {"dmg": dmg}


func _stun_for(dur: float, label: String) -> void:
	_dir.boss_busy(self, false)
	collision_mask = 1 | 2 | 4
	if _rock and is_instance_valid(_rock) and _rock.get_meta("held", false):
		_rock.queue_free()
	_rock = null
	_state = "stun"
	_t = 0.0
	_stun = dur
	_play("hit", true, 0.12)
	_anim_speed = 0.8
	HitFx.tag(get_parent(), global_position + Vector3.UP * 3.2, label, Color(1, 0.9, 0.3), dur)


func _die(dir: Vector3) -> void:
	_state = "dead"
	_dead_t = 0.0
	_hpbar.visible = false
	velocity = Vector3(dir.x, 0.0, dir.z)
	_play("die", true, 0.2)
	_anim_speed = 1.0
	_shake(0.2, true, 25.0)
