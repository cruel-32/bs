extends Node
## 적 공격권(토큰) 관리 (docs/design/06_적.md). 적이 아무리 많아도 공격권을 쥔 적만 주인공을 친다.
## 필드에 하나 (EnemyDirector.of(적) 이 없으면 만든다). 난이도는 DIFFICULTY 표의 숫자만 바꾸면 된다.
## 적 쪽 사용법: 칠 준비가 되면 매 틱 request(self, 비용) → true 면 다가가서 준비 동작,
##              준비 동작 시작할 때 can_start(self)/started(self), 공격이 끝나거나 끊기면 release(self).

const DIFFICULTY := {
	"easy":   {"tokens": 2, "ranged_tokens": 1, "rest": 3.0, "gap": 0.8, "windup": 1.3, "damage": 0.7},
	"normal": {"tokens": 3, "ranged_tokens": 1, "rest": 2.0, "gap": 0.5, "windup": 1.0, "damage": 1.0},
	"hard":   {"tokens": 4, "ranged_tokens": 2, "rest": 1.2, "gap": 0.3, "windup": 0.8, "damage": 1.3},
}
const WANT_FRESH := 0.15     ## 이 초 안에 request 한 적만 '기다리는 중'으로 셈

var level := "normal"
var _holders := {}           ## 적 → 쥔 공격권 수
var _pool := {}              ## 적 → "melee" / "ranged" (원거리 공격권은 따로 셈: ranged_tokens)
var _rest_until := {}        ## 적 → 다시 받을 수 있는 시각
var _wanting := {}           ## 적 → 마지막으로 원한 시각
var _since := {}             ## 적 → 기다리기 시작한 시각 (오래 기다릴수록 먼저)
var _last_start := -100.0
var _boss_busy := {}         ## 공격 중인 보스 → 그동안 일반 몹 근접 공격권 1개 줄임 (ogre.gd)
var _now := 0.0


static func of(n: Node) -> Node:
	var field := n.get_parent()
	var d := field.get_node_or_null("EnemyDirector")
	if d == null:
		d = load("res://scripts/combat/enemy_director.gd").new()
		d.name = "EnemyDirector"
		if field.is_node_ready():
			field.add_child(d)
		else:
			field.add_child.call_deferred(d)     # 장면을 불러오는 중(자식 준비 중)이면 나중에
	return d


func setting(key: String) -> float:
	return float(DIFFICULTY[level][key])


func _physics_process(delta: float) -> void:
	_now += delta
	for e in _holders.keys():
		if not is_instance_valid(e) or not e.alive():
			_holders.erase(e)


## 구역 해제 또는 적 제거 시 공격권과 대기열을 모두 정리한다.
func forget(enemy: Node) -> void:
	_holders.erase(enemy)
	_pool.erase(enemy)
	_since.erase(enemy)
	_rest_until.erase(enemy)
	_wanting.erase(enemy)


func used(pool := "melee") -> int:
	var n := 0
	for e in _holders:
		if _pool.get(e, "melee") == pool:
			n += int(_holders[e])
	return n


## 지금 쓸 수 있는 공격권 수 (보스가 공격 중이면 근접 1개 줄임, 최소 1)
func capacity(pool := "melee") -> int:
	var n := int(setting("tokens" if pool == "melee" else "ranged_tokens"))
	if pool == "melee":
		for b in _boss_busy.keys():
			if not is_instance_valid(b):
				_boss_busy.erase(b)
		if not _boss_busy.is_empty():
			n = maxi(1, n - 1)
	return n


## 보스가 패턴을 시작/끝낼 때 부름
func boss_busy(e: Node, on: bool) -> void:
	if on:
		_boss_busy[e] = true
	else:
		_boss_busy.erase(e)


func holds(e: Node) -> bool:
	return _holders.has(e)


## 공격권을 달라고 함. 받으면 true (이미 쥐고 있어도 true)
func request(e: Node3D, cost := 1, pool := "melee") -> bool:
	if _holders.has(e):
		return true
	if _now < float(_rest_until.get(e, -1.0)):
		return false
	if not _wanting.has(e) or _now - float(_wanting[e]) > WANT_FRESH:
		_since[e] = _now
	_wanting[e] = _now
	_pool[e] = pool
	if used(pool) + cost > capacity(pool):
		return false
	if not _on_screen(e):
		return false
	# 기다리는 적 중 점수가 가장 높은 적에게만
	var best: Node3D = null
	var best_s := -INF
	for w in _wanting.keys():
		if not is_instance_valid(w) or _now - float(_wanting[w]) > WANT_FRESH or _holders.has(w):
			_wanting.erase(w)
			continue
		if not _on_screen(w) or _pool.get(w, "melee") != pool:
			continue
		var s := _score(w)
		if s > best_s:
			best_s = s
			best = w
	if best != e:
		return false
	_holders[e] = cost
	_wanting.erase(e)
	return true


## 준비 동작을 지금 시작해도 되나 (다른 적과 같은 순간에 '!' 가 뜨지 않게)
func can_start(_e: Node) -> bool:
	return _now - _last_start >= setting("gap")


func started(_e: Node) -> void:
	_last_start = _now


## 공격 끝(빗나감·끊김 포함): 공격권 반납 + 그 적은 한동안 쉼
func release(e: Node, rest := true) -> void:
	if not _holders.has(e):
		return
	_holders.erase(e)
	if rest:
		_rest_until[e] = _now + setting("rest") * randf_range(0.85, 1.2)


## 점수 = 가까움 + 오래 기다림 + 카메라 정면
func _score(e: Node3D) -> float:
	var s := 0.0
	var tgt: Node3D = e.get("target")
	if tgt:
		s -= e.global_position.distance_to(tgt.global_position) * 1.0
		var cam: Camera3D = tgt.get("camera")
		if cam:
			var fwd := -cam.global_transform.basis.z
			var to := (e.global_position - cam.global_position).normalized()
			s += fwd.dot(to) * 2.0
	s += (_now - float(_since.get(e, _now))) * 1.5
	return s


func _on_screen(e: Node3D) -> bool:
	var tgt: Node3D = e.get("target")
	var cam: Camera3D = tgt.get("camera") if tgt else null
	if cam == null or not cam.is_inside_tree():
		return true
	return cam.is_position_in_frustum(e.global_position + Vector3.UP * 0.6)
