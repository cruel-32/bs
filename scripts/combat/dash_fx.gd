extends RefCounted
## 대시 속도감 연출 (12-18 사용자: "빨라 보이는 효과"). hero_combat._begin_dash 가 부른다.
##  - 잔상: 대시 동안 몸 모양을 몇 번 찍어(스킨 메시를 지금 자세로 굽기) 반투명 하늘색으로 남기고 빠르게 사라지게
##  - 바람 줄: 몸 둘레에 가는 빛줄기가 대시 반대쪽으로 길게 늘어났다 사라짐 (몸을 따라감)
##  - 출발 먼지 고리 + 카메라 시야각을 잠깐 넓힘

const HitFx := preload("res://scripts/combat/hit_fx.gd")

const GHOSTS := [0.0, 0.05, 0.1, 0.16]   ## 잔상 찍는 시각 (대시 시작 기준 초)
const GHOST_LIFE := 0.24
const GHOST_COLOR := Color(0.62, 0.85, 1.0, 0.42)
const STREAKS := 9
const FOV_KICK := 7.0

static var _ghost_mat: StandardMaterial3D
static var _streak_mesh: BoxMesh


static func play(player: Node3D, dir: Vector3, dur: float) -> void:
	var world: Node = player.get_parent()
	HitFx.ring(world, player.global_position, 0.9, Color(0.86, 0.8, 0.66, 0.7), 0.3)
	_streaks(player, dir, dur)
	for t in GHOSTS:
		if t <= 0.0:
			_ghost(player)
		else:
			player.get_tree().create_timer(t).timeout.connect(_ghost.bind(player))
	var cam: Camera3D = player.get("camera")
	if cam:
		var base := 60.0
		var tw := cam.create_tween()
		tw.tween_property(cam, "fov", base + FOV_KICK, dur * 0.35).set_ease(Tween.EASE_OUT)
		tw.tween_property(cam, "fov", base, dur * 1.4).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)


## 지금 자세 그대로 몸 모양을 굽혀 남김
static func _ghost(player: Node3D) -> void:
	if not is_instance_valid(player):
		return
	var model: Node = player.get("model")
	if model == null:
		return
	if _ghost_mat == null:
		_ghost_mat = StandardMaterial3D.new()
		_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_ghost_mat.albedo_color = GHOST_COLOR
		_ghost_mat.no_depth_test = false
	var meshes: Array = []
	_collect(model, meshes)
	var world: Node = player.get_parent()
	for src: MeshInstance3D in meshes:
		if src.skin == null or not src.has_method("bake_mesh_from_current_skeleton_pose"):
			continue
		var baked: ArrayMesh = src.bake_mesh_from_current_skeleton_pose()
		if baked == null:
			continue
		var g := MeshInstance3D.new()
		g.mesh = baked
		var mat := _ghost_mat.duplicate() as StandardMaterial3D
		g.material_override = mat
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(g)
		g.global_transform = src.global_transform
		# 찍은 순간엔 본 몸과 겹쳐 몸이 파랗게 보이므로 투명에서 잠깐 차오른 뒤 사라짐
		mat.albedo_color.a = 0.0
		var tw := g.create_tween()
		tw.tween_property(mat, "albedo_color:a", GHOST_COLOR.a, 0.05)
		tw.tween_property(mat, "albedo_color:a", 0.0, GHOST_LIFE).set_ease(Tween.EASE_IN)
		tw.tween_callback(g.queue_free)


static func _collect(n: Node, out: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).visible:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)


## 몸 둘레 바람 줄: 대시 반대쪽으로 늘어나며 흐려짐
static func _streaks(player: Node3D, dir: Vector3, dur: float) -> void:
	if _streak_mesh == null:
		_streak_mesh = BoxMesh.new()
		_streak_mesh.size = Vector3(0.012, 0.012, 1.0)
	var d := dir.normalized()
	if d.length() < 0.5:
		return
	var side := d.cross(Vector3.UP).normalized()
	for i in STREAKS:
		var mi := MeshInstance3D.new()
		mi.mesh = _streak_mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(0.85, 0.95, 1.0, randf_range(0.45, 0.8))
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		player.add_child(mi)   # 몸을 따라감
		var len := randf_range(0.7, 1.5)
		var off := side * randf_range(-0.55, 0.55) + Vector3.UP * randf_range(0.15, 1.55) - d * randf_range(0.2, 0.6)
		mi.global_position = player.global_position + off - d * len * 0.5
		mi.look_at(mi.global_position + d, Vector3.UP)
		mi.scale = Vector3(1, 1, len * 0.3)
		var tw := mi.create_tween().set_parallel()
		var life := dur + randf_range(0.05, 0.18)
		tw.tween_property(mi, "scale:z", len, life * 0.4).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "position", mi.position - d * 0.6, life)
		tw.tween_property(mat, "albedo_color:a", 0.0, life).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(mi.queue_free)
