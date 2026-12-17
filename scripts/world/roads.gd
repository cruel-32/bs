extends RefCounted
## 2m 간격으로 길 중심선까지의 거리를 저장한다. 지형과 식생, 지도에서 공유한다.
const SIZE := 2048
const PATHS := [
	[Vector2(-46,1),Vector2(-23,0),Vector2(-10,-1),Vector2(0,1),Vector2(34,12),Vector2(60,33),Vector2(80,82),Vector2(152,82),Vector2(265,108),Vector2(435,95),Vector2(672,160),Vector2(840,166),Vector2(1130,272),Vector2(1320,268),Vector2(1536,352)],
	[Vector2(-21,0),Vector2(-23,19),Vector2(-32,24),Vector2(-76,24),Vector2(-168,-56),Vector2(-330,-76),Vector2(-550,-192),Vector2(-704,-224),Vector2(-875,-244),Vector2(-1170,-407),Vector2(-1480,-480)],
	[Vector2(34,12),Vector2(58,-8),Vector2(76,-52),Vector2(92,-68),Vector2(110,-83),Vector2(105,-285),Vector2(211,-531),Vector2(224,-736),Vector2(260,-966),Vector2(381,-1260),Vector2(416,-1600)],
	[Vector2(-32,24),Vector2(-48,110),Vector2(-38,256),Vector2(-129,462),Vector2(-160,704),Vector2(-178,908),Vector2(-297,1170),Vector2(-352,1440)]
]
var pixels := PackedByteArray()


func _init() -> void:
	pixels.resize(SIZE*SIZE)
	for path in PATHS:
		for i in range(1,path.size()):
			var a: Vector2 = path[i-1]*0.5+Vector2.ONE*SIZE/2
			var b: Vector2 = path[i]*0.5+Vector2.ONE*SIZE/2
			var steps := ceili(a.distance_to(b))
			for j in steps+1:
				var center := Vector2i(a.lerp(b,float(j)/steps).floor())
				for z in range(center.y-3,center.y+4):
					for x in range(center.x-3,center.x+4):
						var p := Vector2(x+0.5,z+0.5)
						var distance := Geometry2D.get_closest_point_to_segment(p,a,b).distance_to(p)
						var index := z*SIZE+x
						pixels[index] = maxi(pixels[index],255-roundi(distance*64))


func texture() -> Texture2D:
	return ImageTexture.create_from_image(Image.create_from_data(SIZE,SIZE,false,Image.FORMAT_R8,pixels))


func contains(x: float,z: float,margin := 0.0) -> bool:
	var col := floori(x*0.5)+SIZE/2
	var row := floori(z*0.5)+SIZE/2
	if col<0 or row<0 or col>=SIZE or row>=SIZE:
		return false
	return pixels[row*SIZE+col] > 136-margin*32
