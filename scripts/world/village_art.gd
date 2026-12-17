extends "res://scripts/world/scenery_lod.gd"
## 집 한 채의 부재를 로컬 공간에서 한 표면에 합친다.
const DARK := Color("#39251f")
const PLANK := Color("#815132")
const HONEY := Color("#fdc04a")
const IRON := Color("#343044")
const IVORY := Color("#ffedb6")
const GREEN := Color("#337561")
const RUST := Color("#a33934")
const LILAC := Color("#695480")
const BRICK := Color("#816457")
const STONE := Color("#857e88")
const ASH := Color("#625a53")


func part(x,y,z,w,h,d,color: Color,roll: float,roof: Color,wall: Color) -> void:
	var kind := 0
	if color==DARK or color==PLANK:
		kind = 1
	elif color==wall:
		kind = 2
	elif color==roof:
		kind = 3
	elif color==STONE or color==ASH:
		kind = 4
	surface.set_uv2(Vector2(kind,0))
	block(Vector3(x,y,z),Vector3(w,h,d),color,0,roll)


func gable(eaves: float, face: float, wall: Color) -> void:
	# 처마 안쪽 삼각 벽 두 장. 경사면과 바닥은 지붕과 본체가 덮는다.
	surface.set_uv2(Vector2(2,0))
	for side in [-1,1]:
		for point in [Vector2(-3*side,0),Vector2(0,3.6),Vector2(3*side,0)]:
			surface.set_normal(Vector3.BACK*side)
			surface.set_color(wall)
			surface.add_vertex(Vector3(point.x,eaves+point.y,face*side))


func facade(eaves: float, service: String) -> void:
	var accent := GREEN
	match service:
		"바람꽃 여관": accent = RUST
		"모루 대장간": accent = IRON
		"별빛 잡화점": accent = LILAC
	surface.set_uv2(Vector2.ZERO)
	for s in [-1,1]:
		# 입구에서 보이는 측벽의 창과 가새.
		for z in [-0.65,0.65]:
			block(Vector3(3.06*s,1.79,z),Vector3(0.16,1.41,1.04),DARK)
			block(Vector3(3.16*s,1.8,z),Vector3(0.07,1.13,0.81),HONEY)
			block(Vector3(3.2*s,1.8,z),Vector3(0.07,1.16,0.08),DARK)
			block(Vector3(3.2*s,1.95,z),Vector3(0.07,0.08,0.88),DARK)
		block(Vector3(s*3.19,1.04,0),Vector3(0.4,0.18,2.6),PLANK)
		block(Vector3(s*3.24,1.17,0),Vector3(0.32,0.18,2.35),GREEN)
		for i in 7:
			var p := Vector3(3.29*s,1.29,i*0.33-0.99)
			block(p,Vector3(0.17,0.16,0.16),HONEY if i%2 else RUST,0.63,0.57)
		for y in [1.34,2.22]:
			for x in [1.17,2.59]:
				block(Vector3(s*x,y,2.70),Vector3(0.34,0.085,0.05),IRON)
		block(Vector3(s*0.82,2.52,2.94),Vector3(0.12,0.16,1.07),DARK)
		block(Vector3(s*0.82,2.33,3.22),Vector3(0.06,0.41,0.06),IRON)
		block(Vector3(s*0.77,2.86,3.02),Vector3(0.14,0.3,1.07),DARK)
		block(Vector3(s*0.87,2.06,3.24),Vector3(0.1,0.11,0.13),HONEY)
	# 현관 앞 디딤돌
	surface.set_uv2(Vector2(4,0))
	for i in 3:
		block(Vector3(0,0.014,3.02+0.57*i),Vector3(1.86,0.061,0.535),STONE,0.014*(i-1))
	surface.set_uv2(Vector2.ZERO)
	# 작은 지붕과 현관 표식
	for i in 9:
		block(Vector3((i-4)*0.25,2.78,3.07),Vector3(0.25,0.16,1.17),accent if i%2==0 else IVORY)
	block(Vector3(0,2.19,3.23),Vector3(2.04,0.64,0.12),DARK)
	block(Vector3(0,2.19,3.30),Vector3(1.92,0.52,0.045),accent)
	if service.is_empty():
		for i in 3:
			block(Vector3((i-1)*0.47,2.19,3.34),Vector3(0.22,0.22,0.05),HONEY,0,PI/4)
	# 지붕에 올린 벽돌 굴뚝과 금속 테
	for i in 2:
		block(Vector3(-1.75,eaves+3.2+i*0.85,-1.2),Vector3(0.91,0.13,0.91),BRICK)
	block(Vector3(-1.75,eaves+4.47,-1.2),Vector3(0.69,0.05,0.69),IRON)
	if service=="모루 대장간":
		forge()
	elif service=="별빛 잡화점":
		crate(Vector3(-2,0,3.27))
		crate(Vector3(-2,0.76,3.27))
		barrel(Vector3(2.15,0,3.33))
	elif service=="바람꽃 여관":
		barrel(Vector3(-2.4,0,3.24))
		barrel(Vector3(-1.45,0,3.24))
		block(Vector3(2,0.5,3.2),Vector3(1.86,0.16,0.57),PLANK)
		for side in [-1,1]:
			block(Vector3(2+side*0.67,0.24,3.2),Vector3(0.16,0.5,0.47),DARK)
	else:
		for i in 6:
			log_piece(Vector3(-2.1+(i%3)*0.3,0.15+floori(i/3.0)*0.28,3.03))


func cylinder(at: Vector3, radius: float, h: float, c: Color, rotation := Vector3.ZERO) -> void:
	var m := CylinderMesh.new()
	m.radial_segments = 10
	m.height = h
	m.top_radius = radius
	m.bottom_radius = radius
	append(m,Transform3D(Basis.from_euler(rotation),at),c)


func log_piece(p: Vector3):
	cylinder(p,0.15,0.81,DARK,Vector3(PI/2,0,0))
	cylinder(p+Vector3.BACK*0.41,0.12,0.02,Color("#c68b51"),Vector3(PI/2,0,0))


func barrel(p: Vector3):
	cylinder(p+Vector3.UP*0.51,0.41,1.02,PLANK)
	for h in [0.13,0.86]:
		cylinder(p+Vector3.UP*h,0.44,0.1,IRON)
	cylinder(p+Vector3.UP*1.02,0.36,0.02,Color("#b97a42"))


func crate(p: Vector3):
	block(p+Vector3.UP*0.38,Vector3(0.8,0.76,0.8),PLANK)
	for y in [0.08,0.67]:
		block(p+Vector3.UP*y,Vector3(0.87,0.12,0.87),DARK)
	block(p+Vector3(0,0.38,0.42),Vector3(0.84,0.1,0.08),Color("#c08c4e"),0,0.68)


func forge():
	surface.set_uv2(Vector2(4,0))
	block(Vector3(-1.98,0.77,3.24),Vector3(1.65,1.54,1.26),ASH)
	block(Vector3(-1.98,2.03,3.14),Vector3(0.92,1.04,0.86),BRICK)
	surface.set_uv2(Vector2.ZERO)
	block(Vector3(-1.98,0.95,3.89),Vector3(1.19,0.83,0.08),IRON)
	block(Vector3(-1.98,0.56,3.95),Vector3(1.36,0.13,0.39),DARK)
	for i in 7:
		var flame := Vector3(-2.4+i*0.14,0.79,3.98)
		rounded(flame,Vector3(0.13,0.15+0.16*(i%3),0.1),HONEY if i%2 else Color("#fe611e"))
		block(flame+Vector3(0,-0.07,0.14),Vector3(0.035,0.34,0.045),IRON)
	block(Vector3(-1.98,0.76,4.12),Vector3(1.23,0.042,0.04),IRON)
	cylinder(Vector3(1.95,0.36,3.4),0.41,0.72,DARK)
	block(Vector3(1.95,0.89,3.4),Vector3(0.5,0.41,0.43),IRON)
	block(Vector3(1.95,1.13,3.4),Vector3(1.14,0.22,0.58),Color("#534f63"))


func market():
	surface.set_uv2(Vector2.ZERO)
	block(Vector3(0,0.5,0),Vector3(1.6,1,4),DARK)
	for i in 13:
		block(Vector3(0.81,0.51,(i-6)*0.3),Vector3(0.06,0.81,0.28),PLANK)
	for side in [-1,1]:
		for x in [-0.7,0.7]:
			block(Vector3(x,1.45,side*1.88),Vector3(0.14,2.9,0.14),DARK)
		block(Vector3(0,1.31,side*1.88),Vector3(1.56,0.11,0.12),PLANK)
		rounded(Vector3(0.97,2,side*1.87),Vector3(0.15,0.21,0.15),HONEY)
		block(Vector3(0.97,2.32,side*1.87),Vector3(0.04,0.34,0.04),DARK)
	block(Vector3(-0.74,1.56,0),Vector3(0.46,0.08,3.76),PLANK)
	for i in 9:
		var c := RUST if i%2 else IVORY
		var z := (i-4)*0.5
		block(Vector3(0,2.93,z),Vector3(2.7,0.12,0.5),c,0,-0.22)
		block(Vector3(1.29,2.49,z),Vector3(0.09,0.31,0.5),c)
		rounded(Vector3(1.29,2.35,z),Vector3(0.052,0.17,0.25),c)
		if i==0 or i==8:
			continue
		for j in 2:
			var p := Vector3(-0.63+j*1.14,1.74-j*0.59,z)
			var glass: Color = [RUST,GREEN,LILAC,Color("#20a7bd")][(i+j)%4]
			rounded(p,Vector3(0.145,0.16,0.145),glass)
			cylinder(p+Vector3.UP*0.16,0.059,0.12,HONEY)
			rounded(p+Vector3(0.119,0.043,0.034),Vector3.ONE*0.037,IVORY)
		for j in 3:
			var leaf := Vector3(0.11,1.17,z)
			block(leaf,Vector3(0.07,0.43,0.07),GREEN,0,(j-1)*0.53)
	crate(Vector3(-0.17,0,-2.54))
	barrel(Vector3(0.76,0,-2.45))


func cart():
	surface.set_uv2(Vector2.ZERO)
	block(Vector3.UP*0.64,Vector3(1.5,0.15,2.18),DARK)
	for s in [-1,1]:
		for j in 3:
			block(Vector3(s*0.72,0.8+0.18*j,0),Vector3(0.12,0.15,2.23),PLANK)
			block(Vector3(0,0.8+0.18*j,s*1.04),Vector3(1.42,0.15,0.09),PLANK)
		block(Vector3(s*0.44,0.53,1.62),Vector3(0.1,0.13,1.72),DARK)
		var hub := Vector3(s*0.91,0.61,0)
		cylinder(hub,0.15,0.32,IRON,Vector3(0,0,PI/2))
		for i in 12:
			var a := i*TAU/12
			var basis := Basis(Vector3.RIGHT,a)
			var rim := Transform3D(basis*Basis.from_scale(Vector3(0.15,0.1,0.32)),hub+basis.y*0.56)
			append(box,rim,DARK)
			block(hub+basis.y*0.28,Vector3(0.07,0.55,0.07),PLANK,PI/2,a)
	crate(Vector3(0,0.71,-0.49))
	barrel(Vector3(0,0.71,0.46))
