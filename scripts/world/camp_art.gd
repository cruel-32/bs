extends RefCounted
## 공통 실루엣을 남겨 두고 가까운 장식만 거리별로 끈다.
const Builder := preload("res://scripts/world/scenery_lod.gd")
const OAK := Color("#623429")
const HEMP := Color("#e7b96c")
const LINEN := Color("#ffdf9a")
const INK := Color("#341d28")
var shell := Builder.new()
var trim := Builder.new()


func _beam(batch, a: Vector3, b: Vector3, width: float, tint: Color):
	var basis := Basis(Quaternion(Vector3.UP,(b-a).normalized()))
	batch.append(batch.box,Transform3D(basis*Basis.from_scale(Vector3(width,a.distance_to(b),width)),(a+b)*0.5),tint)


func _cloth(a: Vector3,b: Vector3,c: Vector3,tint: Color):
	var normal := (c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		shell.surface.set_normal(normal)
		shell.surface.set_color(tint)
		shell.surface.add_vertex(p)


func tent(at: Vector3, i: int):
	var h := 3.65 if i==1 else 3.05
	var cloth := Color("#b32f34") if i==1 else Color("#276578")
	var peak := at+Vector3(0,h,2)
	var rear := peak-Vector3.BACK*4
	_beam(shell,rear-Vector3.BACK*0.25,peak+Vector3.BACK*0.35,0.14,OAK)
	for s in [-1,1]:
		var foot := at+Vector3(2.12*s,-0.06,2)
		var back := foot-Vector3.BACK*4
		for j in 5:
			var a := Vector3.FORWARD*j*0.8
			var b := a+Vector3.FORWARD*0.8
			var tint := LINEN if j==0 or j==4 else cloth.lightened(0.08*(j%2))
			_cloth(peak+a,foot+a,foot+b,tint)
			_cloth(peak+a,foot+b,peak+b,tint)
		_cloth(rear,back,at+Vector3(0,-0.06,-2),cloth)
		var door := peak-Vector3.UP*(h-2.02)
		var corner := at+Vector3(0.86*s,-0.06,2)
		_cloth(peak,foot,door,cloth)
		_cloth(door,foot,corner,cloth.lightened(0.16))
		_cloth(door,corner,at+Vector3(0,-0.06,2),INK)
		_beam(shell,peak,foot,0.115,OAK)
		_beam(trim,door,corner,0.075,HEMP)
		_beam(trim,foot,back,0.12,OAK)
		var peg := foot+Vector3(0.24*s,0.26,0.78)
		_beam(trim,peg,peg-Vector3.UP*0.27,0.105,OAK)
		_beam(trim,peg,peak.lerp(foot,0.44),0.038,HEMP)
		var mark := peak+Vector3(0,-0.34 if i!=1 else -0.74,0.04)
		_beam(trim,mark,mark+Vector3(0.22*s,-0.29,0),0.065,LINEN)
		_beam(trim,mark+Vector3(0.22*s,-0.29,0),mark-Vector3.UP*0.58,0.065,LINEN)
	if i==1:
		_beam(shell,peak,peak+Vector3.UP*1.22,0.09,OAK)
		_cloth(peak+Vector3.UP*1.21,peak+Vector3(1.35,0.92,0),peak+Vector3.UP*0.59,cloth)
	else:
		var box := at+Vector3(1.47*(i-1),0.36,2.42)
		trim.block(box,Vector3(0.88,0.72,0.72),Color("#a56439"))
		for y in [-0.27,0.27]:
			trim.block(box+Vector3.UP*y,Vector3(0.92,0.1,0.76),OAK)
		_beam(trim,box+Vector3(-0.4,-0.26,0.37),box+Vector3(0.4,0.26,0.37),0.09,HEMP)


func install(parent: Node3D, base: Vector3):
	for i in 11:
		var a := TAU*i/11
		trim.rounded(Vector3(sin(a),0.13,cos(a)),Vector3(0.34,0.21+0.06*sin(i*3),0.34),Color("#635760").lightened((i%3)*0.13))
	for i in 4:
		var d := Vector3(cos(i*0.78),0,sin(i*0.78))*0.74
		var center := Vector3.UP*(0.11+i*0.05)
		_beam(trim,center-d,center+d,0.17,OAK)
	for batch in [shell,trim]:
		var view := MeshInstance3D.new()
		view.name = "CampCanvas" if batch==shell else "CampDetails"
		view.mesh = batch.finish()
		view.position = base
		if batch==shell:
			view.mesh.surface_get_material(0).cull_mode = BaseMaterial3D.CULL_DISABLED
		else:
			view.visibility_range_end = 76
			view.visibility_range_end_margin = 6
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(view)
