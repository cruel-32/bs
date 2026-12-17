extends SceneTree
## 원거리 인덱스의 면 방향과 인접 블록 경계, 새 거점의 도로 침범 여부 검사.
const Ground := preload("res://scripts/world/terrain.gd")
const Keep := preload("res://scripts/world/watch_keep.gd")


func _initialize() -> void:
	call_deferred("check")


func check() -> void:
	var errors := []
	var indices := Ground._distant_indices()
	var n := Ground.GROUP*Ground.TILE/Ground.FAR_STEP
	var w := n+1
	var edges := {}
	var area := 0.0
	for i in range(0,indices.size(),3):
		var v := PackedVector2Array()
		for k in 3:
			var a := indices[i+k]
			var b := indices[i+(k+1)%3]
			if a<0 or a>=w*w:
				errors.append("index")
			v.append(Vector2(a%w,a/w))
			var edge := Vector2i(mini(a,b),maxi(a,b))
			edges[edge] = edges.get(edge,0)+1
		var twice := (v[1]-v[0]).cross(v[2]-v[0])
		if twice<=0:
			errors.append("winding")
		area += twice*0.5
	var boundary := 0
	for edge in edges:
		if edges[edge]==1:
			boundary += 1
			if edge.y-edge.x not in [1,w]:
				errors.append("seam")
		elif edges[edge]!=2:
			errors.append("overlap")
	if area!=n*n or boundary!=4*n:
		errors.append("coverage")
	var field = load("res://scenes/main.tscn").instantiate()
	root.add_child(field)
	for i in Ground.REGIONS.size():
		var keep := field.get_node("Meadow/Keep%d"%i) as MeshInstance3D
		if keep.mesh.get_surface_count()!=1 or keep.get_aabb().end.y<Keep.HEIGHTS[i]:
			errors.append("tower")
		for x in range(-3,4):
			for z in range(-9,10):
				var p := keep.transform*Vector3(x,0,z)
				if field.terrain.roads.contains(p.x,p.z):
					errors.append(["road",i])
	print("Horizon ",indices.size()/3," triangles, ",boundary," edge segments, errors ",errors)
	quit(int(not errors.is_empty()))
