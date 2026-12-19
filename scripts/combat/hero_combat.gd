extends Node
## 주인공 전투 (docs/design/05_전투.md): 평타 4타 · 홀드 링크 · 가드 링크 · 캔슬 · 맞는 판정 · 타격감 · 상태(CC).
## player.gd 의 자식. 입력은 player 가 넘겨주고(press_attack 등), 몸 이동은 body_velocity() 로 돌려준다.
##
## 캔슬: 기술마다 recover(후딜레이 시작) 이후에 좌클릭·홀드 링크·가드를 넣으면 남은 후딜레이를 끊고 바로 다음 동작.
##       그 전에 넣은 입력은 기억해 뒀다가(입력 버퍼) 후딜레이가 시작되는 순간 낸다.
## 홀드 링크: 공격을 누르고 있는 동안 방향 입력을 넘패드 8방향+중립(5)으로 기록해 커맨드(moves.SKILLS)를 읽음.
##       키 그대로(W=8 위, S=2 아래, A=4 왼쪽, D=6 오른쪽, 같이 누르면 7·9·1·3). 방향 하나만 눌러선 아무 기술도 안 나감.
## 평타: 누를 때 방향을 넣고 있으면(같이 누름·누르고 있음) 그 방향(카메라 기준)으로 돌아서 참.
## 가드 링크: Space 유지 = 가드(정면 피해 80% 감소), 맞기 직전 0.15초 안에 누름 = 퍼펙트 가드, 누른 채 방향 = 돌진.

const Moves := preload("res://scripts/combat/moves.gd")
const HitFx := preload("res://scripts/combat/hit_fx.gd")
const Trail := preload("res://scripts/combat/trail.gd")
var dash_fx := preload("res://scripts/combat/dash_fx.gd").new()
const GuardShield := preload("res://scripts/combat/guard_shield.gd")

const BUFFER := 0.25          ## (12-16 사용자: 다음 타 입력을 넉넉하게 0.12 → 0.25) 선입력: 캔슬 창이 열리기 이만큼 전부터 누른 것은 기억했다가 창이 열리면 냄

const AIM_ANGLE := deg_to_rad(45.0)
const AIM_RANGE := 6.0
const MARK_TIME := 4.0
const MARK_RANGE := 15.0
const MAX_HP := 300.0
## 홀드 링크 스킬 켜기 (12-16 다시 켬, 커맨드 입력). 가드 누른 채 방향 돌진은 아직 꺼 둠
const SKILLS_ENABLED := true

signal hp_changed(hp: float, max_hp: float)
signal hurt(strong: bool)
signal log_line(text: String, color: Color)   ## 화면 왼쪽 전투 기록 창 (combat_hud)

var kills := 0

var player: CharacterBody3D
var model: Node3D
var hp := MAX_HP
var cooldowns := {}           ## 기술 이름 → 남은 쿨타임
var attack_held := false
var guard_held := false
var hitstop := 0.0            ## > 0 이면 주인공 동작·이동이 멈춤
## 상태 (docs/design/05_전투.md): 무적 = 피해 0 이지만 CC 는 걸림 / 저지불가 = CC 안 걸리고 피해는 받음 / 완전무적 = 둘 다 안 받음
var invuln := 0.0             ## 무적 남은 시간
var unstoppable_t := 0.0      ## 저지불가 남은 시간 (기술 자체 저지불가는 moves 의 unstoppable)
var full_invuln := 0.0        ## 완전무적 남은 시간
var mark: Node3D              ## 단일 스킬 표식 대상 (마지막으로 때린 적)
var _mark_t := 0.0
var _mark_icon: Label3D

# 지금 동작
var _act := {}                ## {name, def, t, len, hit: {적: 맞힌 횟수}, next_hit}
var _combo := 0               ## 다음 평타 번호
var _buffer := {}             ## 선입력 {kind: attack|link, skill, t}
var _attack_held_t := 0.0
var _attack_src := ""
var _dir_num := 5             ## 지금 방향 (넘패드 번호, 5 = 중립)
var _cmd_hist: Array = []     ## 공격을 누른 뒤의 방향 기록 [[번호, 시각], ...]
var _guard_press_t := -10.0   ## 마지막 가드 누른 시각
var _guard_prev_press := -10.0
var _guard_t := 0.0           ## 가드 남은 시간 (> 0 이면 가드 중)
var _guard_start := -10.0
var _guard_rec := 0.0         ## 가드가 풀린 뒤 잠깐 못 움직임
var _guard_fx: Node3D        ## 반투명 방패 (guard_shield.gd)
var _counter_t := 0.0         ## 퍼펙트 가드 직후 반격 가능 시간
var _stagger := 0.0           ## 피격 경직
var _cc := {}                 ## {type, t} 주인공에게 걸린 CC
var _cc_vel := Vector3.ZERO
var tenacity := 0.0            ## 강인함 (0~TENACITY_MAX): 넉백 거리·에어본 높이를 이만큼 줄임. 나중에 능력치·장비가 올림
const TENACITY_MAX := 0.4
var _hurt_anim := false        ## 피격·CC 모션이 재생 중 (CC·경직이 풀리면 바로 지우고 보통 자세로)
var _now := 0.0
var _trails: Array = []       ## 발 궤적 2개 (왼발, 오른발)
var _land_rec := 0.0         ## 점프 공격 뒤 착지 경직
var _air_used := false        ## 이번 점프에서 점프 공격을 썼는지 (한 번만)
var _cmd_open := 0.0          ## 모바일: 공격 버튼을 뗀 뒤에도 커맨드를 이어 받는 끝 시각 (뗌 = 중립)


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
## 동작(선딜·판정·후딜) 중이거나 경직·CC 중이면 true → 이동·다른 행동 불가
func busy() -> bool:
	return (not _act.is_empty() and not _act.get("done", false)) or _stagger > 0.0 or not _cc.is_empty() or _guard_t > 0.0 \
		or not _dash.is_empty()


func frozen() -> bool:
	return hitstop > 0.0


## 가드 이펙트가 떠 있는 동안만 가드
func guarding() -> bool:
	return _guard_t > 0.0


func move_locked() -> bool:
	return busy() or _guard_rec > 0.0 or _land_rec > 0.0


## 가드(와 가드 뒤 경직)만 하고 있는 중: 몸은 멈추지 않고 들어올 때 속도로 미끄러짐 (player 가 관성 처리)
func guard_slide() -> bool:
	return (_guard_t > 0.0 or _guard_rec > 0.0) and (_act.is_empty() or _act.get("done", false)) \
		and _cc.is_empty() and _stagger <= 0.0 and hitstop <= 0.0


func in_air_move() -> bool:
	return not _act.is_empty() and _act.def.get("air", false) and not _act.get("done", false)


## 점프 공격 중 떨어지는 빠르기 배율 (판정 동안 공중에 잠깐 머묾)
func gravity_scale() -> float:
	if not _act.is_empty() and _act.def.get("air", false) and not _act.get("done", false) and _act.t < float(_act.rec_at):
		return 0.35 if player.velocity.y <= 0.0 else 2.5    # 오르던 중이면 빨리 멈추고, 그다음 천천히 내려옴
	return 1.0


func is_stunned() -> bool:
	return not _cc.is_empty() and _cc.type in ["stun", "knockback", "airborne"]


func cooldown_ratio(n: String) -> float:
	var d: Dictionary = Moves.MOVES[n]
	return clampf(float(cooldowns.get(n, 0.0)) / maxf(float(d.get("cd", 1.0)), 0.01), 0.0, 1.0)


# ================================================================ 입력
## source: "mouse" | "key" | "touch" (누르고 있는지를 매 틱 실제 입력으로 다시 확인해 눌림이 남는 일을 막음)
func press_attack(source := "") -> void:
	_attack_src = source
	attack_held = true
	_attack_held_t = 0.0
	# 다시 누름은 언제나 다음 타 (12-16 사용자 규칙: 떼고 다시 누르면 2타, 그때 방향을 넣고 있으면 그쪽으로 틀어서).
	# 모바일은 손을 뗀 것도 중립이라, 뗀 뒤 곧 다시 누르면 커맨드 기록은 이어 감 (예전엔 이때 공격을 버려 2타가 먹통이었음)
	_dir_num = _numpad(player.command_vec())
	if source == "touch" and _now < _cmd_open:
		_cmd_hist.append([_dir_num, _now])
	else:
		_cmd_hist = [[_dir_num, _now]]      # 누를 때 넣고 있던 방향도 커맨드 첫 입력으로 침
	_cmd_open = 0.0
	_input_attack()


func release_attack() -> void:
	attack_held = false
	if _attack_src == "touch":
		_cmd_open = _now + Moves.CMD_TIME     # 모바일: 손가락을 떼도 중립(5)으로 치고 커맨드를 이어 받음


## 화면 기준 방향 벡터(x 오른쪽, y 아래=뒤) → 넘패드 번호. 짧으면 5(중립)
static func _numpad(v: Vector2) -> int:
	if v.length() < 0.35:
		return 5
	var a := fposmod(atan2(-v.y, v.x), TAU)      # 0 = 오른쪽, 반시계
	var k := int(round(a / (PI / 4.0))) % 8
	return [6, 9, 8, 7, 4, 1, 2, 3][k]


## 공격 누른 뒤 방향을 하나라도 넣었는지 (CMD_TIME 안)
func _cmd_pending() -> bool:
	for e in _cmd_hist:
		if int(e[0]) != 5 and _now - float(e[1]) <= Moves.CMD_TIME:
			return true
	return false


## 방향이 바뀔 때마다 기록하고 커맨드가 완성되면 홀드 링크 기술을 냄
func _read_command() -> void:
	var num := _numpad(player.command_vec())
	if num == _dir_num:
		return
	_dir_num = num
	if not (attack_held or _now < _cmd_open) or not SKILLS_ENABLED:
		return
	_cmd_hist.append([num, _now])
	if _cmd_hist.size() > 8:
		_cmd_hist.pop_front()
	for sk in Moves.SKILLS:
		var cmd: String = sk.cmd
		var n := cmd.length()
		if _cmd_hist.size() < n:
			continue
		var tail := _cmd_hist.slice(_cmd_hist.size() - n)
		var ok := _now - float(tail[0][1]) <= Moves.CMD_TIME
		for i in n:
			if ok and str(tail[i][0]) != cmd[i]:
				ok = false
		if ok:
			if OS.get_environment("COMBAT_LOG") != "":
				print("[cmd] %s -> %s at %.2f" % [cmd, sk.skill, _now])
			_cmd_hist = [[num, _now]]
			_input_link(sk.skill)
			return


## 가드 누름. 누르고 있어도 가드는 GUARD.active 초 뒤 강제로 풀림.
func press_guard() -> bool:
	guard_held = true
	_guard_prev_press = _guard_press_t
	_guard_press_t = _now
	_input_guard()
	return false


func release_guard() -> void:
	guard_held = false


func _can_act() -> bool:
	return _cc.is_empty() and _stagger <= 0.0


## 캔슬 창이 지금 열려 있는지 (kind = attack | link | guard). 후딜레이 시작 기준 시간으로 봄
func _window_open(kind: String) -> bool:
	if _act.is_empty():
		return false
	var def: Dictionary = _act.def
	var ch: Dictionary = def.get("chain", {})
	if not ch.has(kind):
		return false
	if def.get("confirm", false) and _act.hit.is_empty():
		return false     # 헛치면 캔슬 불가
	var w: Array = ch[kind]
	var r: float = _act.t - _act.rec_at
	return r >= float(w[0]) and r <= float(w[1])


## 창이 곧 열리는지 (선입력 받아 줄 만큼 가까움)
func _window_soon(kind: String) -> bool:
	if _act.is_empty() or _act.get("done", false):
		return false
	var ch: Dictionary = _act.def.get("chain", {})
	if not ch.has(kind):
		return false
	var r: float = _act.t - _act.rec_at
	return r < float(ch[kind][0]) and r >= float(ch[kind][0]) - BUFFER


func _input_attack() -> void:
	if OS.get_environment("COMBAT_LOG") != "":
		print("[press] at %.2f act=%s t=%.2f rec=%.2f stag=%.2f cc=%s" % [_now, _act.get("name", "-"), _act.get("t", 0.0), _act.get("rec_at", 0.0), _stagger, str(_cc)])
	if not _can_act():
		return
	if _guard_t > 0.0 and _counter_t <= 0.0:
		# 가드 중에도 걸을 수 있으니 평타도 나가야 함: 가드를 풀고 1타 (12-16 사용자 "이동이 되는데 평타가 안 나가면 안 됨")
		_end_guard(false)
		_start_attack(0)
		return
	if _act.is_empty():
		_start_attack(0)
	elif _window_open("attack"):
		_start_attack(_combo)
	elif _window_soon("attack"):
		_buffer = {"kind": "attack", "t": _now}
	elif _act.get("done", false):
		_start_attack(0)         # 입력 가능 시간이 지난 뒤 = 다시 1타
	# 그 밖(선딜·판정·창 밖 후딜) 은 무시


func _start_attack(i: int) -> void:
	if _counter_t > 0.0:
		_counter_t = 0.0
		_end_guard(false)
		_start("counter")
		_combo = 0
		return
	if not player.grounded_for_attack():
		return
	# 방향을 넣고 있으면 그쪽으로 돌아서 참 (자동 겨누기보다 우선)
	var v: Vector2 = player.command_vec()
	if v.length() >= 0.35:
		var w: Vector3 = player.cam_dir(v)
		model.rotation.y = atan2(-w.x, -w.z)
		_start(Moves.COMBO[i], false)
	else:
		_start(Moves.COMBO[i])
	_combo = i + 1 if i + 1 < Moves.COMBO.size() else Moves.COMBO.size()   # 4타 뒤엔 공격 창 없음 → 다시 1타


func _input_link(n: String) -> void:
	if not _can_act():
		return
	if not Moves.MOVES.has(n) or float(cooldowns.get(n, 0.0)) > 0.0:
		return
	var def: Dictionary = Moves.MOVES[n]
	if _guard_t > 0.0:
		_end_guard(false)
		_fire_skill(n)
		return
	if _act.is_empty() or _act.get("done", false):
		return       # 홀드 링크는 공격·가드 뒤에 이어 넣는 입력
	if _act.def.get("air", false) != def.get("air", false):
		return       # 점프 공격에선 공중 홀드 링크 기술만 (아직 없음), 땅 기술은 땅에서만
	var allowed: Array = _act.def.get("chain", {}).get("cancel_into", [])
	if not allowed.is_empty() and n not in allowed:
		return
	if _window_open("link"):
		_fire_skill(n)
	elif def.get("link_type", "queued") == "instant" and _act.t < _act.def.startup and not _act.def.get("confirm", false):
		_fire_skill(n)        # 앞 공격 판정이 나오기 전에 끊고 바로
	elif _act.t < _act.rec_at + float(_act.def.get("chain", {}).get("link", [0.0, -1.0])[0]):
		_buffer = {"kind": "link", "skill": n, "t": _now}   # 선입력: link 창이 열리면 나감


## HUD에서 직접 발동할 때는 현재 바라보는 방향을 유지한다.
func press_skill(n: String) -> void:
	if not SKILLS_ENABLED or move_locked() or frozen():
		return
	if float(cooldowns.get(n, 0.0)) > 0:
		return
	for sk in Moves.SKILLS:
		if sk.skill == n:
			_fire_skill(n, false)
			return


func _fire_skill(n: String, aim := true) -> void:
	if player.grounded_for_attack() == bool(Moves.MOVES[n].get("air", false)):
		return
	_start(n, aim)
	if not aim and _act.def.has("chase"):
		# 현재 동작의 복사본만 수정한다. 표식과 커맨드 기술은 그대로 둔다.
		_act.def.erase("chase")
		_act.def.dist = [0.0, 0.45, 3.0]
		_act.def.erase("single")
		_act.def.forward_only = true
	cooldowns[n] = float(Moves.MOVES[n].get("cd", 0.0))
	_combo = 0


## ================================================================ 대시 (기획서 docs/design/09_조작.md 9.4, 12-18)
## Shift·모바일 대시 버튼. 무적 없음. 첫 대시가 끝나기 전(+DASH_CHAIN)에 한 번 더 = 두 번째 대시. 쿨타임은 첫 대시 시작부터 한 번.
## 방향: 평소 방향키 있음 = 그쪽으로 가며 그쪽을 봄 / 없음 = 보던 방향 그대로 뒤로.
##       공격 중 캔슬 = 공격하던 상대를 계속 보며 방향키 쪽(없으면 뒤)으로. 두 번째 대시 = 방향키 쪽으로 가며 그쪽을 봄
## 쿨타임 공식(기획서): 쿨타임 ≥ 2 × 거리 ÷ (달리기 속도 × 0.7) → 대시만으로 달리기보다 빠르지 않게
const DASH_DIST := 2.5
const DASH_TIME := 0.25
const DASH_CD := 2.0
const DASH_CHAIN := 0.15   ## 첫 대시가 끝난 뒤에도 이만큼은 두 번째 대시를 받아 줌
var _dash := {}            ## 대시 중: {t, dir 월드 방향, look 계속 바라볼 적}
var _dash_count := 0       ## 이번 쿨타임 동안 쓴 대시 수 (최대 2)
var _dash_end_t := -10.0
var _dash_queue := {}      ## 첫 대시 중에 누른 두 번째 대시 (끝나면 바로 나감)


func dashing() -> bool:
	return not _dash.is_empty()


## 지금 대시를 누르면 나가는지 (첫 대시 또는 이어 쓰는 두 번째 대시)
func dash_ready() -> bool:
	if _dash_count == 1 and (not _dash.is_empty() or _now - _dash_end_t <= DASH_CHAIN):
		return true
	return float(cooldowns.get("dash", 0.0)) <= 0.0 and _dash_count < 2


## v = 지금 넣고 있는 방향 (player.command_vec, 화면 기준)
func press_dash(v: Vector2) -> void:
	if not _can_act() or hitstop > 0.0:
		return
	var second := _dash_count == 1 and (not _dash.is_empty() or _now - _dash_end_t <= DASH_CHAIN)
	if second:
		if not _dash.is_empty():
			_dash_queue = {"v": v}
		else:
			_begin_dash(v, true)
		return
	if float(cooldowns.get("dash", 0.0)) > 0.0 or _dash_count >= 2:
		return
	_begin_dash(v, false)


func _begin_dash(v: Vector2, second: bool) -> void:
	var attacking: bool = not _act.is_empty() and not _act.get("done", false)
	var look: Node3D = _last_target() if attacking else null
	_end_guard(false)
	_end_action()
	_buffer = {}
	_combo = 0
	var face := model.rotation.y
	var fwd := Vector3(-sin(face), 0.0, -cos(face))
	var has_dir := v.length() >= 0.3
	var dir: Vector3 = player.cam_dir(v) if has_dir else -fwd
	if has_dir and (second or not attacking):
		model.rotation.y = atan2(-dir.x, -dir.z)
		look = null
	_dash = {"t": 0.0, "dir": dir, "look": look}
	_dash_count += 1
	if not second:
		cooldowns["dash"] = DASH_CD
	if model.has_method("dodge"):
		var l: Vector3 = Basis(Vector3.UP, model.rotation.y).inverse() * dir
		model.dodge(Vector2(l.x, -l.z))
	dash_fx.play(player, dir, DASH_TIME)
	if OS.get_environment("COMBAT_LOG") != "":
		print("[dash] %s at %.2f dir=%s look=%s" % ["2nd" if second else "1st", _now, str(dir), str(look != null)])


## 공격하던 상대: 이번 동작에 맞은 적 → 표식 → 없음
func _last_target() -> Node3D:
	if not _act.is_empty():
		for e in _act.get("hit", {}).keys():
			if is_instance_valid(e) and e is Node3D:
				return e
	if _mark_valid():
		return mark
	return null


func _tick_dash(delta: float) -> void:
	if not _dash.is_empty():
		if not _can_act():
			_cancel_dash()
		else:
			_dash.t += delta
			var look = _dash.look
			if look != null and is_instance_valid(look):
				var d := _flat(look.global_position - player.global_position)
				if d.length() > 0.2:
					model.rotation.y = atan2(-d.x, -d.z)
			if _dash.t > DASH_TIME + 0.000001:
				# 끝나면 대시 속도(10m/s)를 걷기 속도 아래로 끊음 (안 그러면 미끄러져 거리가 1m 가까이 늘어남)
				var v: Vector3 = _dash.dir * minf(1.2, player.walk_speed)
				player.velocity.x = v.x
				player.velocity.z = v.z
				dash_fx.stop(player,_dash.dir if _dash_queue.is_empty() else Vector3.ZERO)
				_dash = {}
				_dash_end_t = _now
				if not _dash_queue.is_empty():
					var q: Dictionary = _dash_queue
					_dash_queue = {}
					_begin_dash(q.v, true)
					# 이 틱의 이동 속도는 이미 두 번째 대시 방향이다.
					_dash.t = delta
	if _dash_count > 0 and _dash.is_empty() and float(cooldowns.get("dash", 0.0)) <= 0.0:
		_dash_count = 0


func _cancel_dash():
	if not _dash.is_empty():
		dash_fx.stop(player)
		_dash = {}
		if model.has_method("stop_action"):
			for clip in ["dodge_front","dodge_back","dodge_left","dodge_right"]:
				model.stop_action(clip)
	_dash_queue = {}


func _input_guard() -> void:
	if not _can_act() or _guard_rec > 0.0 or _guard_t > 0.0 or not player.grounded_for_attack():
		return
	if not _act.is_empty() and not _act.get("done", false):
		if not _window_open("guard"):
			return
	_end_action()
	# 가드의 걷기 관성은 유지하되 대시 속도를 그대로 넘기지 않는다.
	if not _dash.is_empty():
		var carry := Vector2(player.velocity.x,player.velocity.z).limit_length(1.2)
		player.velocity.x = carry.x
		player.velocity.z = carry.y
	_cancel_dash()
	_guard_t = float(Moves.GUARD.active)
	_guard_start = _now
	_show_guard_fx()


func _end_guard(with_recovery := true) -> void:
	if _guard_t <= 0.0:
		return
	_guard_t = 0.0
	if with_recovery:
		_guard_rec = float(Moves.GUARD.recovery)
	if _guard_fx:
		_guard_fx.hide_shield()


func _start(name_: String, aim := true) -> void:
	var def: Dictionary = _scaled(Moves.MOVES[name_])
	_cancel_dash()
	if not _act.is_empty():
		_end_action()
	_buffer = {}
	if aim:
		_aim(def)
	var s := float(def.get("startup", 0.0))
	var a := float(def.get("active", 0.1))
	var r := float(def.get("recovery", 0.3))
	var total := s + a + r
	# 캔슬 창은 _scaled 가 후딜레이 끝으로 잘라 두어 linger = total (끝난 뒤 걷다가 다음 타가 나가는 일 없음)
	var linger := 0.0
	for w in def.get("chain", {}).values():
		if w is Array and w.size() == 2 and (w[0] is float or w[0] is int):
			linger = maxf(linger, s + a + float(w[1]))
	if def.clip != "" and model.has_method("play_move"):
		var ah: Array = def.get("anim_hit", [0.3, 0.6])
		var c0 := float(def.get("clip_from", 0.0))
		var c1 := float(def.get("clip_to", 1.0))
		var timing := [[0.0, c0], [s, float(ah[0])], [s + a, float(ah[1])]]
		if name_ == "kick_4":
			# 긴 후딜의 앞부분에 착지하고 남은 시간에 자세를 회복한다.
			timing.append([s + a + r * 0.32, 0.76])
		timing.append([total, c1])
		model.play_move(def.clip, 1.0, timing, not def.get("air", false), name_ if def.has("foot") else "")
	if OS.get_environment("COMBAT_LOG") != "":
		print("[start] %s at %.2f" % [name_, _now])
	_act = {"name": name_, "def": def, "t": 0.0, "len": total, "rec_at": s + a, "linger": maxf(linger, total),
		"active": [[s / total, (s + a) / total]], "hit": {}, "next_hit": {}}
	if def.get("full_invuln", 0.0) > 0.0:
		full_invuln = maxf(full_invuln, float(def.full_invuln))


## 공격 속도(Moves.SPEED)만큼 시간 값을 늘린 복사본. 비율 값(anim_hit·dist·chase)은 그대로
static func _scaled(src: Dictionary) -> Dictionary:
	var k := 1.0 / Moves.SPEED
	var d := src.duplicate(true)
	for key in ["startup", "active", "recovery", "interval"]:
		if d.has(key):
			d[key] = float(d[key]) * k
	if d.has("chain"):
		for key in d.chain.keys():
			var w = d.chain[key]
			if w is Array and w.size() == 2 and (w[0] is float or w[0] is int):
				# 캔슬 창은 후딜레이 끝에서 닫힘 (12-16 사용자: 다음 타 입력 시간 끝 = 후딜 끝)
				var rec := float(d.get("recovery", 0.0))
				d.chain[key] = [minf(float(w[0]) * k, rec), minf(float(w[1]) * k, rec)]
	return d


func _end_action() -> void:
	if _act.is_empty():
		return
	if _act.t < _act.len and model.has_method("stop_moves"):
		# 끊긴 모션 안에서 몸이 옮겨 가 있던 만큼 실제 몸을 옮김 (안 그러면 제자리로 튀어 순간이동처럼 보임)
		var off: Vector3 = model.stop_moves()
		if off.length() > 0.01:
			player.move_and_collide(off)
	_act = {}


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
func physics_pose() -> bool:
	return not _act.is_empty() and not _act.get("done", false) and _act.def.has("foot") and model.has_method("play_move")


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
	_read_command()       # 히트스톱 중에도 방향 기록은 계속 (짧은 중립을 놓치지 않게)
	if hitstop > 0.0:
		hitstop -= delta
		return
	_tick_dash(delta)
	if attack_held and _attack_src == "mouse" and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		attack_held = false
	elif attack_held and _attack_src == "key" and not Input.is_action_pressed(&"attack"):
		attack_held = false
	if attack_held:
		_attack_held_t += delta
	# 가드: 정해진 시간이 지나면 강제로 풀림
	if _guard_t > 0.0:
		_guard_t -= delta
		_update_guard_fx()
		if _guard_t <= 0.0:
			_guard_t = 0.0001
			_end_guard(true)
	_guard_rec = maxf(0.0, _guard_rec - delta)
	_land_rec = maxf(0.0, _land_rec - delta)
	if player.is_on_floor():
		if not _act.is_empty() and _act.def.get("air", false) and _act.t > 0.05:
			# 점프 공격 중 착지: 동작을 끝내고 짧은 착지 경직
			_end_action()
			_land_rec = float(Moves.MOVES.air_kick.get("land", 0.1)) / Moves.SPEED
		_air_used = false
	# CC·경직
	if not _cc.is_empty():
		_cc.t -= delta
		if _cc.t <= 0.0 and (player.is_on_floor() or _cc.type != "airborne"):
			_cc = {}
	_stagger = maxf(0.0, _stagger - delta)
	# 사용자 규칙(12-17): CC·경직이 풀리는 순간 피격 모션도 끝 → 움직일 수 있을 때 쓰러지는 자세로 미끄러지지 않음
	if _hurt_anim and _cc.is_empty() and _stagger <= 0.0:
		_hurt_anim = false
		_stop_hurt_anim()
	if _act.is_empty():
		return
	var def: Dictionary = _act.def
	_act.t += delta
	var u: float = _act.t / _act.len
	if not _act.get("done", false):
		# 평타는 렌더 프레임과 무관하게 판정 직전 같은 물리 시각의 포즈를 적용한다.
		if physics_pose():
			model.animate(0.0, 0.0, player.is_on_floor(), player.velocity.y, delta)
		_update_trails(u)
		_check_hits(def, u)
	# 선입력: 창이 열리는 순간 냄
	if not _buffer.is_empty():
		if _now - float(_buffer.t) > BUFFER + 0.5:
			_buffer = {}
		elif _buffer.kind == "attack" and _window_open("attack"):
			_buffer = {}
			_start_attack(_combo)
			return
		elif _buffer.kind == "link" and _window_open("link"):
			var n: String = _buffer.skill
			_buffer = {}
			if attack_held or true:
				_fire_skill(n)
			return
	if _act.t >= _act.len and not _act.get("done", false):
		_act.done = true          # 후딜레이 끝: 움직일 수 있음 (캔슬 창은 linger 까지 남음)
	if _act.t >= float(_act.linger):
		_act = {}
		_combo = 0


## 동작 중 몸을 옮기는 속도 (dist 구간 / 추적 / 그 밖엔 모션캡처 이동량 / CC 밀림)
func body_velocity() -> Vector3:
	if hitstop > 0.0:
		return Vector3.ZERO
	if not _dash.is_empty():
		return _dash.dir * (DASH_DIST / DASH_TIME)
	if not _cc.is_empty():
		return _cc_vel
	if _stagger > 0.0:
		return _cc_vel
	if _act.is_empty() or _act.get("done", false):
		return Vector3.ZERO
	var def: Dictionary = _act.def
	var u: float = _act.t / _act.len
	var face := model.rotation.y
	var fwd := Vector3(-sin(face), 0.0, -cos(face))
	# 전진성: 선딜~판정 동안 앞으로 advance m 더 나아감 (앞에 적이 바짝 붙어 있으면 멈춤)
	var adv := Vector3.ZERO
	if def.has("advance") and _act.t < float(_act.rec_at) and not _enemy_close(fwd, 0.75):
		adv = fwd * float(def.advance) / maxf(float(_act.rec_at), 0.05)
	if def.get("air", false):
		var v := _flat(player.velocity)
		if adv == Vector3.ZERO:
			return v
		return fwd * maxf(v.dot(fwd), 0.0) * 0.5 + adv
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
		var info: Dictionary = model.move_info(def.get("travel_clip", def.clip))
		if not info.is_empty():
			var tr: Vector2 = info.travel
			return Basis(Vector3.UP, face) * Vector3(tr.x, 0.0, tr.y) / maxf(float(_act.len), 0.05) + adv
	return adv


func _enemy_close(fwd: Vector3, dist: float) -> bool:
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.has_method("alive") or not e.alive():
			continue
		var d := _flat(e.global_position - player.global_position)
		if d.length() < dist and fwd.dot(d) > 0.0:
			return true
	return false


# ================================================================ 공격 판정
func _foot_points(side := "") -> Array:
	var pts: Array = []
	if model.has_method("bone_world"):
		for k in ["leftToes", "rightToes", "leftFoot", "rightFoot"]:
			if not k.begins_with(side):
				continue
			var p = model.bone_world(k)
			if p != null:
				pts.append(p)
	return pts


func _update_trails(u: float) -> void:
	var def: Dictionary = _act.def
	if def.has("stages"):
		var stages: Array = def.stages
		for idx in stages.size():
			var st: Dictionary = stages[idx]
			if st.has("arc"):
				var sw: Array = st.u
				_update_arc_trail_window(def, st.arc, float(sw[0]), float(sw[1]), "arc_p_%d" % idx, u)
		return
	if def.has("arc"):
		var w0: Array = _act.active[0]
		_update_arc_trail_window(def, def.arc, maxf(0.0, float(w0[0]) - 0.05), minf(1.0, float(w0[1]) + 0.06), "arc_p", u)
		return
	if not model.has_method("bone_world"):
		return
	var on := _in_active(u, 0.08)
	var sides := [["leftToes", "leftLowerLeg"], ["rightToes", "rightLowerLeg"]]
	for i in 2:
		if not on or not sides[i][0].begins_with(def.get("foot", "")):
			continue
		var tip = model.bone_world(sides[i][0])
		var knee = model.bone_world(sides[i][1])
		if tip != null and knee != null:
			_trails[i].add_point(tip, knee)


func _update_arc_trail_window(def: Dictionary, arc: Dictionary, u0: float, u1: float, state_key: String, u: float) -> void:
	if _trails.is_empty():
		return
	if u < u0 or u > u1 + 0.04:
		return
	var raw_p := clampf((u - u0) / maxf(u1 - u0, 0.01), 0.0, 1.0)
	var cur_p := 1.0 - pow(1.0 - raw_p, 1.8)
	var tr: MeshInstance3D = _trails[0 if def.get("foot", "left") == "left" else 1]
	var prev_p: float = float(_act.get(state_key, -1.0))
	if prev_p < 0.0:
		tr.new_stroke()
		prev_p = 0.0
	if cur_p <= prev_p:
		return
	var face := model.rotation.y
	var fwd := Vector3(-sin(face), 0.0, -cos(face))
	var right := Vector3(cos(face), 0.0, -sin(face))
	var center := player.global_position + fwd * float(arc.get("fwd", 0.0)) + Vector3.UP * float(arc.get("up", 1.05))
	var r_out := float(arc.get("r", 1.45))
	var r_fwd := float(arc.get("r_fwd", r_out))
	var r_side := float(arc.get("r_side", r_out))
	var w := float(arc.get("w", 0.65))
	var r_fwd_in := maxf(0.15, r_fwd - w)
	var r_side_in := maxf(0.15, r_side - w)
	var a0 := deg_to_rad(float(arc.get("a0", 78.0)))
	var a1 := deg_to_rad(float(arc.get("a1", -78.0)))
	var is_vert := String(arc.get("plane", "horizontal")) == "vertical"
	var tilt := deg_to_rad(float(arc.get("tilt", 0.0)))
	var right_t := right * cos(tilt) - Vector3.UP * sin(tilt)
	var steps := maxi(1, ceili((cur_p - prev_p) / 0.04))
	var start_i := 0 if not _act.has(state_key) else 1
	for i in range(start_i, steps + 1):
		var t := lerpf(prev_p, cur_p, float(i) / float(steps))
		var ang := lerpf(a0, a1, t)
		var ca := cos(ang)
		var sa := sin(ang)
		var p_out: Vector3
		var p_in: Vector3
		if is_vert:
			p_out = center + fwd * (ca * r_fwd) + Vector3.UP * (sa * r_side)
			p_in = center + fwd * (ca * r_fwd_in) + Vector3.UP * (sa * r_side_in)
		else:
			p_out = center + fwd * (ca * r_fwd) + right_t * (sa * r_side)
			p_in = center + fwd * (ca * r_fwd_in) + right_t * (sa * r_side_in)
		tr.add_exact(p_out, p_in)
	_act[state_key] = cur_p


func _in_active(u: float, pad := 0.0) -> bool:
	for w in _act.active:
		if u >= float(w[0]) - pad and u <= float(w[1]) + pad:
			return true
	return false


func _check_hits(def: Dictionary, u: float) -> void:
	if def.has("stages"):
		_check_stage_hits(def, u)
		return
	if not _in_active(u):
		return
	var pos := player.global_position
	var face := model.rotation.y
	var fwd := Vector3(-sin(face), 0.0, -cos(face))
	var hits_max := int(def.get("hits", 1))
	# 판정 점들: 발 + 발 궤적(이펙트) + 기술 이펙트 구/링
	var spheres: Array = []   # [중심, 반지름]
	var points := _foot_points(def.get("foot", ""))
	var foot_r := float(def.get("foot_r", 0.28))   # 발 판정 구 반지름 (기술마다 넓힐 수 있음)
	for p in points:
		spheres.append([p, foot_r])
	if def.has("foot"):
		# 이 타의 유효 프레임 사이만 보간한다. 이전 타 잔상과 지지발은 제외.
		var prev: Array = _act.get("prev_foot", [])
		if prev.size() == points.size():
			for i in points.size():
				var start: Vector3 = prev[i]
				var steps := ceili(start.distance_to(points[i]) / 0.12)
				for j in range(1, steps):
					spheres.append([start.lerp(points[i], float(j) / steps), foot_r])
		_act.prev_foot = points
		if points.is_empty(): # 본이 없는 임시 모델
			spheres.append([pos + fwd * 0.85 + Vector3.UP * 1.35, 0.28])
	else:
		for tr in _trails:
			for p in tr.recent_points():
				spheres.append([p, 0.35])
	if def.has("reach"):
		var r: Dictionary = def.reach
		var rc := pos + fwd * float(r.fwd) + Vector3.UP * float(r.up)
		var rr := float(r.r)
		spheres.append([rc, rr])
		var wide := float(r.get("wide", 0.0))
		if wide > 0.0:
			var right := Vector3(cos(face), 0.0, -sin(face))
			spheres.append([rc - right * wide, rr])
			spheres.append([rc + right * wide, rr])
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
		if def.get("forward_only", false) and not _act.hit.is_empty():
			break
		if def.get("single", false) and _mark_valid() and e != mark:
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
		if not hit and shock > 0.0 and u >= float(_act.active[0][0]):
			if _flat(c - pos - fwd).length() < shock + rad and absf(c.y - pos.y) < 0.8:
				hit = true
		if hit:
			_act.hit[e] = n + 1
			_act.next_hit[e] = _act.t + float(def.get("interval", 0.1))
			_deal(e, def, at)

	if shock > 0.0 and not _act.has("shocked") and u >= float(_act.active[0][0]):
		_act.shocked = true
		HitFx.ring(player.get_parent(), pos + fwd, float(def.get("ring_fx", 2.5)))
		player.shake(0.25)


func _check_stage_hits(def: Dictionary, u: float) -> void:
	var pos := player.global_position
	var face := model.rotation.y
	var fwd := Vector3(-sin(face), 0.0, -cos(face))
	var right := Vector3(cos(face), 0.0, -sin(face))
	var stages: Array = def.stages
	for idx in stages.size():
		var st: Dictionary = stages[idx]
		var sw: Array = st.u
		if u < float(sw[0]) or u > float(sw[1]):
			continue
		var hit_key := "stage_hit_%d" % idx
		if not _act.has(hit_key):
			_act[hit_key] = {}
		var hit_map: Dictionary = _act[hit_key]
		var spheres: Array = []
		var points := _foot_points(def.get("foot", ""))
		var foot_r := float(st.get("foot_r", def.get("foot_r", 0.35)))
		for p in points:
			spheres.append([p, foot_r])
		if st.has("reach"):
			var r: Dictionary = st.reach
			var rc := pos + fwd * float(r.fwd) + Vector3.UP * float(r.up)
			var rr := float(r.r)
			spheres.append([rc, rr])
			var wide := float(r.get("wide", 0.0))
			if wide > 0.0:
				spheres.append([rc - right * wide, rr])
				spheres.append([rc + right * wide, rr])
		var shock := float(st.get("shock", 0.0))
		for e in get_tree().get_nodes_in_group("enemy"):
			if not e.has_method("alive") or not e.alive() or hit_map.has(e):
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
			if not hit and shock > 0.0:
				if _flat(c - pos - fwd * 1.1).length() < shock + rad and absf(c.y - pos.y) < 1.8:
					hit = true
			if hit:
				hit_map[e] = 1
				_act.hit[e] = int(_act.hit.get(e, 0)) + 1
				_deal(e, st, at)
		var shock_key := "stage_shock_%d" % idx
		if shock > 0.0 and not _act.has(shock_key):
			_act[shock_key] = true
			if st.get("quake", false):
				HitFx.quake(player.get_parent(), pos + fwd * 1.15, float(st.get("ring_fx", 3.4)))
				player.shake(0.32, true)
			else:
				HitFx.ring(player.get_parent(), pos + fwd, float(st.get("ring_fx", 2.5)))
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
		kills += 1
		log_line.emit("[전투] %s 을(를) 쓰러뜨렸다." % _enemy_name(e), Color(0.92, 0.9, 0.85))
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


## 가드 이펙트: 몸 앞의 반투명 육각 방패. 누르는 순간 가운데서 퍼지며 나타나고, 풀리면 조각으로 흩어짐
func _show_guard_fx() -> void:
	if _guard_fx == null:
		_guard_fx = GuardShield.new()
		_guard_fx.fx_root = player.get_parent()
		model.add_child(_guard_fx)
		_guard_fx.position = Vector3(0, 1.0, -0.42)
	_guard_fx.show_shield()


func _update_guard_fx() -> void:
	pass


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
	# 퍼펙트 가드: 가드를 누른 직후 GUARD.perfect 초 안에 맞음
	if front and _guard_t > 0.0 and _now - _guard_start <= float(Moves.GUARD.perfect) and not info.get("heavy", false):
		full_invuln = 0.3
		_counter_t = 1.0
		if _guard_fx:
			_guard_fx.perfect_burst(at + to_attacker * 0.5)
		hitstop = 0.16
		player.slow_motion(0.3, 0.3)
		player.shake(0.22, true)
		HitFx.spark(scene, at + to_attacker * 0.4, true, Color(1.0, 0.9, 0.5))
		HitFx.spark(scene, at + to_attacker * 0.6 + Vector3.UP * 0.2, true, Color(0.7, 0.9, 1.0))
		HitFx.tag(scene, from.global_position + Vector3.UP * 1.9 if from else at, "반려", Color(1, 0.2, 0.2))
		if from and from.has_method("take_hit"):
			from.take_hit({"dmg": 0.0, "dir": -to_attacker, "push": 0.3, "hitstop": 0.1, "cc": {"type": "stun", "dur": 1.0},
				"strong": true, "from": player, "at": from.global_position + Vector3.UP, "parry": true})
		log_line.emit("[전투] 반려! 퍼펙트 가드", Color(1.0, 0.86, 0.45))
		return {"perfect": true}
	if guarding() and front and not info.get("heavy", false):
		var d := float(info.dmg) * (1.0 - float(Moves.GUARD.reduce))
		_apply_damage(d)
		hitstop = maxf(hitstop, float(info.get("hitstop", 0.06)) * 0.7)
		_cc_vel = -to_attacker * 2.0
		_stagger = 0.12
		if _guard_fx:
			_guard_fx.block_flash(at + to_attacker * 0.5)
		HitFx.spark(scene, at + to_attacker * 0.4, false, Color(0.75, 0.85, 1.0))
		HitFx.number(scene, at + Vector3.UP * 0.4, int(d), Color(0.7, 0.8, 1.0))
		player.shake(0.05)
		return {"guard": true, "dmg": d}
	if _guard_t > 0.0 and info.get("heavy", false):
		_end_guard(true)
		HitFx.tag(scene, at + Vector3.UP * 0.8, "가드 깨짐", Color(1, 0.5, 0.2))
		log_line.emit("[전투] 가드가 깨졌다", Color(1.0, 0.6, 0.3))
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
	if from:
		log_line.emit("[전투] %s에게 %d 피해를 받았다" % [_enemy_name(from), int(d2)], Color(1.0, 0.45, 0.4))
	if not unstoppable:
		_end_action()
		_buffer = {}
		var dir: Vector3 = info.get("dir", -to_attacker)
		_cc_vel = dir * float(info.get("push", 0.2)) / 0.15
		_stagger = 0.38
		var cc: Dictionary = info.get("cc", {})
		if not cc.is_empty():
			_apply_cc(cc, dir)
		else:
			_play_hurt("hurt", _stagger)
	return {"dmg": d2}


static func _enemy_name(e: Node) -> String:
	return str(e.get("display_name")) if e.get("display_name") != null else "적"


const CC_NAME := {"stun": "스턴", "knockback": "넉백", "airborne": "에어본", "pull": "끌려감"}


## 사용자 규칙(12-17): 넉백 = 밀려나는 게 끝날 때까지, 에어본 = 착지할 때까지 행동불능.
## 강인함(tenacity, 0~TENACITY_MAX)이 높으면 밀려나는 거리·뜨는 높이가 줄어듦 → 행동불능도 그만큼 짧아짐
func _apply_cc(cc: Dictionary, dir: Vector3) -> void:
	var dur := float(cc.get("dur", 0.5))
	var k := 1.0 - clampf(tenacity, 0.0, TENACITY_MAX)
	_cc = {"type": cc.type, "t": dur}
	match cc.type:
		"knockback":
			var dist := float(cc.get("dist", 2.0)) * k
			var speed := float(cc.get("dist", 2.0)) / maxf(dur, 0.1)     # 같은 빠르기로 짧게 밀림
			dur = dist / maxf(speed, 0.1)
			_cc.t = dur
			_stagger = 0.0          # 행동불능은 밀림이 끝날 때까지만
			_cc_vel = dir * speed
			log_line.emit("[상태] 넉백! %.1fm" % dist, Color(1.0, 0.55, 0.45))
			_play_hurt("hurt_big", dur)
		"airborne":
			var h := float(cc.get("height", 1.2)) * k
			player.velocity.y = sqrt(2.0 * 9.8 * h)
			_cc.t = 0.15            # 땅에서 떨어질 틈. 그 뒤 착지하는 순간 풀림 (tick)
			_stagger = 0.0
			log_line.emit("[상태] 에어본! %.1fm" % h, Color(1.0, 0.55, 0.45))
			_cc_vel = dir * 1.0
			# 착지할 때까지 공중 피격 자세 유지: 앞 45% 까지 0.35초에 재생한 뒤 거의 멈춤 (착지하면 _stop_hurt_anim)
			_play_hurt("hurt_big", -1.0)
		"stun":
			log_line.emit("[상태] 스턴! %.1f초" % dur, Color(1.0, 0.55, 0.45))
			_cc_vel = Vector3.ZERO
			HitFx.tag(player.get_parent(), player.global_position + Vector3.UP * 2.0, "스턴", Color(1, 0.9, 0.3), dur)


## 피격 모션을 행동불능 시간(dur 초)에 맞춰 재생. dur < 0 = 에어본(착지할 때까지 공중 자세 유지)
func _play_hurt(clip: String, dur: float) -> void:
	if not model.has_method("play_move"):
		return
	if dur < 0.0:
		model.play_move(clip, 1.0, [[0.0, 0.0], [0.35, 0.45], [30.0, 0.5]])
	else:
		# 모션 앞 60%(크게 휘청이는 부분)를 행동불능 시간에 맞춰 재생, 풀리면 _stop_hurt_anim 이 지움
		model.play_move(clip, 1.0, [[0.0, 0.0], [maxf(dur, 0.15), 0.6], [maxf(dur, 0.15) + 0.6, 1.0]])
	_hurt_anim = true


func _stop_hurt_anim() -> void:
	if _act.is_empty() and model.has_method("stop_moves"):
		var off: Vector3 = model.stop_moves()
		if off.length() > 0.01:
			player.move_and_collide(off)


func _apply_damage(d: float) -> void:
	hp = maxf(0.0, hp - d)
	if hp <= 0.0:
		hp = MAX_HP     # 테스트 버전: 쓰러지지 않고 HP 를 다시 채움
		HitFx.tag(player.get_parent(), player.global_position + Vector3.UP * 2.0, "HP 회복 (테스트)", Color(0.6, 1, 0.6))
	hp_changed.emit(hp, MAX_HP)
