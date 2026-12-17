extends SceneTree
const Grove := preload("res://scripts/world/grove.gd")


func _initialize() -> void:
	var failed := false
	for group in [["broadleaf",5],["pine",3],["shrub",5],["flowers",8]]:
		for i in group[1]:
			var mesh: Mesh = Grove.new(702+i).call(group[0],i)
			var arrays := mesh.surface_get_arrays(0)
			var n: int = arrays[Mesh.ARRAY_VERTEX].size()
			var bounds := mesh.get_aabb()
			if mesh.get_surface_count()!=1 or not bounds.is_finite() or bounds.size.y<=0:
				failed = true
			for channel in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV]:
				if arrays[channel].size()!=n:
					failed = true
			for idx in arrays[Mesh.ARRAY_INDEX]:
				if idx<0 or idx>=n:
					failed = true
	print("Grove mesh checks ", "failed" if failed else "passed")
	quit(int(failed))
