extends Node3D
## 호수의 모든 메시를 중심점 기준으로 생성한다. 충돌은 Meadow의 기존 상판 한 개가 담당한다.
const Builder := preload("res://scripts/world/scenery_lod.gd")
const CENTER := preload("res://scripts/world/terrain.gd").LAKE
const OAK := Color("#583223")
const IRON := Color("#383444")
const BRASS := Color("#e2ab4d")
const LEVEL := 0.04
var dice := RandomNumberGenerator.new()


func build(field: Node) -> void:
	position = Vector3(CENTER.x,0,CENTER.y)
	dice.seed = 713
	var plane := PlaneMesh.new()
	plane.size = Vector2(64,46)
	plane.subdivide_width = [0,0,31,63][field.quality]
	plane.subdivide_depth = [0,0,22,45][field.quality]
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/lake.gdshader")
	mat.set_shader_parameter("grain",field.noise_tex)
	mat.set_shader_parameter("sun_dir",field.sun.global_basis.z)
	mat.set_shader_parameter("swell",0.0 if field.quality==1 else 0.019)
	# 고정 수심도. 지형과 같은 2m 격자에서 표본을 얻고 GPU에서 보간한다.
	var bed := Image.create(33,25,false,Image.FORMAT_R8)
	for z in 25:
		for x in 33:
			var height: float = field.terrain.get_height(CENTER.x+2*x-32,CENTER.y+2*z-24)
			bed.set_pixel(x,z,Color(clampf((LEVEL-height)*0.5,0,1),0,0))
	mat.set_shader_parameter("bed",ImageTexture.create_from_image(bed))
	plane.material = mat
	var water := _visual(plane,"Water",0)
	water.position.y = LEVEL
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bridge()
	_bank(field)


func _visual(mesh: Mesh, label: String, limit: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.visibility_range_end = limit
	add_child(part)
	return part


func _bridge() -> void:
	var beams := Builder.new()
	var detail := Builder.new()
	beams.block(Vector3(0,0.4275,0),Vector3(68,0.245,3.4),OAK)
	var nail := PlaneMesh.new()
	nail.size = Vector2(0.067,0.067)
	for i in 136:
		var x := -33.75+0.5*i
		var plank := Color("#935932").lightened(dice.randf_range(0,0.14))
		detail.block(Vector3(x,0.60,0),Vector3(0.482,0.11,3.42+dice.randf_range(0,0.06)),plank)
		for side in [-1,1]:
			detail.append(nail,Transform3D(Basis(Vector3.UP,PI/4),Vector3(x,0.659,1.27*side)),IRON)
	for side in [-1,1]:
		var z: float = 1.6*side
		for i in range(-30,31,5):
			var post := Vector3(i,0,z)
			beams.block(post+Vector3.UP*0.28,Vector3(0.26,3.82,0.26),OAK)
			detail.block(post+Vector3.UP*2.16,Vector3(0.34,0.14,0.34),IRON)
			detail.block(post+Vector3.UP*2.25,Vector3(0.26,0.07,0.26),BRASS)
			for y in [0.82,1.69]:
				detail.block(post+Vector3.UP*y,Vector3(0.285,0.13,0.285),IRON)
			if abs(i)==25:
				detail.block(post+Vector3.UP*2.52,Vector3(0.31,0.46,0.31),Color("#ffcf65"))
				detail.block(post+Vector3.UP*2.79,Vector3(0.48,0.1,0.48),IRON)
			if i<30:
				for angle in [-0.19,0.19]:
					detail.block(post+Vector3(2.5,1.27,0.06*side*signf(angle)),Vector3(5,0.09,0.09),Color("#854923"),0,angle)
		beams.block(Vector3(0,1.84,z),Vector3(60.3,0.16,0.2),Color("#925b34"))
		beams.block(Vector3(0,0.78,z),Vector3(60,0.16,0.15),OAK)
	_visual(beams.finish(),"Bridge",0)
	_visual(detail.finish(),"Planks",124)


# 잎은 앞뒤 삼각형만 사용한다. 갈대 줄기와 같은 표면에 합친다.
func _blade(st: SurfaceTool, base: Vector3, tip: Vector3, cross_axis: Vector3) -> void:
	var normal := cross_axis.cross(tip-base).normalized()
	for sign_ in [-1.0,1.0]:
		for v in [base-cross_axis*sign_,tip,base+cross_axis*sign_]:
			st.set_normal(normal*sign_)
			st.set_color(Color("#a6b93f") if v==tip else Color("#437532"))
			st.add_vertex(v)


func _bank(field: Node) -> void:
	var reeds := Builder.new()
	var stone := SphereMesh.new()
	stone.radial_segments = 6
	stone.rings = 2
	var count := 24 if field.quality==1 else 44
	for i in count:
		var angle := TAU*(i+dice.randf())/count
		var radial := Vector3(cos(angle)/0.8,0,sin(angle)/1.15)
		var base := radial*dice.randf_range(21.7,23.1)
		if absf(base.z)<4.2:
			continue
		for j in 9:
			var p := base+Vector3(dice.randf_range(-0.76,0.76),0,dice.randf_range(-0.76,0.76))
			p.y = field.terrain.get_height(position.x+p.x,position.z+p.z)-0.11
			if j<2:
				var scale_factor := dice.randf_range(0.49,1.4)
				var shape := Basis.from_scale(Vector3(1.22,0.72,0.95)*scale_factor)
				reeds.append(stone,Transform3D(shape,p),Color("#74726b").lightened(dice.randf()*0.21))
				continue
			if p.y < -0.49:
				continue
			var h := dice.randf_range(0.59,1.18)
			var tilt := dice.randf_range(-0.32,0.32)
			var up := Vector3(-sin(tilt),cos(tilt),0)
			reeds.block(p+up*h*0.5,Vector3(0.042,h,0.042),Color("#76882f"),0,tilt)
			if j%2==0:
				reeds.block(p+up*h,Vector3(0.088,0.26,0.088),Color("#854d25"),0,tilt)
			for side in [-1,1]:
				var spread := Vector3.RIGHT.rotated(Vector3.UP,angle+j)
				var tip: Vector3 = p+Vector3.UP*h*0.67+spread*side*h*0.42
				_blade(reeds.surface,p,tip,spread.cross(Vector3.UP)*0.074)
	var plants := _visual(reeds.finish(),"Reeds",106)
	plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
