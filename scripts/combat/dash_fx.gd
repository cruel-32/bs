extends RefCounted
## 플레이어당 속도선 한 묶음과 시야각 트윈 하나를 재사용한다.
var wind: MeshInstance3D
var lens: Tween
var sweep: Tween
var base_fov := 60.0
var grit: SphereMesh


func _make_wind(player: Node3D):
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 로컬 +Z가 진행 반대 방향. 각 띠의 양 끝을 가늘게 만든다.
	for i in 6:
		var side := -1.0 if i%2==0 else 1.0
		var length := 1.05+0.29*(i%3)
		for j in 8:
			for corner in [0,1,2,2,1,3]:
				var t := (j+float(corner/2))/8.0
				var width := sin(PI*t)*(0.026 if i<4 else 0.016)
				var y := 0.24+i*0.175+0.12*sin(t*PI+i)-0.09*t
				var x := side*(0.18+0.16*(i%3)+0.24*t*t)
				var edge := width if corner%2==0 else -width
				tool.set_color(Color(0.77,0.96,1.0,0.95*(1.0-t*t)))
				tool.add_vertex(Vector3(x+side*edge*0.7,y+edge,0.04+t*length))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wind = MeshInstance3D.new()
	wind.name = "DashWind"
	wind.mesh = tool.commit()
	wind.material_override = mat
	wind.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	player.add_child(wind)


func _dust(player: Node3D, direction: Vector3, braking: bool):
	if not player.is_on_floor():
		return
	var world := player.get_parent()
	var tint := Color("#deb581")
	if world.has_node("Ambience"):
		match world.get_node("Ambience").surface_kind(player.global_position):
			"grass": tint = Color("#b4c853")
			"snow": tint = Color("#e2f4ff")
			"wood", "stone": tint = Color("#c7b7a7")
	if grit == null:
		grit = SphereMesh.new()
		grit.radial_segments = 5
		grit.rings = 2
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1
		grit.material = mat
	var puff := CPUParticles3D.new()
	puff.emitting = false
	puff.one_shot = true
	puff.mesh = grit
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.amount = 6 if braking else 10
	puff.explosiveness = 0.96
	puff.lifetime = 0.24
	puff.direction = (direction+Vector3.UP*0.57).normalized()
	puff.spread = 31
	puff.gravity = Vector3.DOWN*11
	puff.initial_velocity_min = 1.35
	puff.initial_velocity_max = 2.4 if braking else 3.6
	puff.color = tint
	puff.scale_amount_min = 0.05
	puff.scale_amount_max = 0.14
	var size := Curve.new()
	size.add_point(Vector2(0,1))
	size.add_point(Vector2(1,0))
	puff.scale_amount_curve = size
	world.add_child(puff)
	puff.global_position = player.global_position+Vector3.UP*0.06+direction*0.16
	puff.finished.connect(puff.queue_free)
	puff.emitting = true


func play(player: Node3D, dir: Vector3, dur: float):
	if not is_instance_valid(wind):
		_make_wind(player)
	if sweep:
		sweep.kill()
	wind.show()
	wind.look_at(player.global_position+dir,Vector3.UP)
	wind.scale = Vector3(1,1,0.15)
	wind.material_override.albedo_color = Color.WHITE
	sweep = wind.create_tween()
	sweep.tween_property(wind,"scale:z",1.0,dur*0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	sweep.tween_property(wind.material_override,"albedo_color:a",0.0,dur*0.62)
	sweep.tween_callback(wind.hide)
	_dust(player,-dir,false)
	var cam: Camera3D = player.get("camera")
	if cam:
		if lens and lens.is_running():
			lens.kill()
		else:
			base_fov = cam.fov
		lens = cam.create_tween().set_trans(Tween.TRANS_SINE)
		lens.tween_property(cam,"fov",base_fov+3.5,dur*0.32).set_ease(Tween.EASE_OUT)
		lens.tween_property(cam,"fov",base_fov,dur).set_ease(Tween.EASE_IN_OUT)


func stop(player: Node3D, braking_dir := Vector3.ZERO):
	if sweep:
		sweep.kill()
		wind.hide()
	if braking_dir!=Vector3.ZERO:
		_dust(player,braking_dir,true)
