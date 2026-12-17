extends RefCounted
## 원거리 마을은 정점 색을 사용해 한 표면으로 굽는다.
var surface := SurfaceTool.new()
var box := BoxMesh.new()


func _init() -> void:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func append(mesh: PrimitiveMesh, xf: Transform3D, color: Color) -> void:
	var data := mesh.get_mesh_arrays()
	var normal := xf.basis.inverse().transposed()
	for i in data[Mesh.ARRAY_INDEX]:
		surface.set_color(color)
		surface.set_normal((normal * data[Mesh.ARRAY_NORMAL][i]).normalized())
		surface.add_vertex(xf * data[Mesh.ARRAY_VERTEX][i])


func block(at: Vector3, size: Vector3, color: Color, yaw := 0.0, roll := 0.0) -> void:
	var basis := Basis.from_euler(Vector3(0,yaw,roll)) * Basis.from_scale(size)
	append(box, Transform3D(basis,at), color)


func finish() -> Mesh:
	surface.index()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	surface.set_material(mat)
	return surface.commit()


func pine() -> Mesh:
	var limb := CylinderMesh.new()
	limb.radial_segments = 7
	limb.height = 1
	limb.cap_bottom = false
	limb.top_radius = 0.025
	limb.bottom_radius = 0.05
	append(limb,Transform3D(Basis.from_scale(Vector3(1,0.56,1)),Vector3.UP*0.21),Color("#5c4030"))
	limb.top_radius = 0
	limb.bottom_radius = 0.5
	limb.cap_bottom = true
	for i in 3:
		var width := 0.62-i*0.12
		var basis := Basis(Vector3.UP,i*0.48)*Basis.from_scale(Vector3(width,0.5,width))
		append(limb,Transform3D(basis,Vector3.UP*(0.41+i*0.17)),Color("#185344").lightened(i*0.07))
	return finish()


static func silhouette() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var w := 0.31-i*0.06
		var y := -0.035 if i == 0 else 0.13+i*0.18
		for v in [Vector3(-w,y,0),Vector3(0,0.64+i*0.18,0),Vector3(w,y,0)]:
			st.set_color(Color("#205948").lightened(i*0.06))
			st.set_normal(Vector3(0,0.7,0.7).normalized())
			st.add_vertex(v)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()


func rounded(at: Vector3, radii: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 6
	mesh.rings = 2
	mesh.radius = 1
	mesh.height = 2
	append(mesh, Transform3D(Basis.from_scale(radii),at),color)


# 가장 먼 숲은 셀 전체를 한 표면으로 만든다. 교차한 두 면은 위에서
# 내려다볼 때에도 나무의 높이와 지형에 닿는 위치를 유지한다.
func forest_peak(xf: Transform3D) -> void:
	var h := xf.basis.x.length()
	var base := xf.origin - Vector3.UP * 0.4
	for axis in [Vector3.RIGHT,Vector3.BACK]:
		var edge: Vector3 = axis * h * 0.32
		for point in [base-edge,base+Vector3.UP*(h+0.4),base+edge]:
			surface.set_normal(Vector3.UP)
			surface.set_color(Color("#205948") if point.y == base.y else Color("#488068"))
			surface.add_vertex(point)
