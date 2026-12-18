extends Node3D
## 야외 효과의 수명과 밀도를 한 곳에서 관리한다. 이동 중 노드를 만들지 않는다.
const Ground := preload("res://scripts/world/terrain.gd")
const Builder := preload("res://scripts/world/scenery_lod.gd")
const CAMP := Vector3(Ground.CAMP.x,0,Ground.CAMP.y)
const COLORS := ["#ffbc29","#5ddfff","#fff8c5"]
var flowers := PackedVector3Array()
var crowns := PackedVector3Array()
var chimneys := PackedVector3Array()
var nearby_flowers: Array[Vector3] = []
var nearby_trees: Array[Vector3] = []
var groups := {}
var field: Node
var clock := 0.0
var focus := Vector3.INF
var flock := Vector3.INF
var previous := Vector3.INF
var stride := 0.0
var prints := []
var cursor := 0
var tier := 0
var smoke_layout := Vector3i(-1,-1,-1)
var grass: ShaderMaterial


func _batch(id: String, mesh: Mesh, count: int, shader: Shader = null) -> void:
	var node := MultiMeshInstance3D.new()
	node.name = id
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	for i in count:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_color(i,Color.WHITE)
		mm.set_instance_custom_data(i,Color(fposmod(i*0.618,1),fposmod(i*0.391,1),fposmod(i*0.754,1)))
	node.multimesh = mm
	if shader:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		node.material_override = mat
	add_child(node)
	groups[id] = node


func _wings(bird: bool) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1,1]:
		var outline := [Vector2(0,-0.21),Vector2(0.46,-0.26),Vector2(0.94,0.18),Vector2(0.44,0.02),Vector2(0.075,0.15),Vector2(0.16,0.51),Vector2(0,0.31)] if bird else [Vector2(0,-0.12),Vector2(0.18,-0.19),Vector2(0.21,-0.055),Vector2(0.115,0.02),Vector2(0.15,0.135),Vector2(0.067,0.16),Vector2(0,0.09)]
		for j in outline.size()-1:
			for p: Vector2 in [Vector2(0.033,0),outline[j],outline[j+1]]:
				st.set_color(Color("#293047") if bird or p.x<0.04 else Color.WHITE)
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(p.x*side,0,p.y))
	return st.commit()


func _ready() -> void:
	field = get_parent()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	grass = field.grass.mesh.surface_get_material(0)
	const Flight := preload("res://shaders/flight.gdshader")
	_batch("Butterflies",_wings(false),16,Flight)
	_batch("Swallows",_wings(true),7,Flight)
	groups.Swallows.material_override.set_shader_parameter("swallow",true)
	var leaf := Builder.new()
	leaf.block(Vector3.ZERO,Vector3(0.145,0.014,0.068),Color.WHITE,0,0.2)
	_batch("Leaves",leaf.finish(),32)
	var fleck := Builder.new()
	fleck.rounded(Vector3.ZERO,Vector3(0.061,0.031,0.038),Color.WHITE)
	_batch("Steps",fleck.finish(),24)
	var flame := CylinderMesh.new()
	flame.radial_segments = 6
	flame.top_radius = 0
	flame.bottom_radius = 0.5
	flame.height = 1
	var fire := Builder.new()
	fire.append(flame,Transform3D.IDENTITY,Color.WHITE)
	var fire_mesh := fire.finish()
	fire_mesh.surface_get_material(0).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_batch("Flames",fire_mesh,12)
	for i in 3:
		var id: String = ["Pollen","Smoke","Sparks"][i]
		_batch(id,QuadMesh.new(),[76,64,16][i],preload("res://shaders/drift.gdshader"))
		groups[id].material_override.set_shader_parameter("mode",i)
		groups[id].extra_cull_margin = 12.0
	var sparks: MultiMesh = groups.Sparks.multimesh
	for i in sparks.instance_count:
		sparks.set_instance_transform(i,Transform3D(Basis.IDENTITY,CAMP+Vector3(sin(i*3)*0.35,0.53,cos(i*3)*0.35)))


func _count(id: String, n: int) -> MultiMesh:
	var node: MultiMeshInstance3D = groups[id]
	node.visible = n>0
	node.multimesh.visible_instance_count = n
	if n>0 and node.material_override:
		node.material_override.set_shader_parameter("clock",clock)
	return node.multimesh


func _nearby(pos: Vector3):
	if focus.distance_squared_to(pos)<9:
		return
	focus = pos
	nearby_flowers.clear()
	nearby_trees.clear()
	for p in flowers:
		if p.distance_squared_to(pos)<225:
			nearby_flowers.append(p)
	for p in crowns:
		if p.distance_squared_to(pos)<484:
			nearby_trees.append(p)
	nearby_flowers.sort_custom(func(a,b): return a.distance_squared_to(focus)<b.distance_squared_to(focus))
	nearby_trees.sort_custom(func(a,b): return a.distance_squared_to(focus)<b.distance_squared_to(focus))


func _nature(pos: Vector3, delta: float):
	_nearby(pos)
	var bugs := _count("Butterflies",mini(nearby_flowers.size(),[0,4,9,16][tier]))
	for i in bugs.visible_instance_count:
		var center := nearby_flowers[i]
		var a := clock*1.4+center.x*2.4+center.z
		var at := center+Vector3(0.89*sin(a),0.98+0.36*sin(2.1*a),0.64*cos(a))
		bugs.set_instance_transform(i,Transform3D(Basis(Vector3.UP,a-PI/2).scaled(Vector3.ONE*0.76),at))
		bugs.set_instance_color(i,Color(COLORS[absi(int(center.x*7))%3]))
	var leaves := _count("Leaves",mini(nearby_trees.size()*4,[0,5,18,32][tier]))
	for i in leaves.visible_instance_count:
		var root := nearby_trees[i/4]
		var phase := root.x+root.z*1.2+(i%4)*2.4
		var t := fposmod(clock*0.24+phase*0.161,1.0)
		var at := root+Vector3(sin(phase)+t*1.15+0.35*sin(t*11),-t*4.4,cos(phase)+0.45*sin(phase+8*t))
		var rot := Basis.from_euler(Vector3(t*13,phase+clock,t*8))
		leaves.set_instance_transform(i,Transform3D(rot.scaled(Vector3.ONE*sin(PI*t)),at))
		leaves.set_instance_color(i,Color("#ebad38") if i%3==0 else Color("#8fb539"))
	if flock.distance_squared_to(pos)>3025:
		flock = pos
	else:
		flock = flock.move_toward(pos,delta*1.8)
	var birds := _count("Swallows",[0,3,5,7][tier])
	for i in birds.visible_instance_count:
		var a := clock*0.17-ceilf(i*0.5)*0.086
		var at := flock+Vector3(31*sin(a),18+sin(a*3+i)*0.53,-31*cos(a)+(-1 if i%2 else 1)*ceilf(i*0.5)*1.85)
		birds.set_instance_transform(i,Transform3D(Basis(Vector3.UP,-a-PI/2),at))
	var pollen := _count("Pollen",[0,0,42,76][tier])
	if pollen.visible_instance_count>0:
		groups.Pollen.position = pos


func _hearth(pos: Vector3):
	var glow := 1.0-smoothstep(65.0,85.0,pos.distance_to(CAMP))
	var camp := glow>0.0
	var flames := _count("Flames",[0,5,9,12][tier] if camp else 0)
	for i in flames.visible_instance_count:
		var a := i*2.4
		var radius := 0.43*sqrt(float(i)/flames.visible_instance_count)
		var h := 1.28-radius*1.38+0.18*sin(7*clock+a)+0.12*sin(11*clock-a)
		var basis := Basis(Vector3.BACK,0.18*sin(clock*4+a)-0.09)*Basis.from_scale(Vector3(0.52,h,0.53))
		flames.set_instance_transform(i,Transform3D(basis.scaled(Vector3.ONE*glow),CAMP+Vector3.UP*0.16+Vector3(radius*cos(a),h*0.5,radius*sin(a))*glow))
		flames.set_instance_color(i,Color("#ff6821") if i%2==0 else Color("#ffe155"))
	_count("Sparks",[0,4,9,16][tier] if camp else 0)
	var plume := 1.0-smoothstep(62.0,82.0,pos.distance_to(field.meadow.CENTER))
	var village: bool = field.meadow.detailed!=null and field.meadow.detailed.visible and plume>0.0
	if camp:
		groups.Sparks.material_override.set_shader_parameter("strength",Vector2(glow,glow))
	if village or camp:
		groups.Smoke.material_override.set_shader_parameter("strength",Vector2(plume,glow))
	var n: int = [0,3,6,8][tier]
	var smoke := _count("Smoke",n*((chimneys.size() if village else 0)+int(camp)))
	# 굴뚝과 장작 위치는 고정이다. 셰이더 시간은 _count에서 계속 갱신한다.
	var layout := Vector3i(n,chimneys.size() if village else 0,int(camp))
	if layout == smoke_layout:
		return
	smoke_layout = layout
	for i in smoke.visible_instance_count:
		var chimney := village and i/n<chimneys.size()
		var start := chimneys[i/n] if chimney else CAMP+Vector3.UP
		# 두 거리 범위가 겹칠 때도 굴뚝과 모닥불의 농도를 독립적으로 적용한다.
		smoke.set_instance_custom_data(i,Color(fposmod(i*0.618,1),0,0,0 if chimney else 1))
		smoke.set_instance_transform(i,Transform3D(Basis.IDENTITY,start))


func surface_kind(pos: Vector3) -> String:
	var p := Vector2(pos.x,pos.z)
	var lake := (p-Ground.LAKE).abs()
	if lake.x<34 and lake.y<1.7:
		return "wood"
	if pos.y>36:
		return "snow"
	if p.distance_to(Ground.VILLAGE)<10:
		return "stone"
	if field.terrain.roads.contains(p.x,p.y):
		return "dirt"
	return "grass"


func _steps(pos: Vector3,delta: float):
	if previous.distance_squared_to(pos)>9:
		previous = pos
		stride = 0
		prints.clear()
	var move := pos-previous
	previous = pos
	move.y = 0
	var speed := move.length()/maxf(delta,0.001)
	var moving: bool = field.player.is_on_floor() and speed>0.18 and not field.player.combat.is_stunned()
	grass.set_shader_parameter("trail",move.normalized()*minf(speed/3.6,1.0) if moving else Vector3.ZERO)
	if moving:
		stride += move.length()
		if stride>=0.77:
			stride = fmod(stride,0.77)
			cursor += 1
			var side := Vector3.UP.cross(move.normalized())
			var foot := pos+side*(0.115 if cursor%2 else -0.115)
			var kind := surface_kind(pos)
			if kind!="wood" and kind!="stone":
				var tint := Color("#e8c699")
				if kind=="snow":
					tint = Color("#e2f4ff")
				elif kind=="grass":
					tint = Color("#9ab441")
				for j in tier+2:
					var v := side*sin(j*2.1+cursor)*0.49+Vector3.UP*(0.82+0.16*j)-move.normalized()*0.38
					prints.append([foot,v,clock,tint])
	while not prints.is_empty() and clock-prints[0][2]>0.37:
		prints.pop_front()
	var steps := _count("Steps",mini(prints.size(),24))
	for i in steps.visible_instance_count:
		var item = prints[prints.size()-i-1]
		var t: float = clock-item[2]
		var at: Vector3 = item[0]+item[1]*t+Vector3.UP*(0.044-2.64*t*t)
		steps.set_instance_transform(i,Transform3D(Basis(Vector3.UP,t*6+i).scaled(Vector3.ONE*(1-t/0.38)),at))
		steps.set_instance_color(i,item[3])


func _process(delta: float):
	var pos: Vector3 = field.player.global_position
	visible = field.cave.darkness_at(pos)<0.25
	if not visible:
		previous = Vector3.INF
		grass.set_shader_parameter("trail",Vector3.ZERO)
		return
	clock += delta
	tier = 1 if field.budget.adaptive and field.budget.level<=1 else field.quality
	_nature(pos,delta)
	_hearth(pos)
	_steps(pos,delta)
