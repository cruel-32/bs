extends RefCounted
## 타격감 연출 모음 (docs/design/05_전투.md 타격감): 피격 발광, 타격 불꽃, 충격파 링, 피해 숫자, 발 궤적.
## 전부 코드로 만든 가벼운 메시·스프라이트라 웹·모바일에서도 부담이 적다.

const FLASH_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;
uniform vec4 tint : source_color = vec4(1.0);
uniform float amount = 0.0;
void fragment() {
	ALBEDO = tint.rgb * amount;
	ALPHA = amount;
}
"""
static var _flash_shader: Shader
static var _spark_tex: Texture2D
static var _ring_mesh: Mesh


## 대상 아래 모든 메시에 덧그리는 재질을 씌우고 amount 를 0.08초 동안 1 → 0 (끝나면 재질을 뗌)
static func flash(target: Node, color := Color(1, 1, 1), dur := 0.09) -> void:
	if _flash_shader == null:
		_flash_shader = Shader.new()
		_flash_shader.code = FLASH_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _flash_shader
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("amount", 1.0)
	var meshes: Array = []
	_collect_meshes(target, meshes)
	for m: MeshInstance3D in meshes:
		m.material_overlay = mat
	var tw := target.create_tween()
	tw.tween_method(func(v: float): mat.set_shader_parameter("amount", v), 1.0, 0.0, dur).set_delay(0.03)
	tw.tween_callback(func():
		for m: MeshInstance3D in meshes:
			if is_instance_valid(m) and m.material_overlay == mat:
				m.material_overlay = null)


static func _collect_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).visible:
		out.append(n)
	for c in n.get_children():
		_collect_meshes(c, out)


static func _spark_texture() -> Texture2D:
	if _spark_tex:
		return _spark_tex
	# 가운데가 밝은 네 갈래 별 모양 (타격 불꽃)
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var p := Vector2(x + 0.5 - s * 0.5, y + 0.5 - s * 0.5) / (s * 0.5)
			var r := p.length()
			var star := maxf(0.0, 1.0 - absf(p.x) * 7.0 - absf(p.y) * 0.9) + maxf(0.0, 1.0 - absf(p.y) * 7.0 - absf(p.x) * 0.9)
			var a := clampf(star + maxf(0.0, 1.0 - r * 2.2) * 1.4, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_spark_tex = ImageTexture.create_from_image(img)
	return _spark_tex


## 타격 불꽃: 맞은 곳에서 번쩍 커졌다 사라지는 별 + 흩어지는 작은 불티
static func spark(parent: Node, pos: Vector3, strong := false, color := Color(1.0, 0.92, 0.6)) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	var n := 7 if strong else 4
	for i in n + 1:
		var sp := Sprite3D.new()
		sp.texture = _spark_texture()
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.no_depth_test = true
		sp.render_priority = 5
		sp.modulate = color
		sp.pixel_size = 0.012 if i == 0 else 0.004
		if i == 0 and strong:
			sp.pixel_size = 0.02
		root.add_child(sp)
		var tw := sp.create_tween().set_parallel()
		if i == 0:
			sp.scale = Vector3.ONE * 0.4
			sp.rotation.z = randf() * TAU
			tw.tween_property(sp, "scale", Vector3.ONE * 1.3, 0.12).set_ease(Tween.EASE_OUT)
			tw.tween_property(sp, "modulate:a", 0.0, 0.16).set_delay(0.04)
		else:
			var d := Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1)).normalized() * randf_range(0.4, 0.9) * (1.5 if strong else 1.0)
			tw.tween_property(sp, "position", d, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(sp, "modulate:a", 0.0, 0.25)
	root.get_tree().create_timer(0.35).timeout.connect(root.queue_free)


## 바닥 충격파 링 (내려찍기·강한 타격)
static func ring(parent: Node, pos: Vector3, radius := 2.0, color := Color(1, 0.95, 0.8, 0.8), dur := 0.35) -> void:
	if _ring_mesh == null:
		var t := TorusMesh.new()
		t.inner_radius = 0.9
		t.outer_radius = 1.0
		t.rings = 40
		t.ring_segments = 6
		_ring_mesh = t
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos + Vector3.UP * 0.08
	mi.scale = Vector3(0.2, 0.3, 0.2)
	var tw := mi.create_tween().set_parallel()
	tw.tween_property(mi, "scale", Vector3(radius, 0.3, radius), dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## 바닥 지진 충격파 (3-2 내려찍기 등 강한 지면 타격: 이중 링 + 방사형 균열 + 솟구치는 파편)
static func quake(parent: Node, pos: Vector3, radius := 3.4) -> void:
	ring(parent, pos, radius, Color(1.0, 0.85, 0.45, 0.95), 0.42)
	ring(parent, pos + Vector3.UP * 0.04, radius * 0.68, Color(1.0, 0.98, 0.9, 0.95), 0.28)
	spark(parent, pos + Vector3.UP * 0.25, true, Color(1.0, 0.85, 0.4))
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos + Vector3.UP * 0.04
	# 방사형 지면 균열/충격선 8갈래
	var crack_mat := StandardMaterial3D.new()
	crack_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crack_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crack_mat.albedo_color = Color(1.0, 0.78, 0.35, 0.9)
	for i in 8:
		var ang := float(i) * (TAU / 8.0) + randf_range(-0.18, 0.18)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.10, 0.04, radius * randf_range(0.55, 0.9))
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = crack_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation.y = ang
		mi.position = Vector3(sin(ang), 0.0, cos(ang)) * (bm.size.z * 0.45)
		mi.scale = Vector3(1.0, 1.0, 0.1)
		root.add_child(mi)
		var tw := mi.create_tween()
		tw.tween_property(mi, "scale:z", 1.0, 0.09).set_ease(Tween.EASE_OUT)
	var tw_fade := root.create_tween()
	tw_fade.tween_property(crack_mat, "albedo_color:a", 0.0, 0.36).set_delay(0.14)
	# 튀어오르는 암석·파편 12개
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.32, 0.28, 0.24)
	rock_mat.roughness = 0.95
	for i in 12:
		var ang := float(i) * (TAU / 12.0) + randf_range(-0.2, 0.2)
		var dist := randf_range(0.5, radius * 0.65)
		var h := randf_range(0.9, 2.1)
		var sz := randf_range(0.12, 0.26)
		var bm := BoxMesh.new()
		bm.size = Vector3(sz, sz * 0.75, sz * 0.9)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = rock_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(sin(ang) * 0.3, 0.05, cos(ang) * 0.3)
		mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		root.add_child(mi)
		var dest := Vector3(sin(ang) * dist, 0.0, cos(ang) * dist)
		var tw := mi.create_tween().set_parallel()
		tw.tween_property(mi, "position:x", dest.x, 0.42).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "position:z", dest.z, 0.42).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "rotation", mi.rotation + Vector3(3.5, 2.5, 4.0), 0.42)
		tw.tween_property(mi, "scale", Vector3.ONE * 0.05, 0.16).set_delay(0.28)
		var tw_y := mi.create_tween()
		tw_y.tween_property(mi, "position:y", h, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw_y.tween_property(mi, "position:y", 0.0, 0.24).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	root.get_tree().create_timer(0.55).timeout.connect(root.queue_free)


## 피해 숫자: 맞은 곳 위로 톡 튀어 올랐다 사라짐
static func number(parent: Node, pos: Vector3, value: int, color := Color(1, 1, 1), big := false) -> void:
	var pop := preload("res://scripts/ui/damage_pop.gd").new()
	parent.add_child(pop)
	pop.show_hit(pos, value, color, big)


## 머리 위 상태 글씨 (스턴·반려 등)
static func tag(parent: Node, pos: Vector3, text: String, color: Color, dur := 0.9) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 6
	l.font = preload("res://scripts/ui/toon.gd").DISPLAY
	l.font_size = 44
	l.outline_modulate = Color("#111111")
	l.outline_size = 14
	l.modulate = color
	l.pixel_size = 0.005
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE * 1.15, 0.1)
	tw.tween_property(l, "scale", Vector3.ONE, 0.1)
	tw.tween_interval(dur)
	tw.tween_property(l, "modulate:a", 0.0, 0.2)
	tw.tween_callback(l.queue_free)
