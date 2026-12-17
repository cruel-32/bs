extends RefCounted
## 상인과 길잡이는 부품을 정점 색상 메시 하나로 합쳐서 그린다.
const Builder := preload("res://scripts/world/scenery_lod.gd")
const Toon := preload("res://scripts/ui/toon.gd")
const SKIN := Color("#edb080")
const INK := Color("#302126")
const BRASS := Color("#efb348")
const LINEN := Color("#ffdfad")


static func place(parent: Node, at: Vector3, yaw: float, merchant: bool) -> void:
	var body := Builder.new()
	var cloth := Color("#9f3741") if merchant else Color("#215459")
	var hair := Color("#753922") if merchant else Color("#503b2a")
	var coat := CylinderMesh.new()
	coat.top_radius = 0.24
	coat.bottom_radius = 0.38
	coat.height = 0.96
	coat.radial_segments = 10
	body.append(coat,Transform3D(Basis.IDENTITY,Vector3.UP*0.87),cloth)
	body.block(Vector3(0,0.72,0.32),Vector3(0.37,0.56,0.08),LINEN if merchant else cloth)
	body.rounded(Vector3.UP*1.03,Vector3(0.34,0.095,0.34),INK)
	body.block(Vector3(0,1.04,0.35),Vector3(0.14,0.12,0.055),BRASS)
	body.rounded(Vector3.UP*1.34,Vector3(0.34,0.13,0.33),BRASS)
	body.rounded(Vector3(0,1.66,-0.07),Vector3(0.36,0.39,0.34),hair)
	body.rounded(Vector3(0,1.63,0.065),Vector3(0.305,0.31,0.29),SKIN)
	for side in [-1,1]:
		body.rounded(Vector3(0.15*side,0.22,0.04),Vector3(0.13,0.29,0.19),INK)
		body.rounded(Vector3(0.32*side,1.17,0.08),Vector3(0.131,0.21,0.16),LINEN)
		body.rounded(Vector3(0.32*side,1,0.22),Vector3(0.105,0.13,0.12),SKIN)
		body.rounded(Vector3(0.28*side,1.61,0.12),Vector3(0.07,0.19,0.12),hair)
		body.rounded(Vector3(0.119*side,1.64,0.329),Vector3(0.029,0.055,0.025),INK)
		body.rounded(Vector3(0.17*side,1.56,0.299),Vector3(0.041,0.02,0.023),Color("#db7261"))
	body.block(Vector3(0,1.51,0.317),Vector3(0.075,0.018,0.015),INK)
	body.rounded(Vector3.UP*1.91,Vector3(0.49,0.072,0.49),BRASS)
	body.rounded(Vector3.UP*2,Vector3(0.32,0.19,0.32),cloth)
	body.rounded(Vector3(0.24,2.05,0.18),Vector3(0.085,0.12,0.085),LINEN)
	body.block(Vector3(0,1.34,0.337),Vector3(0.11,0.11,0.038),Color("#35b4b3"),0,PI/4)
	for s in [-1,1]:
		body.rounded(Vector3(s*0.115,1.665,0.35),Vector3.ONE*0.012,Color.WHITE)
		body.block(Vector3(s*0.12,1.738,0.318),Vector3(0.083,0.018,0.027),hair,0,s*0.1)
		body.rounded(Vector3(s*0.16,1.805,0.247),Vector3(0.129,0.073,0.075),hair)
	if merchant:
		for i in 3:
			body.rounded(Vector3(-0.267,1.5-i*0.107,0.19),Vector3.ONE*(0.082-0.01*i),hair)
		body.rounded(Vector3(0.21,0.99,0.33),Vector3(0.083,0.106,0.079),Color("#22abb0"))
	else:
		body.block(Vector3(0,1.16,0.32),Vector3(0.081,0.47,0.038),INK,0,0.76)
		body.block(Vector3(0.216,0.95,0.267),Vector3(0.23,0.19,0.15),Color("#754126"))
	var npc := MeshInstance3D.new()
	npc.mesh = body.finish()
	npc.position = at
	npc.rotation.y = yaw
	parent.add_child(npc)
	var label := Label3D.new()
	label.text = "약초상 리아" if merchant else "길잡이 로웬"
	label.font = Toon.BODY
	label.font_size = 40
	label.pixel_size = 0.009
	label.position.y = 2.58
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.visibility_range_end = 24
	label.modulate = Toon.GOLD
	npc.add_child(label)
