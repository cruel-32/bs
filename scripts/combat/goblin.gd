extends CharacterBody3D

signal defeated
## 전투 시험용 적: 고블린 (docs/design/05_전투.md 타격감·상태). 쫓아와서 예고 동작(빨갛게 깜빡임) 뒤 몽둥이로 친다.
## 공격 박자(ATK): 긴 준비 동작(팔을 천천히 치켜듦 + 머리 위 '!' + 바닥 공격 범위가 차오름) → 내려치기 직전 번쩍 → 빠른 내려치기 → 긴 후딜(반격 기회).
## 4번째 공격마다 강공격(빨간 테두리, 가드 불가, 넉백). 맞으면 히트스톱·발광·밀림·피격 동작, CC(넉백·에어본·스턴·끌어당김).
## 쓰러지면 사라진다 (소환 버튼·G 키로 한 마리씩 새로 부름).
## 겉모습: assets/enemies/goblin/goblin.glb — 12-17 '날렵한 전사' 고블린(키 1.25m = 주인공의 77%). Meshy 그림 → image-to-3d → remesh 19000 → rig,
##         동작 idle0 walk run attack128(망치 내려치기) heavy237(기 모아 찍기) hit179 knockdown190 die189 를 tools/blender/build_goblin.py 로 합침.
##         나무 망치는 코드로 만들어 오른손에 붙임 (_make_mallet). 원본: /mnt/project-files/bs/enemy/goblin2_src/
##         파일이 없으면 도형으로 만든 임시 고블린.

const HitFx := preload("res://scripts/combat/hit_fx.gd")
const EnemyDirector := preload("res://scripts/combat/enemy_director.gd")
const Toon := preload("res://scripts/world/toon.gd")
const TOON_CHAR := preload("res://shaders/toon_char.gdshader")   # 주인공과 같은 텍스처 캐릭터용 셀 명암
const OUTLINE_COLOR := Color(0.16, 0.22, 0.1)                   # 짙은 풀색 외곽선
const MODEL := "res://assets/enemies/goblin/goblin.glb"
const MODEL_YAW := PI          ## Meshy 모델은 +Z 가 앞이라 돌려서 -Z 를 앞으로
const LOOPS := ["idle", "walk", "run"]
static var _prepared := {}     ## 애니메이션 라이브러리를 한 번만 손봄
const MAX_HP := 120.0
const SPEED := 2.2
const SIGHT := 14.0
const ATTACK_RANGE := 1.75
const ATTACK_COOLDOWN := 0.4   ## 공격 뒤 쉬는 시간은 EnemyDirector(난이도 표 rest) 가 정함
const RING := 3.4              ## 공격권이 없을 때 주인공과 두는 거리 (둘러싸고 기다림)
const STRAFE_SPEED := 0.8
const APPROACH_GIVE_UP := 2.5  ## 공격권 받고 이 초 안에 못 다가가면 돌려줌
## 공격 박자 (초). 난이도·공격 순번(토큰) 작업 때 여기 값과 windup_scale 만 바꾸면 됨
const ATK := {
	"lock": 0.35,          ## 준비 끝 이 초 동안은 몸을 안 돌림 → 옆으로 피하면 빗나감
	"flash": 0.25,         ## 휘두르기 직전 번쩍 = 가드 누를 신호 (퍼펙트 가드 0.15초 창보다 조금 길게)
	"hit_from": 0.07, "hit_to": 0.22,   ## 판정 구간 (휘두르기 시작부터)
}
## 공격 종류별 박자와 동작 구간 (초)
## windup = 준비 동작(플레이어가 보고 가드·회피를 고를 시간), raise = 준비 중 꼭대기에 닿는 비율(나머지는 든 채 부들부들),
## strike = 휘두르기, recover = 후딜(반격 기회). anim 의 raise_from~raise_to 를 준비 동안, ~strike_to 를 휘두르기, ~recover_to 를 후딜 동안 재생
## quick = 일반 공격: Meshy 219 한 손 휘두르기 (망치를 뒤로 뺐다가 옆으로 후림)
## heavy = 강공격(가드 불가): Meshy 237 의 웅크려 힘 모으기(pre_*) → Meshy 128 두 손 망치 내려치기
const KINDS := {
	"quick": {"anim": "quick", "windup": 0.8, "raise": 0.65, "strike": 0.14, "recover": 0.6,
		"raise_from": 0.05, "raise_to": 0.4, "strike_to": 0.68, "recover_to": 1.4},
	"heavy": {"anim": "attack", "windup": 2.0, "raise": 0.85, "strike": 0.18, "recover": 1.0,
		"pre_anim": "heavy", "pre_from": 0.6, "pre_to": 2.45, "pre_frac": 0.45,
		"raise_from": 0.25, "raise_to": 1.2, "strike_to": 1.66, "recover_to": 1.85},
}
## 나무 망치 (손에 붙임). 두 손이 가까우면 두 손을 잇는 방향으로 자루를 둠
const MALLET := {"handle": 0.78, "head": Vector3(0.3, 0.17, 0.17), "grip": 0.22}
const GRAVITY := 9.8

var hurt_height := 1.1
var hurt_radius := 0.42
var hp := MAX_HP
var display_name := "고블린"
var level := 1
var model_path := MODEL           ## 원거리 고블린 등 하위 스크립트가 _init 에서 바꿈
var kinds: Dictionary = KINDS
var heavy_every := 4               ## 몇 번째 공격마다 강공격 (0 = 없음)
var attack_range := ATTACK_RANGE
var lunge := 1.5                   ## 휘두를 때 앞으로 내딛는 속도
var windup_scale := 1.0           ## 난이도용: 준비 동작 길이 배수 (쉬움 1.3, 어려움 0.8 같은 식)
var show_bar := false              ## 머리 위 3D HP 막대 (화면 HUD 가 이름판을 그리면 끔)
var ground_loaded: Callable
var _suspended := false
var target: Node3D                 ## 주인공 (player)
var spawn_pos := Vector3.ZERO

var _state := "idle"               ## idle chase windup attack recover hit cc down dead
var _t := 0.0
var _hitstop := 0.0
var _cc := {}
var _push := Vector3.ZERO
var _attack_n := 0
var _cool := 0.0
var _heavy := false
var _attack_hit := false
var _dead_t := 0.0
var _visual: Node3D
var _anim: AnimationPlayer
var _hpbar: Node3D
var _hpfill: MeshInstance3D
var _hp_show := 0.0
var _tele: MeshInstance3D          ## 강공격 빨간 테두리 / 예고 표시
var _cur_anim := ""
var _anim_speed := 1.0
var _windup := 1.0                 ## 이번 공격의 준비 시간
var _flashed := false
var _bang: Label3D                 ## 머리 위 '!'
var _zone: Node3D                  ## 바닥 공격 범위 (테두리 + 차오르는 칸)
var _zone_fill: MeshInstance3D
var _dir: Node                     ## EnemyDirector
var _strafe := 1.0                 ## 옆걸음 방향 (+1/-1)
var _strafe_t := 0.0
var _approach_t := 0.0
var _clip := "quick"               ## 이번 공격 종류 (KINDS 키)
var _pre_done := true
var _skel: Skeleton3D
var _rh := -1
var _lh := -1
var _rfa := -1
var _mallet: Node3D


func _ready() -> void:
	add_to_group("enemy")
	spawn_pos = global_position
	collision_layer = 4
	collision_mask = 1 | 2 | 4   # 지형·소품 + 다른 고블린
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.25
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.625
	add_child(col)
	floor_snap_length = 0.3
	_make_visual()
	_make_hpbar()
	_dir = EnemyDirector.of(self)
	_strafe = -1.0 if randf() < 0.5 else 1.0
	_strafe_t = randf_range(1.5, 3.5)


func alive() -> bool:
	return _state != "dead"


# ---------------------------------------------------------------- 겉모습
func _make_visual() -> void:
	if ResourceLoader.exists(model_path):
		var packed: PackedScene = load(model_path)
		_visual = Node3D.new()            # 몸 방향을 돌리는 마디 (모델 앞 = -Z 로 맞춤)
		add_child(_visual)
		var m: Node3D = packed.instantiate()
		m.rotation.y = MODEL_YAW
		_visual.add_child(m)
		_anim = _find_anim(m)
		_prepare_anims()
		_apply_toon(m)
		var aabb := _visual_aabb(_visual)
		hurt_height = clampf(aabb.size.y, 0.8, 1.8)
		_make_weapon(m)
	else:
		_visual = _placeholder()
		add_child(_visual)
	_play("idle")


## 주인공·배경처럼 툰 셰이더 (3단 셀 명암 + 외곽선)
func _apply_toon(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si)
			if not src is BaseMaterial3D:
				continue
			var b := src as BaseMaterial3D
			var mat := ShaderMaterial.new()
			mat.shader = TOON_CHAR
			mat.set_shader_parameter("albedo", b.albedo_color)
			if b.albedo_texture:
				mat.set_shader_parameter("albedo_tex", b.albedo_texture)
			mat.set_shader_parameter("saturation", 1.15)
			if Toon.outline_enabled:
				mat.next_pass = Toon.outline(OUTLINE_COLOR, 1.3)
				mat.next_pass.set_shader_parameter("depth_push", 0.02)
			mi.set_surface_override_material(si, mat)
	for c in n.get_children():
		_apply_toon(c)


func _make_weapon(m: Node) -> void:
	_make_mallet(m)


func _make_mallet(m: Node) -> void:
	var sks := m.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	_skel = sks[0]
	_rh = _skel.find_bone("RightHand")
	var hb := _skel.find_bone("Head")
	if hb >= 0:   # 스킨 메시 AABB 는 믿을 수 없어서 머리 뼈로 키를 잼
		hurt_height = clampf((_skel.global_transform * _skel.get_bone_global_rest(hb)).origin.y - global_position.y + 0.22, 0.8, 1.8)
	_lh = _skel.find_bone("LeftHand")
	_rfa = _skel.find_bone("RightForeArm")
	if _rh < 0:
		return
	_mallet = Node3D.new()
	_mallet.top_level = true
	add_child(_mallet)
	var wood := Toon.make(Color(0.52, 0.34, 0.19), {"outline": 1.6})
	var dark := Toon.make(Color(0.4, 0.25, 0.13), {"outline": 1.6})
	var handle := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.028
	cy.bottom_radius = 0.032
	cy.height = float(MALLET.handle)
	handle.mesh = cy
	handle.material_override = wood
	handle.position.y = float(MALLET.handle) * 0.5 - float(MALLET.grip)   # 자루 +Y 방향으로 머리
	_mallet.add_child(handle)
	var head := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = MALLET.head
	head.mesh = bx
	head.material_override = dark
	head.position.y = float(MALLET.handle) - float(MALLET.grip)
	_mallet.add_child(head)
	for side in [-1.0, 1.0]:      # 망치 머리 양쪽 띠
		var band := MeshInstance3D.new()
		var b2 := BoxMesh.new()
		b2.size = Vector3(0.03, MALLET.head.y + 0.02, MALLET.head.z + 0.02)
		band.mesh = b2
		band.material_override = wood
		band.position = head.position + Vector3(side * MALLET.head.x * 0.36, 0.0, 0.0)
		_mallet.add_child(band)
	_skel.skeleton_updated.connect(_update_mallet)


## 망치를 오른손에. 두 손이 자루를 함께 쥐면(가까우면) 왼손→오른손 방향이 자루, 아니면 손등 방향
func _update_mallet() -> void:
	if _mallet == null or not _visual.visible:
		if _mallet:
			_mallet.visible = false
		return
	_mallet.visible = true
	var st := _skel.global_transform
	var rt := st * _skel.get_bone_global_pose(_rh)
	var grip := rt.origin + rt.basis.y.normalized() * 0.07
	var up: Vector3
	if _lh >= 0:
		var lp := (st * _skel.get_bone_global_pose(_lh)).origin + Vector3.ZERO
		var d := grip - lp
		var two := 1.0 - smoothstep(0.18, 0.32, d.length())
		var single := _hang_dir()
		up = single.lerp(d.normalized(), two).normalized() if d.length() > 0.01 else single
	else:
		up = _hang_dir()
	var fwd := rt.basis.y.normalized()
	var x := up.cross(fwd).normalized()
	if x.length() < 0.1:
		x = rt.basis.z.normalized()
	var z := x.cross(up).normalized()
	_mallet.global_transform = Transform3D(Basis(x, up, z), grip)


## 한 손으로 쥘 때 자루 방향 = 팔뚝 방향을 몸 뒤쪽으로 65° 꺾은 쪽 (주먹으로 쥔 각도).
## 팔을 내리면 머리가 앞 아래(끌고 다님), 머리 위로 들면 머리 뒤(치켜든 예고), 앞으로 뻗으면 바닥 쪽(내려찍기)
func _hang_dir() -> Vector3:
	var st := _skel.global_transform
	var hand := (st * _skel.get_bone_global_pose(_rh)).origin
	var elbow := (st * _skel.get_bone_global_pose(_rfa)).origin if _rfa >= 0 else hand + Vector3.UP * 0.25
	var arm := (hand - elbow).normalized()
	var right := _fwd().cross(Vector3.UP).normalized()
	return arm.rotated(right, deg_to_rad(65.0)).normalized()


## 반복 동작 설정 + 골반 앞뒤·좌우 이동 지우기 (몸 이동은 CharacterBody3D 가 함, 위아래 출렁임은 남김)
func _prepare_anims() -> void:
	if _anim == null:
		return
	for lib_name in _anim.get_animation_library_list():
		var lib := _anim.get_animation_library(lib_name)
		if _prepared.has(lib):
			continue
		_prepared[lib] = true
		for an in lib.get_animation_list():
			var a := lib.get_animation(an)
			if an in LOOPS:
				a.loop_mode = Animation.LOOP_LINEAR
			for ti in a.get_track_count():
				if a.track_get_type(ti) != Animation.TYPE_POSITION_3D:
					continue
				var path := str(a.track_get_path(ti))
				if not path.ends_with(":Hips"):
					continue
				if a.track_get_key_count(ti) == 0:
					continue
				var p0: Vector3 = a.track_get_key_value(ti, 0)
				for k in a.track_get_key_count(ti):
					var v: Vector3 = a.track_get_key_value(ti, k)
					a.track_set_key_value(ti, k, Vector3(p0.x, v.y, p0.z) if an != "knockdown" and an != "die" else v)


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var a := _find_anim(c)
		if a:
			return a
	return null


func _visual_aabb(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _placeholder() -> Node3D:
	var root := Node3D.new()
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.42, 0.62, 0.25)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.45, 0.3, 0.18)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 0.8
	body.mesh = cap
	body.material_override = cloth
	body.position.y = 0.55
	root.add_child(body)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.24
	sph.height = 0.44
	head.mesh = sph
	head.material_override = skin
	head.position.y = 1.08
	root.add_child(head)
	for side in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var pr := PrismMesh.new()
		pr.size = Vector3(0.1, 0.32, 0.06)
		ear.mesh = pr
		ear.material_override = skin
		ear.position = Vector3(0.26 * side, 1.14, 0.0)
		ear.rotation.z = -1.2 * side
		root.add_child(ear)
	var club := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.07
	cy.bottom_radius = 0.035
	cy.height = 0.6
	club.mesh = cy
	club.material_override = cloth
	club.position = Vector3(0.35, 0.7, -0.15)
	club.rotation.x = -0.6
	club.name = "Club"
	root.add_child(club)
	return root


func _make_hpbar() -> void:
	_hpbar = Node3D.new()
	add_child(_hpbar)
	_hpbar.position.y = hurt_height + 0.35
	var bg := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.8, 0.09)
	bg.mesh = q
	bg.material_override = _bar_mat(Color(0.08, 0.05, 0.05, 0.85), 0)
	_hpbar.add_child(bg)
	_hpfill = MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2(0.76, 0.06)
	q2.center_offset = Vector3(0.38, 0.0, 0.0)
	_hpfill.mesh = q2
	_hpfill.material_override = _bar_mat(Color(0.9, 0.2, 0.15), 1)
	_hpfill.position.x = -0.38
	_hpbar.add_child(_hpfill)
	_hpbar.visible = false
	# 예고·강공격 표시 (발밑 원)
	_tele = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.7
	disc.bottom_radius = 0.7
	disc.height = 0.02
	_tele.mesh = disc
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.albedo_color = Color(1, 0.15, 0.1, 0.0)
	_tele.material_override = tm
	_tele.position.y = 0.05
	_tele.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tele)
	_make_warning()


## 공격 예고: 머리 위 '!' + 앞쪽 바닥에 맞는 범위(차오르는 칸)
func _make_warning() -> void:
	_bang = Label3D.new()
	_bang.text = "!"
	_bang.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bang.no_depth_test = true
	_bang.render_priority = 5
	_bang.font_size = 72
	_bang.outline_size = 14
	_bang.pixel_size = 0.006
	_bang.outline_modulate = Color(0.15, 0.02, 0.0)
	_bang.position.y = hurt_height + 0.45
	_bang.visible = false
	add_child(_bang)
	_zone = Node3D.new()
	_zone.position.y = 0.04
	_zone.visible = false
	_visual.add_child(_zone)
	var length := attack_range + 0.35
	var outline := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1.3, length)
	q.center_offset = Vector3(0.0, 0.0, -length * 0.5)
	outline.mesh = q
	outline.material_override = _zone_mat(Color(1.0, 0.25, 0.15, 0.18))
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_zone.add_child(outline)
	_zone_fill = MeshInstance3D.new()
	var q2 := PlaneMesh.new()
	q2.size = Vector2(1.3, 1.0)
	q2.center_offset = Vector3(0.0, 0.01, -0.5)
	_zone_fill.mesh = q2
	_zone_fill.material_override = _zone_mat(Color(1.0, 0.2, 0.1, 0.4))
	_zone_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_zone_fill.scale.z = 0.001
	_zone.add_child(_zone_fill)
	_zone.set_meta("length", length)


func _zone_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = c
	return m


func _show_warning(on: bool, k := 0.0) -> void:
	_bang.visible = false          # 사용자: '!' 도 쓰지 않음 (동작으로만 알아보게)
	_zone.visible = false          # 사용자: 바닥 빨간 범위 표시는 쓰지 않음 (동작으로 알아보게)
	if not on:
		return
	var c := Color(1.0, 0.12, 0.08) if _heavy else Color(1.0, 0.8, 0.15)
	var left := _windup - _t
	if left <= float(ATK.flash):
		c = Color(1.0, 1.0, 1.0) if not _heavy else Color(1.0, 0.3, 0.2)
	_bang.text = "!!" if _heavy else "!"
	_bang.modulate = c
	_bang.scale = Vector3.ONE * (1.0 + 0.15 * sin(_t * 18.0) + (0.35 if left <= float(ATK.flash) else 0.0))
	_zone_fill.scale.z = maxf(float(_zone.get_meta("length")) * clampf(k, 0.0, 1.0), 0.001)
	var fm: StandardMaterial3D = _zone_fill.material_override
	fm.albedo_color = Color(1.0, 0.2, 0.1, 0.55 if left <= float(ATK.flash) else 0.35)


func _bar_mat(c: Color, prio: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = true
	m.render_priority = prio
	m.albedo_color = c
	return m


func _play(name_: String, restart := false, blend := 0.12) -> void:
	if _anim == null:
		return
	if not _anim.has_animation(name_):
		return
	if _cur_anim == name_ and not restart:
		return
	_cur_anim = name_
	_anim.play(name_, blend)
	_anim_speed = 1.0
	if restart:
		_anim.seek(0.0, true)


# ---------------------------------------------------------------- 매 틱
func _exit_tree() -> void:
	if is_instance_valid(_dir):
		_dir.forget(self)


func _physics_process(delta: float) -> void:
	if ground_loaded.is_valid() and not ground_loaded.call(global_position):
		if not _suspended:
			_suspended = true
			_dir.forget(self)
			if _state == "dead":
				queue_free()
			elif _state in ["chase","windup","attack","recover"]:
				_state = "idle"
				_t = 0.0
				_approach_t = 0.0
				_show_warning(false)
				_play("idle")
		return
	_suspended = false
	if _anim:
		_anim.speed_scale = 0.0 if _hitstop > 0.0 else _anim_speed
	if _hitstop > 0.0:
		_hitstop -= delta
		return
	_t += delta
	_hp_show -= delta
	_hpbar.visible = show_bar and _hp_show > 0.0 and _state != "dead"
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var hv := Vector3.ZERO
	var to_t := Vector3.ZERO
	if target:
		to_t = target.global_position - global_position
		to_t.y = 0.0
	_cool -= delta
	var tm: StandardMaterial3D = _tele.material_override
	tm.albedo_color.a = 0.0
	if _state != "windup":
		_show_warning(false)
	match _state:
		"idle", "chase":
			if target and to_t.length() < SIGHT:
				_state = "chase"
				hv = _engage(to_t, delta)
			else:
				_state = "idle"
				_play("idle")
		"windup":
			var left := _windup - _t
			if left > float(ATK.lock):
				_face(to_t, delta, 5.0)
			var kd: Dictionary = kinds[_clip]
			if _heavy:
				if int(_t * 12.0) % 2 == 0:
					HitFx.flash(_visual, Color(1, 0.1, 0.05), 0.05)
			# 강공격: 웅크려 힘 모으기가 끝나면 일어나며 망치를 치켜듦
			if not _pre_done and _t >= _windup * float(kd.pre_frac):
				_pre_done = true
				_play(kd.anim, false, 0.3)
				_anim.seek(float(kd.raise_from), true)
				_set_clip(kd.raise_from, kd.raise_to, _windup * (float(kd.raise) - float(kd.pre_frac)))
			# 꼭대기에 닿으면 든 채 부들부들 (거의 멈춤)
			if _pre_done and _t >= _windup * float(kd.raise):
				_anim_speed = 0.04 * sin(_t * 40.0)
			if left <= float(ATK.flash) and not _flashed:
				_flashed = true
				HitFx.flash(_visual, Color(1, 0.95, 0.7), float(ATK.flash))
			if _t >= _windup:
				_state = "attack"
				_t = 0.0
				_attack_hit = false
				_set_clip(kinds[_clip].raise_to, kinds[_clip].strike_to, float(kinds[_clip].strike))
		"attack":
			hv = _fwd() * (lunge if _t < float(kinds[_clip].strike) else 0.0)
			if not _attack_hit and _t >= float(ATK.hit_from) and _t <= float(ATK.hit_to):
				_try_hit_target(to_t)
			if _t >= float(kinds[_clip].strike):
				_state = "recover"
				_t = 0.0
				_set_clip(kinds[_clip].strike_to, kinds[_clip].recover_to, float(kinds[_clip].recover))
		"recover":
			if _t >= float(kinds[_clip].recover):
				_dir.release(self)
				_play("idle")
				_state = "chase"
				_cool = ATTACK_COOLDOWN * randf_range(0.8, 1.3)
		"hit":
			hv = _push
			_push = _push.move_toward(Vector3.ZERO, 8.0 * delta)
			if _t >= 0.4:
				_state = "chase"
		"cc":
			hv = _cc_velocity(delta)
			if _cc.type == "slam_bounce":
				_cc.slam_t = float(_cc.get("slam_t", 0.0)) - delta
				if is_on_floor() or float(_cc.slam_t) <= 0.0:
					var bh := float(_cc.get("height", 1.55))
					velocity.y = sqrt(2.0 * GRAVITY * bh)
					_cc.type = "airborne"
					_cc.vel = _cc.get("bounce_vel", Vector3.ZERO)
					HitFx.ring(get_parent(), global_position, 1.35, Color(1.0, 0.85, 0.45, 0.85), 0.28)
					HitFx.spark(get_parent(), global_position + Vector3.UP * 0.2, true, Color(1.0, 0.85, 0.45))
			_cc.t -= delta
			if _cc.t <= 0.0 and (is_on_floor() or not (_cc.type in ["airborne", "slam_bounce"])):
				if _cc.type == "airborne" or _cc.type == "knockback" and float(_cc.get("dist", 0.0)) >= 2.5:
					_state = "down"
					_t = 0.0
					_play("knockdown")
				else:
					_state = "chase"
				_cc = {}
		"down":
			if _t >= 0.9:
				_state = "chase"
				_cool = 0.6
		"dead":
			_dead_t += delta
			if _dead_t > 1.6:
				_visual.visible = int(_dead_t * 10.0) % 2 == 0
			if _dead_t > 2.6:
				_visual.visible = false
				collision_layer = 0
			if _dead_t > 3.0:
				queue_free()       # 시험용: 다시 나오지 않음 (소환 버튼으로 새로)
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()
	_update_lean(delta)
	_update_placeholder_pose()


## 준비 동작을 크게 보이게: 천천히 뒤로 젖히고(움츠림) → 내려칠 때 앞으로 확 숙임 → 후딜 동안 제자리
func _update_lean(delta: float) -> void:
	if _anim == null or _state == "dead":
		return
	var want := 0.0
	var rate := 6.0
	match _state:
		"windup":
			var kd: Dictionary = kinds[_clip]
			var from := float(kd.get("pre_frac", 0.0))
			want = 0.0 if not _pre_done else 0.22 * smoothstep(from, float(kd.raise), _t / _windup)
			rate = 10.0
		"attack":
			want = -0.2
			rate = 30.0
		"recover":
			want = -0.2 * (1.0 - clampf(_t / float(kinds[_clip].recover), 0.0, 1.0))
	_visual.rotation.x = lerpf(_visual.rotation.x, want, 1.0 - exp(-rate * delta))


## 주인공을 봤을 때 (공격권 받기 → 다가가서 공격 / 없으면 둘러싸고 기다림). 돌려줌: 이동 속도
## 원거리 고블린(goblin_slinger.gd) 은 이 함수를 바꿔 씀
func _engage(to_t: Vector3, delta: float) -> Vector3:
	var hv := Vector3.ZERO
	var cost := 2 if heavy_every > 0 and (_attack_n + 1) % heavy_every == 0 else 1     # 강공격은 공격권 2개
	var has: bool = _dir.holds(self) or (_cool <= 0.0 and _dir.request(self, cost))
	if has:
		_approach_t += delta
		if _approach_t > APPROACH_GIVE_UP:
			_dir.release(self)
			_approach_t = 0.0
		elif to_t.length() > attack_range:
			hv = to_t.normalized() * SPEED
			_face(to_t, delta, 8.0)
			_play("walk")
		else:
			_face(to_t, delta, 10.0)
			_play("idle")
			if _dir.can_start(self):
				_dir.started(self)
				_approach_t = 0.0
				_begin_attack()
	else:
		hv = _wait_move(to_t, delta)
		_face(to_t, delta, 8.0)
		_play("walk" if hv.length() > 0.3 else "idle")
	return hv


## 공격권이 없을 때: 주인공에게서 RING 만큼 떨어져 옆걸음으로 빙빙 돎
func _wait_move(to_t: Vector3, delta: float) -> Vector3:
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(1.5, 3.5)
		_strafe = -_strafe if randf() < 0.6 else _strafe
	var d := to_t.length()
	if d < 0.05:
		return Vector3.ZERO
	var radial := to_t / d
	var tangent := radial.cross(Vector3.UP) * _strafe
	var v := radial * clampf((d - RING) * 2.0, -SPEED * 0.8, SPEED) + tangent * STRAFE_SPEED
	return v


func _cc_velocity(_delta: float) -> Vector3:
	match _cc.type:
		"knockback":
			return _cc.vel
		"airborne":
			return _cc.vel
		"slam_bounce":
			return _cc.vel
		"pull":
			var to: Vector3 = _cc.to - global_position
			to.y = 0.0
			return to.normalized() * minf(to.length() * 6.0, 5.0) if to.length() > 0.8 else Vector3.ZERO
	return Vector3.ZERO


func _fwd() -> Vector3:
	return Vector3(-sin(_visual.rotation.y), 0.0, -cos(_visual.rotation.y)) if _visual else Vector3.FORWARD


func _face(d: Vector3, delta: float, rate: float) -> void:
	if d.length() < 0.05:
		return
	var want := atan2(-d.x, -d.z) + _face_offset()
	_visual.rotation.y = lerp_angle(_visual.rotation.y, want, 1.0 - exp(-rate * delta))


## 몸을 대상에서 얼마나 돌려 서는지 (라디안). 새총꾼은 쏠 때 옆으로 서서 왼팔로 조준
func _face_offset() -> float:
	return 0.0


func _begin_attack() -> void:
	_attack_n += 1
	_heavy = heavy_every > 0 and _attack_n % heavy_every == 0
	_state = "windup"
	_t = 0.0
	_flashed = false
	_clip = "heavy" if _heavy else "quick"
	var kd: Dictionary = kinds[_clip]
	_windup = float(kd.windup) * windup_scale * _dir.setting("windup")
	_pre_done = not kd.has("pre_anim") or _anim == null or not _anim.has_animation(kd.pre_anim)
	if _pre_done:
		_play(kd.anim, true)
		_set_clip(kd.raise_from, kd.raise_to, _windup * float(kd.raise))
	else:
		_play(kd.pre_anim, true)
		_set_clip(kd.pre_from, kd.pre_to, _windup * float(kd.pre_frac))


## 지금 동작의 a~b 초 구간을 dur 초에 걸쳐 재생
func _set_clip(a: float, b: float, dur: float) -> void:
	if _anim == null or _cur_anim == "":
		return
	if absf(_anim.current_animation_position - a) > 0.02:
		_anim.seek(a, true)
	_anim_speed = (b - a) / maxf(dur, 0.01)


func _try_hit_target(to_t: Vector3) -> void:
	if target == null or not target.has_method("receive_hit"):
		return
	if to_t.length() > attack_range + 0.5 or _fwd().dot(to_t.normalized()) < 0.35:
		return
	_attack_hit = true
	var info := {"dmg": (34.0 if _heavy else 16.0) * _dir.setting("damage"), "dir": to_t.normalized(), "push": 0.35 if _heavy else 0.22,
		"hitstop": 0.12 if _heavy else 0.08, "strong": _heavy, "heavy": _heavy, "from": self,
		"cc": {"type": "knockback", "dist": 2.5, "dur": 0.5} if _heavy else {}}
	var res: Dictionary = target.receive_hit(info)
	if not res.is_empty() and not res.has("perfect"):
		_hitstop = float(info.hitstop)    # 때린 쪽도 걸린 듯 멈춤


# ---------------------------------------------------------------- 맞기
## info = {dmg, dir, push, hitstop, cc, strong, from, at, parry}. 돌려줌 {dmg, killed} (안 맞으면 {})
func take_hit(info: Dictionary) -> Dictionary:
	if _state == "dead":
		return {}
	var dmg := float(info.dmg)
	hp = maxf(0.0, hp - dmg)
	_hp_show = 4.0
	_hpfill.scale.x = maxf(hp / MAX_HP, 0.001)
	_hitstop = float(info.get("hitstop", 0.06))
	HitFx.flash(_visual, Color(1, 1, 1))
	var dir: Vector3 = info.get("dir", -_fwd())
	# 공격 방향으로 살짝 밀림 (넉백 CC 와 별개)
	global_position += dir * float(info.get("push", 0.2)) * 0.5
	_push = dir * float(info.get("push", 0.2)) / 0.15
	var d: Vector3 = info.get("from").global_position - global_position if info.get("from") else -dir
	if d.length() > 0.05:
		_visual.rotation.y = atan2(-d.x, -d.z)
	if _state in ["windup", "attack", "recover"]:
		_dir.release(self)          # 공격이 끊기면 공격권 반납
	if hp <= 0.0:
		_dir.release(self, false)
		_die(dir)
		return {"dmg": dmg, "killed": true}
	var cc: Dictionary = info.get("cc", {})
	if not cc.is_empty():
		_apply_cc(cc, dir)
	elif _state not in ["cc", "down"]:
		_state = "hit"
		_t = 0.0
		_play("hit", true)
	return {"dmg": dmg}


func _apply_cc(cc: Dictionary, dir: Vector3) -> void:
	var dur := float(cc.get("dur", 0.5))
	_state = "cc"
	_t = 0.0
	match cc.type:
		"knockback":
			_cc = {"type": "knockback", "t": dur, "vel": dir * float(cc.get("dist", 2.0)) / maxf(dur, 0.1), "dist": float(cc.get("dist", 2.0))}
			_play("hit", true)
		"airborne":
			var h := float(cc.get("height", 1.2))
			velocity.y = sqrt(2.0 * GRAVITY * h)
			_cc = {"type": "airborne", "t": dur, "vel": dir * float(cc.get("vel_fwd", 1.2))}
			_play("knockdown", true)
		"slam_bounce":
			var bh := float(cc.get("height", 1.55))
			velocity.y = -18.0
			_cc = {"type": "slam_bounce", "t": dur, "vel": dir * 0.35, "bounce_vel": dir * float(cc.get("vel_fwd", 1.1)), "height": bh, "slam_t": 0.10}
			_play("knockdown", true)
		"stun":
			_cc = {"type": "stun", "t": dur}
			_play("hit", true)
			HitFx.tag(get_parent(), global_position + Vector3.UP * (hurt_height + 0.7), "스턴", Color(1, 0.9, 0.3), dur)
		"pull":
			_cc = {"type": "pull", "t": 0.25, "to": cc.get("to", global_position)}
			_play("hit", true)
		_:
			_state = "hit"


func _die(dir: Vector3) -> void:
	_state = "dead"
	defeated.emit()
	_dead_t = 0.0
	_hpbar.visible = false
	velocity = Vector3(dir.x * 3.0, 3.0, dir.z * 3.0)
	_play("die", true)
	if _anim == null or not _anim.has_animation("die"):
		var tw := create_tween()
		tw.tween_property(_visual, "rotation:x", -PI * 0.5, 0.35)


func _respawn() -> void:
	hp = MAX_HP
	_hpfill.scale.x = 1.0
	global_position = spawn_pos
	velocity = Vector3.ZERO
	collision_layer = 4
	_visual.visible = true
	_visual.rotation.x = 0.0
	_state = "idle"
	_cc = {}
	_attack_n = 0
	_play("idle", true)


## 임시 고블린(도형)일 때 몽둥이 휘두르기·움찔
func _update_placeholder_pose() -> void:
	if _anim != null:
		return
	var club := _visual.get_node_or_null("Club")
	if club == null:
		return
	match _state:
		"windup":
			club.rotation.x = lerpf(-0.6, -2.4, clampf(_t / _windup, 0.0, 1.0))
		"attack":
			club.rotation.x = lerpf(-2.4, 0.9, clampf(_t / float(kinds[_clip].strike), 0.0, 1.0))
		_:
			club.rotation.x = lerpf(club.rotation.x, -0.6, 0.15)
	_visual.rotation.x = -0.25 if _state in ["hit", "cc"] else (0.0 if _state != "dead" else _visual.rotation.x)
