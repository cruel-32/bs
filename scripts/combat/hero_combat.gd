extends Node
## 주인공 전투 (기획서 5장): 평타 4타 · 홀드 링크 · 가드 링크 · 캔슬 · 맞는 판정 · 타격감 · 상태(CC).
## player.gd 의 자식. 입력은 player 가 넘겨주고(press_attack 등), 몸 이동은 body_velocity() 로 돌려준다.
##
## 캔슬: 기술마다 recover(후딜레이 시작) 이후에 좌클릭·홀드 링크·가드를 넣으면 남은 후딜레이를 끊고 바로 다음 동작.
##       그 전에 넣은 입력은 기억해 뒀다가(입력 버퍼) 후딜레이가 시작되는 순간 낸다.
## 홀드 링크: 좌클릭을 누르고 있는 동안 W A S D 는 이동이 아니라 커맨드. 키 그대로 읽음(W 위, S 아래, A 왼쪽, D 오른쪽).
##       방향키 없이 0.6초 누르고 있으면 차지 기술.
## 가드 링크: Space 유지 = 가드(정면 피해 80% 감소), 맞기 직전 0.15초 안에 누름 = 퍼펙트 가드, 따닥 = 점프, 누른 채 방향 = 돌진.

const Moves := preload("res://scripts/combat/moves.gd")
const HitFx := preload("res://scripts/combat/hit_fx.gd")
const Trail := preload("res://scripts/combat/trail.gd")

const BUFFER := 0.35          ## 입력 기억 시간
const CHARGE_TIME := 0.6
const COMBO_RESET := 1.0
const PERFECT_WINDOW := 0.15
const GUARD_TAP := 0.25       ## 가드 따닥 점프 간격 (모바일 0.3)
const GUARD_REDUCE := 0.8
const AIM_ANGLE := deg_to_rad(45.0)
const AIM_RANGE := 6.0
const MARK_TIME := 4.0
const MARK_RANGE := 15.0
const MAX_HP := 300.0
const ATTACK_SPEED := 2.0     ## 공격 동작 배속 (12-16 사용자: 지금의 두 배)
## 홀드 링크 스킬·돌진 켜기. 12-16 사용자 지시로 꺼 둠 (입력 시간·스킬별 선딜/후딜/캔슬 규칙을 다시 정한 뒤 켬)
const SKILLS_ENABLED := false

signal hp_changed(hp: float, max_hp: float)
signal hurt(strong: bool)

var player: CharacterBody3D
var model: Node3D
var hp := MAX_HP
var cooldowns := {}           ## 기술 이름 → 남은 쿨타임
var attack_held := false
var guard_held := false
var hitstop := 0.0            ## > 0 이면 주인공 동작·이동이 멈춤
## 상태 (기획서 5.7): 무적 = 피해 0 이지만 CC 는 걸림 / 저지불가 = CC 안 걸리고 피해는 받음 / 완전무적 = 둘 다 안 받음
var invuln := 0.0             ## 무적 남은 시간
var unstoppable_t := 0.0      ## 저지불가 남은 시간 (기술 자체 저지불가는 moves 의 unstoppable)
var full_invuln := 0.0        ## 완전무적 남은 시간
var mark: Node3D              ## 단일 스킬 표식 대상 (마지막으로 때린 적)
var _mark_t := 0.0
var _mark_icon: Label3D

# 지금 동작
var _act := {}                ## {name, def, t, len, hit: {적: 맞힌 횟수}, next_hit}
var _combo := 0               ## 다음 평타 번호
var _combo_idle := 0.0
var _buffer := {}             ## {kind: attack|skill|guard, slot, t}
var _attack_held_t := 0.0
var _attack_used_cmd := false
var _attack_src := "" ## 이번 누름에서 커맨드를 냈는지 (차지 판정)
var _guard_press_t := -10.0   ## 마지막 가드 누른 시각
var _guard_prev_press := -10.0
var _counter_t := 0.0         ## 퍼펙트 가드 직후 반격 가능 시간
var _stagger := 0.0           ## 피격 경직
var _cc := {}                 ## {type, t} 주인공에게 걸린 CC
var _cc_vel := Vector3.ZERO
var _now := 0.0
var _trails: Array = []       ## 발 궤적 2개 (왼발, 오른발)
var _aura: MeshInstance3D


func _ready() -> void:
	for i in 2:
		var tr: MeshInstance3D = Trail.new()
		add_child(tr)
		_trails.append(tr)
	_mark_icon = Label3D.new()
	_mark_icon.text = "🎀"
	_mark_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark_icon.no_depth_test = true
	_mark_icon.font_size = 40
	_mark_icon.modulate = Color(0.1, 0.1, 0.12)
	_mark_icon.outline_size = 8
	_mark_icon.outline_modulate = Color(1, 1, 1, 0.8)
	_mark_icon.pixel_size = 0.005
	_mark_icon.top_level = true
	_mark_icon.visible = false
	add_child(_mark_icon)


# ================================================================ 상태 질문 (player 가 씀)
func busy() -> bool:
	return not _act.is_empty() or _stagger > 0.0 or not _cc.is_empty()


func frozen() -> bool:
	return hitstop > 0.0


func guarding() -> bool:
	return guard_held and _act.is_empty() and _stagger <= 0.0 and _cc.is_empty() and player.is_on_floor()


## 좌클릭을 누르고 있으면 방향키는 커맨드라 발이 고정됨 (스킬을 꺼 둔 동안은 동작 중에만)
func move_locked() -> bool:
	return (attack_held and SKILLS_ENABLED) or busy()


func is_stunned() -> bool:
	return not _cc.is_empty() and _cc.type in ["stun", "knockback", "airborne"]


func cooldown_ratio(slot: String) -> float:
	var n: String = Moves.SLOTS.get(slot, slot)
	var d: Dictionary = Moves.MOVES[n]
	return clampf(float(cooldowns.get(n, 0.0)) / maxf(float(d.get("cd", 1.0)), 0.01), 0.0, 1.0)


# ================================================================ 입력
## source: "mouse" | "key" | "touch" (누르고 있는지를 매 틱 실제 입력으로 다시 확인해 눌림이 남는 일을 막음)
func press_attack(source := "") -> void:
	_attack_src = source
	attack_held = true
	_attack_held_t = 0.0
	_attack_used_cmd = false
	_request({"kind": "attack"})


func release_attack() -> void:
	attack_held = false


## 방향 커맨드: 키 그대로 W/A/S/D. 좌클릭을 누르고 있으면 홀드 링크, Space 를 누르고 있으면 돌진
func press_dir(slot: String, cam_dir: Vector3) -> void:
	if not SKILLS_ENABLED:
		return
	if attack_held:
		_attack_used_cmd = true
		_request({"kind": "skill", "slot": slot})
	elif guard_held and player.is_on_floor():
		_request({"kind": "dash", "dir": cam_dir})


## 가드 누름. 따닥이면 true (player 가 점프)
func press_guard() -> bool:
	guard_held = true
	_guard_prev_press = _guard_press_t
	_guard_press_t = _now
	if not _act.is_empty():
		_request({"kind": "guard"})
	if _now - _guard_prev_press < GUARD_TAP and _act.is_empty() and _cc.is_empty() and _stagger <= 0.0:
		_guard_press_t = -10.0
		guard_held = false
		return true
	return false


func release_guard() -> void:
	guard_held = false


func _request(b: Dictionary) -> void:
	b.t = _now
	if _cc.size() > 0 or _stagger > 0.0:
		return
	if _act.is_empty():
		_execute(b)
		return
	var def: Dictionary = _act.def
	var u: float = _act.t / _act.len
	if u >= float(def.recover) and _can_cancel(def, b):
		_execute(b)
	else:
		_buffer = b


func _can_cancel(def: Dictionary, b: Dictionary) -> bool:
	if def.get("cancel", true) == false:
		return false
	if b.kind == "guard":
		return def.get("guard_cancel", true)
	return true


func _execute(b: Dictionary) -> void:
	_buffer = {}
	match b.kind:
		"attack":
			if _counter_t > 0.0:
				_counter_t = 0.0
				_start("counter")
			elif player.is_on_floor():
				_start(Moves.COMBO[_combo])
				_combo = (_combo + 1) % Moves.COMBO.size()
		"skill":
			var n: String = Moves.SLOTS.get(b.slot, "")
			if n == "" or float(cooldowns.get(n, 0.0)) > 0.0 or not player.is_on_floor():
				return
			var def: Dictionary = Moves.MOVES[n]
			if def.get("single", false) and not _mark_valid():
				return
			_start(n)
			cooldowns[n] = float(def.cd)
		"dash":
			if float(cooldowns.get("dash", 0.0)) > 0.0:
				return
			var d: Vector3 = b.dir
			if d.length() > 0.1:
				model.rotation.y = atan2(-d.x, -d.z)
			_start("dash", false)
			cooldowns["dash"] = float(Moves.MOVES.dash.cd)
		"guard":
			_end_action()


func _start(name_: String, aim := true) -> void:
	var def: Dictionary = Moves.MOVES[name_]
	if not _act.is_empty():
		_end_action()
	if aim:
		_aim(def)
	var L := float(def.get("len", 0.5))
	var spd := ATTACK_SPEED if def.get("dmg", 0) > 0 else 1.0
	L /= spd
	if def.clip != "" and model.has_method("play_move"):
		var l2: float = model.play_move(def.clip, spd)
		if l2 > 0.0:
			L = l2
	_act = {"name": name_, "def": def, "t": 0.0, "len": L, "hit": {}, "next_hit": {}, "start_pos": player.global_position}
	if def.get("full_invuln", 0.0) > 0.0:
		full_invuln = maxf(full_invuln, float(def.full_invuln))
	if def.get("aura", false):
		_show_aura(true)


func _end_action() -> void:
	if _act.is_empty():
		return
	if _act.def.get("aura", false):
		_show_aura(false)
	if _act.t < _act.len and model.has_method("stop_moves"):
		model.stop_moves()
	_act = {}
	_combo_idle = 0.0


## 겨누기: ① 단일 기술은 표식 대상 ② 방금 맞힌 적 ③ 카메라 정면 45°·6m 안 가장 가까운 적 ④ 그대로
func _aim(def: Dictionary) -> void:
	var target: Node3D = null
	if def.get("single", false) and _mark_valid():
		target = mark
	elif _mark_valid() and _mark_t > MARK_TIME - 1.2 and _flat(mark.global_position - player.global_position).length() < AIM_RANGE:
		target = mark
	else:
		var cam_f: Vector3 = -player.camera.global_basis.z
		cam_f = _flat(cam_f).normalized()
		var best := AIM_RANGE
		for e in get_tree().get_nodes_in_group("enemy"):
			if not e.has_method("alive") or not e.alive():
				continue
			var d := _flat(e.global_position - player.global_position)
			if d.length() < best and d.length() > 0.01 and cam_f.angle_to(d.normalized()) < AIM_ANGLE:
				best = d.length()
				target = e
	if target:
		var d := _flat(target.global_position - player.global_position)
		if d.length() > 0.05:
			model.rotation.y = atan2(-d.x, -d.z)


func _mark_valid() -> bool:
	return mark != null and is_instance_valid(mark) and _mark_t > 0.0 and mark.alive() \
		and player.global_position.distance_to(mark.global_position) < MARK_RANGE


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# ================================================================ 매 물리 틱
func tick(delta: float) -> void:
	_now += delta
	for k in cooldowns.keys():
		cooldowns[k] = maxf(0.0, float(cooldowns[k]) - delta)
	invuln = maxf(0.0, invuln - delta)
	unstoppable_t = maxf(0.0, unstoppable_t - delta)
	full_invuln = maxf(0.0, full_invuln - delta)
	_counter_t = maxf(0.0, _counter_t - delta)
	_mark_t = maxf(0.0, _mark_t - delta)
	_update_mark_icon()
	if hitstop > 0.0:
		hitstop -= delta
		return
	if attack_held and _attack_src == "mouse" and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		attack_held = false
	elif attack_held and _attack_src == "key" and not Input.is_action_pressed(&"attack"):
		attack_held = false
	if attack_held:
		_attack_held_t += delta
		if SKILLS_ENABLED and _attack_held_t >= CHARGE_TIME and not _attack_used_cmd:
			_attack_used_cmd = true
			_request({"kind": "skill", "slot": "C"})
	# CC·경직
	if not _cc.is_empty():
		_cc.t -= delta
		if _cc.t <= 0.0 and (player.is_on_floor() or _cc.type != "airborne"):
			_cc = {}
			if model.has_method("set_down"):
				model.set_down(false)
	_stagger = maxf(0.0, _stagger - delta)
	if _act.is_empty():
		_combo_idle += delta
		if _combo_idle > COMBO_RESET:
			_combo = 0
		if not _buffer.is_empty() and _now - float(_buffer.t) < BUFFER and _cc.is_empty() and _stagger <= 0.0:
			_execute(_buffer)
		return
	var def: Dictionary = _act.def
	_act.t += delta
	var u: float = _act.t / _act.len
	_update_trails(def, u)
	_check_hits(def, u)
	if u >= float(def.recover) and not _buffer.is_empty():
		if _now - float(_buffer.t) < BUFFER + float(def.recover) * float(_act.len) and _can_cancel(def, _buffer):
			_execute(_buffer)
			return
		_buffer = {}
	if _act.t >= _act.len:
		_end_action()


## 동작 중 몸을 옮기는 속도 (dist 구간 / 추적 / 그 밖엔 모션캡처 이동량 / CC 밀림)
func body_velocity() -> Vector3:
	if hitstop > 0.0:
		return Vector3.ZERO
	if not _cc.is_empty():
		return _cc_vel
	if _stagger > 0.0:
		return _cc_vel
	if _act.is_empty():
		return Vector3.ZERO
	var def: Dictionary = _act.def
	var u: float = _act.t / _act.len
	var face := model.rotation.y
	var fwd := Vector3(-sin(face), 0.0, -cos(face))
	if def.has("chase") and _mark_valid():
		var c: Array = def.chase
		if u >= float(c[0]) and u < float(c[1]):
			var d := _flat(mark.global_position - player.global_position)
			var left := d.length() - 0.9
			if left > 0.0:
				model.rotation.y = atan2(-d.x, -d.z)
				var time_left := maxf((float(c[1]) - u) * float(_act.len), 0.05)
				return d.normalized() * minf(left / time_left, 14.0)
		return Vector3.ZERO
	if def.has("dist"):
		var dd: Array = def.dist
		if u >= float(dd[0]) and u < float(dd[1]):
			return fwd * float(dd[2]) / maxf((float(dd[1]) - float(dd[0])) * float(_act.len), 0.05)
		return Vector3.ZERO
	if def.clip != "" and model.has_method("move_info"):
		var info: Dictionary = model.move_info(def.clip)
		if not info.is_empty():
			var tr: Vector2 = info.travel
			return Basis(Vector3.UP, face) * Vector3(tr.x, 0.0, tr.y) / maxf(float(_act.len), 0.05)
	return Vector3.ZERO


# ================================================================ 공격 판정
func _foot_points() -> Array:
	var pts: Array = []
	if model.has_method("bone_world"):
		for k in ["leftToes", "rightToes", "leftFoot", "rightFoot"]:
			var p = model.bone_world(k)
			if p != null:
				pts.append(p)
	return pts


func _update_trails(def: Dictionary, u: float) -> void:
	if not model.has_method("bone_world"):
		return
	var on := _in_active(def, u, 0.08)
	var sides := [["leftToes", "leftLowerLeg"], ["rightToes", "rightLowerLeg"]]
	for i in 2:
		if not on:
			continue
		var tip = model.bone_world(sides[i][0])
		var knee = model.bone_world(sides[i][1])
		if tip != null and knee != null:
			_trails[i].add_point(tip, knee)


func _in_active(def: Dictionary, u: float, pad := 0.0) -> bool:
	for w in def.active:
		if u >= float(w[0]) - pad and u <= float(w[1]) + pad:
			return true
	return false


func _check_hits(def: Dictionary, u: float) -> void:
	if not _in_active(def, u):
		return
	var pos := player.global_position
	var face := model.rotation.y
	var fwd := Vector3(-sin(face), 0.0, -cos(face))
	var hits_max := int(def.get("hits", 1))
	# 판정 점들: 발 + 발 궤적(이펙트) + 기술 이펙트 구/링
	var spheres: Array = []   # [중심, 반지름]
	for p in _foot_points():
		spheres.append([p, 0.28])
	for tr in _trails:
		for p in tr.recent_points():
			spheres.append([p, 0.35])
	if def.has("reach"):
		var r: Dictionary = def.reach
		spheres.append([pos + fwd * float(r.fwd) + Vector3.UP * float(r.up), float(r.r)])
	var ring := float(def.get("ring", 0.0))
	var shock := float(def.get("shock", 0.0))
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.has_method("alive") or not e.alive():
			continue
		var n: int = _act.hit.get(e, 0)
		if n >= hits_max:
			continue
		if n > 0 and _act.t < float(_act.next_hit.get(e, 0.0)):
			continue
		if def.get("single", false) and e != mark:
			continue
		var c: Vector3 = e.global_position
		var h: float = e.get("hurt_height") if e.get("hurt_height") != null else 1.2
		var rad: float = e.get("hurt_radius") if e.get("hurt_radius") != null else 0.45
		var hit := false
		var at := c + Vector3.UP * h * 0.6
		for s in spheres:
			var p: Vector3 = s[0]
			var cy := clampf(p.y, c.y + 0.1, c.y + h)
			var q := Vector3(c.x, cy, c.z)
			if p.distance_to(q) < float(s[1]) + rad:
				hit = true
				at = q.lerp(p, 0.5)
				break
		if not hit and ring > 0.0:
			var d := _flat(c - pos).length()
			if d < ring + rad and absf(c.y - pos.y) < 1.6:
				hit = true
		if not hit and shock > 0.0 and u >= float(def.active[0][0]):
			if _flat(c - pos - fwd).length() < shock + rad and absf(c.y - pos.y) < 0.8:
				hit = true
		if hit:
			_act.hit[e] = n + 1
			_act.next_hit[e] = _act.t + float(def.get("interval", 0.1))
			_deal(e, def, at)
	if shock > 0.0 and not _act.has("shocked") and u >= float(def.active[0][0]):
		_act.shocked = true
		HitFx.ring(player.get_parent(), pos + fwd, float(def.get("ring_fx", 2.5)))
		player.shake(0.25)


func _deal(e: Node3D, def: Dictionary, at: Vector3) -> void:
	var dir := _flat(e.global_position - player.global_position)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(-sin(model.rotation.y), 0.0, -cos(model.rotation.y))
	var cc: Dictionary = def.get("cc", {})
	if cc.get("type", "") == "pull":
		cc = cc.duplicate()
		cc.to = player.global_position
	var info := {"dmg": float(def.dmg) * randf_range(0.92, 1.08), "dir": dir, "push": float(def.get("push", 0.2)),
		"hitstop": float(def.get("hitstop", 0.06)), "cc": cc, "strong": def.get("strong", false), "from": player, "at": at}
	var res: Dictionary = e.take_hit(info)
	if res.is_empty():
		return
	if OS.get_environment("COMBAT_LOG") != "":
		print("[hit] %s t=%.2f/%.2f dmg=%d" % [_act.name, _act.t, _act.len, int(res.get("dmg", 0))])
	hitstop = maxf(hitstop, info.hitstop)
	mark = e
	_mark_t = MARK_TIME
	var scene := player.get_parent()
	HitFx.spark(scene, at, info.strong)
	HitFx.number(scene, at + Vector3.UP * 0.4, int(res.get("dmg", info.dmg)), Color(1, 0.95, 0.75) if not info.strong else Color(1, 0.75, 0.35), info.strong)
	player.shake(0.12 if info.strong else 0.04, info.strong)
	if res.get("killed", false):
		var any_left := false
		for o in get_tree().get_nodes_in_group("enemy"):
			if o != e and o.alive() and o.global_position.distance_to(player.global_position) < 15.0:
				any_left = true
		if not any_left:
			player.slow_motion(0.3, 0.3)


func _update_mark_icon() -> void:
	var ok := _mark_valid()
	_mark_icon.visible = ok
	if ok:
		var h: float = mark.get("hurt_height") if mark.get("hurt_height") != null else 1.2
		_mark_icon.global_position = mark.global_position + Vector3.UP * (h + 0.55)


func _show_aura(on: bool) -> void:
	if on:
		if _aura == null:
			_aura = MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 2.4
			cyl.bottom_radius = 1.4
			cyl.height = 1.6
			cyl.cap_top = false
			cyl.cap_bottom = false
			_aura.mesh = cyl
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.albedo_color = Color(0.08, 0.04, 0.12, 0.45)
			_aura.material_override = mat
			_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			player.add_child(_aura)
			_aura.position.y = 0.8
		_aura.visible = true
	elif _aura:
		_aura.visible = false


func _process(delta: float) -> void:
	if _aura and _aura.visible and hitstop <= 0.0:
		_aura.rotate_y(delta * 14.0)


# ================================================================ 맞기
## 적의 공격. info = {dmg, dir(맞는 쪽으로 미는 방향), push, hitstop, cc, strong, from, heavy(가드 불가)}
## 돌려주는 값: {} = 안 맞음(무적), {"guard": true} 막음, {"perfect": true} 퍼펙트 가드, {"dmg": n} 맞음
func take_hit(info: Dictionary) -> Dictionary:
	if full_invuln > 0.0:
		return {}
	var from: Node3D = info.get("from")
	var to_attacker := _flat(from.global_position - player.global_position).normalized() if from else Vector3.ZERO
	var face := model.rotation.y
	var fwd := Vector3(-sin(face), 0.0, -cos(face))
	var front := from == null or fwd.dot(to_attacker) > 0.0
	var scene := player.get_parent()
	var at := player.global_position + Vector3.UP * 1.1
	# 퍼펙트 가드: 맞기 직전 0.15초 안에 Space
	if front and _now - _guard_press_t <= PERFECT_WINDOW and not info.get("heavy", false) and _cc.is_empty():
		full_invuln = 0.3
		_counter_t = 1.0
		hitstop = 0.1
		player.slow_motion(0.35, 0.2)
		HitFx.spark(scene, at + to_attacker * 0.4, true, Color(0.7, 0.9, 1.0))
		HitFx.tag(scene, from.global_position + Vector3.UP * 1.9 if from else at, "반려", Color(1, 0.2, 0.2))
		if from and from.has_method("take_hit"):
			from.take_hit({"dmg": 0.0, "dir": -to_attacker, "push": 0.3, "hitstop": 0.1, "cc": {"type": "stun", "dur": 1.0},
				"strong": true, "from": player, "at": from.global_position + Vector3.UP, "parry": true})
		return {"perfect": true}
	if guarding() and front and not info.get("heavy", false):
		var d := float(info.dmg) * (1.0 - GUARD_REDUCE)
		_apply_damage(d)
		hitstop = maxf(hitstop, float(info.get("hitstop", 0.06)) * 0.7)
		_cc_vel = -to_attacker * 2.0
		_stagger = 0.12
		HitFx.spark(scene, at + to_attacker * 0.4, false, Color(0.75, 0.85, 1.0))
		HitFx.number(scene, at + Vector3.UP * 0.4, int(d), Color(0.7, 0.8, 1.0))
		player.shake(0.05)
		return {"guard": true, "dmg": d}
	if guard_held and info.get("heavy", false):
		HitFx.tag(scene, at + Vector3.UP * 0.8, "가드 깨짐", Color(1, 0.5, 0.2))
	# 맞음: 하던 동작이 끊김 (저지불가 기술 중이면 CC 만 무시하고 동작은 이어감)
	var unstoppable: bool = unstoppable_t > 0.0 or (not _act.is_empty() and _act.def.get("unstoppable", false))
	# 근성모드(평타 중): 보통 공격엔 안 끊기고 CC·특수 공격(heavy)에만 끊김. 저지불가보다 아래 단계
	if not _act.is_empty() and _act.def.get("grit", false) and info.get("cc", {}).is_empty() and not info.get("heavy", false):
		unstoppable = true
	var d2 := 0.0 if invuln > 0.0 else float(info.dmg)   # 무적: 피해만 0, CC·경직은 그대로
	_apply_damage(d2)
	hitstop = maxf(hitstop, float(info.get("hitstop", 0.08)))
	HitFx.flash(model, Color(1, 0.55, 0.5))
	HitFx.spark(scene, at, info.get("strong", false), Color(1, 0.5, 0.4))
	HitFx.number(scene, at + Vector3.UP * 0.5, int(d2), Color(1, 0.35, 0.3), info.get("strong", false))
	player.shake(0.14 if info.get("strong", false) else 0.07, info.get("strong", false))
	hurt.emit(info.get("strong", false))
	if not unstoppable:
		_end_action()
		_buffer = {}
		var dir: Vector3 = info.get("dir", -to_attacker)
		_cc_vel = dir * float(info.get("push", 0.2)) / 0.15
		_stagger = 0.38
		var cc: Dictionary = info.get("cc", {})
		if not cc.is_empty():
			_apply_cc(cc, dir)
		elif model.has_method("play_move"):
			model.play_move("hurt")
	return {"dmg": d2}


func _apply_cc(cc: Dictionary, dir: Vector3) -> void:
	var dur := float(cc.get("dur", 0.5))
	_cc = {"type": cc.type, "t": dur}
	match cc.type:
		"knockback":
			_cc_vel = dir * float(cc.get("dist", 2.0)) / maxf(dur, 0.1)
			if model.has_method("play_move"):
				model.play_move("hurt_big")
		"airborne":
			player.velocity.y = sqrt(2.0 * 9.8 * float(cc.get("height", 1.2)))
			_cc_vel = dir * 1.0
			if model.has_method("play_move"):
				model.play_move("hurt_big")
		"stun":
			_cc_vel = Vector3.ZERO
			HitFx.tag(player.get_parent(), player.global_position + Vector3.UP * 2.0, "스턴", Color(1, 0.9, 0.3), dur)


func _apply_damage(d: float) -> void:
	hp = maxf(0.0, hp - d)
	if hp <= 0.0:
		hp = MAX_HP     # 테스트 버전: 쓰러지지 않고 HP 를 다시 채움
		HitFx.tag(player.get_parent(), player.global_position + Vector3.UP * 2.0, "HP 회복 (테스트)", Color(0.6, 1, 0.6))
	hp_changed.emit(hp, MAX_HP)
