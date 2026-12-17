extends Node3D
## 새총 고블린이 쏜 돌. 쏜 순간의 주인공 가슴 쪽으로 살짝 포물선을 그리며 날아감 (따라가지 않음 → 옆으로 피하면 빗나감).
## 주인공 몸(세로 캡슐)에 닿으면 receive_hit, 지형·소품에 닿거나 오래 날면 사라짐. 가드·퍼펙트 가드 모두 됨.

const HitFx := preload("res://scripts/combat/hit_fx.gd")
const Toon := preload("res://scripts/world/toon.gd")
const SPEED := 12.0
const GRAVITY := 4.0
const LIFE := 2.2
const HIT_RADIUS := 0.42

var target: Node3D
var info := {}          ## receive_hit 에 넘길 값 (dmg 등). from 은 이 돌
var vel := Vector3.ZERO
var _t := 0.0


## from_pos 에서 to_pos 로 쏨 (도착 시간에 맞춰 위로 던져 올림)
func launch(from_pos: Vector3, to_pos: Vector3) -> void:
	global_position = from_pos
	var d := to_pos - from_pos
	var flat := Vector3(d.x, 0.0, d.z)
	var t := maxf(flat.length() / SPEED, 0.05)
	vel = flat / t
	vel.y = d.y / t + 0.5 * GRAVITY * t


func _ready() -> void:
	var m := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.07
	sp.height = 0.13
	sp.radial_segments = 10
	sp.rings = 6
	m.mesh = sp
	m.material_override = Toon.make(Color(0.55, 0.52, 0.48), {"outline": 1.6})
	add_child(m)


func _physics_process(delta: float) -> void:
	_t += delta
	vel.y -= GRAVITY * delta
	var from := global_position
	var to := from + vel * delta
	# 지형·소품
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit.collider == target:
		global_position = hit.position
		_hit_target()
		return
	if not hit.is_empty():
		HitFx.spark(get_parent(), hit.position, false, Color(0.8, 0.75, 0.65))
		queue_free()
		return
	global_position = to
	rotation += Vector3(9.0, 6.0, 0.0) * delta
	if target and is_instance_valid(target) and _touches(target):
		_hit_target()
		return
	if _t > LIFE:
		queue_free()


func _hit_target() -> void:
	var i := info.duplicate()
	i["dir"] = Vector3(vel.x, 0.0, vel.z).normalized()
	i["from"] = self
	i["at"] = global_position
	if target.has_method("receive_hit"):
		target.receive_hit(i)
	HitFx.spark(get_parent(), global_position, false, Color(1.0, 0.9, 0.6))
	queue_free()


## 주인공 몸 = 발에서 0.25~1.45m 높이 세로 선분
func _touches(t: Node3D) -> bool:
	var base := t.global_position
	var y := clampf(global_position.y, base.y + 0.25, base.y + 1.45)
	return global_position.distance_to(Vector3(base.x, y, base.z)) < HIT_RADIUS
