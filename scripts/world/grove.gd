extends RefCounted
## 한 종당 한 표면. UV.x는 바람 가중치, UV.y는 잎 무늬 가중치.
var st := SurfaceTool.new()
var dice := RandomNumberGenerator.new()
const LEAF := ["#609531","#448743","#7a9d2e","#378454","#90a832"]


func _init(seed_value: int):
	dice.seed = seed_value
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


func point(p: Vector3, normal: Vector3, color: Color, wind: float, leaf: bool):
	st.set_normal(normal.normalized())
	st.set_color(color)
	st.set_uv(Vector2(wind,float(leaf)))
	st.add_vertex(p)


# 불규칙한 두 고리와 꼭짓점으로 수관과 잎 다발을 만든다.
func tuft(at: Vector3, r: Vector3, tint: Color, n: int, sway: float, fir := false):
	var rim := PackedVector3Array()
	var phase := dice.randf()*TAU
	for j in n:
		var a := phase+j*TAU/n
		var v := Vector3(cos(a),0,sin(a))*dice.randf_range(0.82,1.15)
		v.y = dice.randf_range(-0.47,-0.1) if j%2 else 0.0
		rim.append(v)
	for j in n:
		var a := rim[j]
		var b := rim[(j+1)%n]
		var c := Vector3(a.x*0.66,0.64,a.z*0.66)
		var d := Vector3(b.x*0.66,0.64,b.z*0.66)
		var faces := [Vector3.DOWN*0.62,b,a,a,b,Vector3.UP] if fir else [Vector3.DOWN*0.74,b,a,a,b,c,c,b,d,c,d,Vector3.UP]
		for v: Vector3 in faces:
			var light := clampf(0.80+v.y*0.35,0.48,1.15)
			point(at+v*r,v+Vector3.UP*0.44,Color(tint.r*light,tint.g*light,tint.b*light),sway*(1.0+v.y*0.4),true)


func branch(a: Vector3,b: Vector3,width: float,tip: float,col: Color,n := 6):
	var axis := (b-a).normalized()
	var side := axis.cross(Vector3.FORWARD).normalized()
	for j in n:
		var u := side.rotated(axis,j*TAU/n)
		var v := side.rotated(axis,(j+1)*TAU/n)
		for k in [0,2,1,1,2,3]:
			var normal := u if k%2==0 else v
			var p := b+normal*tip if k>=2 else a+normal*width
			point(p,normal,col.lightened(0.035*(j%3)),0,false)


func broadleaf(id: int) -> Mesh:
	var wood := Color("#754531")
	var tint := Color(LEAF[id])
	var width: float = [1.0,0.78,1.17,0.9,1.04][id]
	branch(Vector3.DOWN*0.35,Vector3(0.12,3.65,0),0.34,0.11,wood,8)
	for i in 6:
		var d := Vector3.RIGHT.rotated(Vector3.UP,i*2.4)
		branch(Vector3.UP*0.56,d*0.68-Vector3.UP*0.14,0.18,0.06,wood,4)
		var end := d*width*1.32+Vector3.UP*(3.1+i*0.18)
		branch(Vector3.UP*(1.6+i*0.21),end,0.16,0.05,wood)
		tuft(end,Vector3(width,0.94,width)*1.16,tint,9,0.72)
		tuft(end+d*width*0.72+Vector3.UP*0.26,Vector3(0.68,0.57,0.62),tint.lightened(0.07),7,1)
	tuft(Vector3(0,4.82,0),Vector3(width,1.0/width,width)*1.38,tint.lightened(0.09),11,1)
	return finish()


func pine(id: int) -> Mesh:
	branch(Vector3.DOWN*0.07,Vector3.UP*0.85,0.045,0.008,Color("#643f2e"),5)
	var count := 3+id
	for i in count:
		var t := float(i)/count
		var w := (0.34-id*0.035)*(1.0-t*0.73)
		tuft(Vector3.UP*(0.26+t*0.65),Vector3(w,0.09+0.65/count,w),Color("#195044").lightened(t*0.23),10,0.075,true)
	return finish()


func shrub(id: int) -> Mesh:
	for j in 5+id:
		var p := Vector3.RIGHT.rotated(Vector3.UP,j*2.4)*sqrt(j)*0.26
		tuft(p+Vector3.UP*0.24,Vector3(0.5,0.73-j*0.06,0.46),Color(LEAF[id]).darkened(0.1),7,0.65)
	return finish()


func flowers(id: int) -> Mesh:
	var tint := Color(["#fff5c8","#ffab21","#b599ff","#fffefc","#f07350","#62b8ec","#ff97af","#ffd44c"][id])
	for i in 5:
		var base := Vector3.RIGHT.rotated(Vector3.UP,i*2.4)*i*0.15
		var top := base+Vector3(0.05,dice.randf_range(0.29,0.54),0)
		branch(base-Vector3.UP*0.1,top,0.014,0.008,Color("#437331"),3)
		for side in [-1,1]:
			var node := base.lerp(top,0.32)
			var tip := node+Vector3(side*0.16,0.13,0.07)
			var mid := node.lerp(tip,0.5)
			for v in [node,mid+Vector3.BACK*0.05,tip,node,tip,mid+Vector3.FORWARD*0.05]:
				point(v,Vector3.UP,Color("#4b882e"),0,false)
		for j in 5+id%3:
			var d := Vector3.RIGHT.rotated(Vector3.UP,j*TAU/(5+id%3))
			var edge := d.cross(Vector3.UP)*0.044
			var peak := top+d*0.105+Vector3.UP*(0.03+0.034*(id%3))
			for p in [top,peak+edge,peak-edge]:
				point(p,Vector3.UP,Color("#ffb21b") if p==top else tint,0,false)
	return finish()


func finish() -> Mesh:
	st.index()
	return st.commit()
