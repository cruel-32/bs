extends Node3D
## 오우거가 던지는 큰 바위. 쏜 순간의 주인공 발밑으로 높은 포물선(꼭대기 약 4m 위)을 그리며 날아옴 (따라가지 않음).
## 바닥 경고는 없음 — 하늘의 바위와 땅에 비치는 그림자를 보고 피함. 땅·주인공에 닿으면 쾅: 반경 RADIUS 안이면 맞음. 가드 됨.

const HitFx := preload("res://scripts/combat/hit_fx.gd")
const Toon := preload("res://scripts/world/toon.gd")
const FLIGHT := 1.45       ## 날아가는 시간 (거리와 상관없이 비슷하게 → 높이 떴다 떨어짐)
const GRAVITY := 16.0
const RADIUS := 1.7
const SIZE := 0.34

var target: Node3D
var display_name := "오우거 족장의 바위"
var info := {}
var vel := Vector3.ZERO
var flying := false
var _t := 0.0
var _spin := Vector3(3.0, 5.0, 1.5)


func launch(from_pos: Vector3, to_pos: Vector3) -> void:
	global_position = from_pos
	var d := to_pos - from_pos
	var t := FLIGHT * clampf(Vector2(d.x, d.z).length() / 10.0, 0.75, 1.2)
	vel = Vector3(d.x, 0.0, d.z) / t
	vel.y = d.y / t + 0.5 * GRAVITY * t
	flying = true


func _ready() -> void:
	var m := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = SIZE
	sp.height = SIZE * 1.7
	sp.radial_segments = 9
	sp.rings = 5
	m.mesh = sp
	m.scale = Vector3(1.15, 0.85, 1.0)
	m.material_override = Toon.make(Color(0.5, 0.48, 0.45), {"outline": 2.0})
	add_child(m)
	for i in 3:               # 울퉁불퉁하게 작은 혹
		var b := MeshInstance3D.new()
		var s2 := SphereMesh.new()
		s2.radius = SIZE * 0.5
		s2.height = SIZE * 0.8
		s2.radial_segments = 7
		s2.rings = 4
		b.mesh = s2
		b.material_override = m.material_override
		var a := i * 2.1
		b.position = Vector3(cos(a), 0.3 * (i - 1), sin(a)) * SIZE * 0.6
		add_child(b)


func _physics_process(delta: float) -> void:
	if not flying:
		return
	_t += delta
	vel.y -= GRAVITY * delta
	var from := global_position
	var to := from + vel * delta
	rotation += _spin * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position = hit.position
		_smash()
		return
	global_position = to
	if _t > 4.0:
		queue_free()


func _smash() -> void:
	var scene := get_parent()
	HitFx.ring(scene, global_position, RADIUS + 0.4, Color(0.95, 0.88, 0.72, 0.8), 0.45)
	HitFx.spark(scene, global_position + Vector3.UP * 0.3, true, Color(0.75, 0.68, 0.55))
	if target and is_instance_valid(target):
		var d := target.global_position - global_position
		var flat := Vector3(d.x, 0.0, d.z)
		if target.has_method("shake"):
			target.shake(clampf(0.25 - flat.length() * 0.015, 0.05, 0.25), flat.length() < 4.0)
		if flat.length() < RADIUS + 0.3 and absf(d.y) < 2.2 and target.has_method("receive_hit"):
			var i := info.duplicate()
			i["dir"] = flat.normalized() if flat.length() > 0.05 else Vector3(vel.x, 0.0, vel.z).normalized()
			i["from"] = self
			i["at"] = global_position
			target.receive_hit(i)
	queue_free()
