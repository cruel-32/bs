extends "res://scripts/world/scenery_lod.gd"
## 주도로 옆 거점. 원경과 근경이 같은 외곽선을 사용한다.
const STONE := Color("#90828a")
const IVORY := Color("#dfc49b")
const DARK := Color("#403144")
const GOLD := Color("#e7aa42")
const ROOFS := ["#335797","#a54629","#266e78","#b55229"]
const HEIGHTS := [20.0,16.0,24.0,17.0]
const YAW := [-PI/2,PI/2,0.0,PI]
const OFFSET := [Vector3(0,0,11.5),Vector3(0,0,11.5),Vector3(-13,0,2),Vector3(-13,0,2)]


func taper(at: Vector3, radius: float, h: float, top: float, color: Color, sides := 8):
	var m := CylinderMesh.new()
	m.radial_segments = sides
	m.height = h
	m.bottom_radius = radius
	m.top_radius = top
	append(m,Transform3D(Basis(Vector3.UP,PI/4 if sides==4 else 0.0),at+Vector3.UP*h*0.5),color)


func build(id: int) -> Mesh:
	var roof := Color(ROOFS[id])
	var h: float = HEIGHTS[id]
	var wall := STONE if id==2 else IVORY
	# 기초를 경사면 아래로 연장한다.
	block(Vector3.UP*(h-6)*0.5,Vector3(6,h+6,6),wall)
	for y in [1,h*0.45,h-0.4]:
		block(Vector3.UP*y,Vector3(6.48,0.66,6.48),DARK)
	for side in [-1,1]:
		block(Vector3(side*2.9,(h-5)/2,0),Vector3(0.46,h+5,6.2),STONE)
		for y in [h*0.32,h*0.66,h*0.86]:
			for f in [-1,1]:
				block(Vector3(1.65*side,y,f*3.05),Vector3(0.66,1.96,0.13),DARK)
				block(Vector3(3.05*f,y,1.65*side),Vector3(0.13,1.96,0.66),DARK)
		block(Vector3(0,h*0.61,side*3.14),Vector3(1.72,6,0.14),roof)
		block(Vector3(0,h*0.62,side*3.24),Vector3(0.91,0.91,0.1),GOLD,0,PI/4)
		var wing := Vector3(0,0,side*5.85)
		var wh: float = [13.0,6.0,15.0,9.0][id]
		block(wing+Vector3.UP*(wh-6)/2,Vector3(5.4,wh+6,5.6),STONE)
		block(wing+Vector3.UP*wh,Vector3(5.85,0.7,6),DARK)
		taper(wing+Vector3.UP*wh,4.6,wh*0.52,0.14,roof,4)
		for f in [-1,1]:
			block(wing+Vector3(f*2.72,wh*0.63,0),Vector3(0.15,1.77,0.65),DARK)
	# 출입문과 아치
	block(Vector3(0,2,8.7),Vector3(2.6,4.0,0.24),DARK)
	block(Vector3(0,3.77,8.7),Vector3(1.86,1.86,0.23),DARK,0,PI/4)
	for i in 7:
		block(Vector3((i-3)*0.31,1.82,8.85),Vector3(0.28,3.64,0.14),Color("#7e4a33"))
	var top := Vector3.UP*h
	match id:
		0:
			for x in [-1,1]:
				for z in [-1,1]:
					var foot := top+Vector3(2.85*x,-3,2.85*z)
					taper(foot,1.26,6,1.28,STONE)
					taper(foot+Vector3.UP*6,1.65,4,0,roof)
			taper(top,4.6,9,0.15,roof)
			block(top+Vector3.UP*10,Vector3(0.15,4,0.15),DARK)
			block(top+Vector3(1.85,11,0),Vector3(3.8,1.65,0.12),Color("#b32834"))
		1:
			taper(top,5,5,0.3,roof)
			var hub := top+Vector3(0,0,9.6)
			block(top+Vector3(0,0,6),Vector3(0.5,0.5,8),DARK)
			for i in 4:
				var a := 0.55+i*PI/2
				var axes := Basis(Vector3.BACK,a)
				block(hub+axes.y*5.6,Vector3(0.38,11.4,0.46),DARK,0,a)
				block(hub+axes.y*7.1+axes.x*1.17,Vector3(2,8.1,0.21),IVORY,0,a)
				for j in 4:
					block(hub+axes.y*(4+j*2)+axes.x*1.1+Vector3.BACK*0.13,Vector3(2.2,0.14,0.13),roof,0,a)
			rounded(hub,Vector3.ONE*1.2,GOLD)
		2:
			taper(top,5.1,14,0.08,roof,6)
			for side in [-1,1]:
				var spire := top+Vector3(side*2.92,-6,0)
				taper(spire,1.45,8,1.1,IVORY)
				taper(spire+Vector3.UP*8,1.7,6,0,Color("#78b8ca"))
			block(top+Vector3.UP*14,Vector3(1.68,1.68,1.68),GOLD,0,PI/4)
		3:
			taper(top,4.88,1.2,4.88,GOLD,12)
			rounded(top+Vector3.UP,Vector3(5,5.5,5),roof)
			taper(top+Vector3.UP*5.4,1.35,3.5,0.06,GOLD)
			rounded(top+Vector3.UP*9,Vector3.ONE*0.84,GOLD)
	return finish()
