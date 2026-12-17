extends RefCounted
## 원형으로 노이즈를 읽어 경도 경계에서도 산줄기가 이어지도록 한다.
const WIDTH := 2048
const FAR := [0.0,600.0,700.0,920.0]


static func panorama() -> ImageTexture:
	var image := Image.create(WIDTH,1,false,Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 7429
	noise.frequency = 1.0
	noise.fractal_octaves = 4
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	for i in WIDTH:
		var dir := Vector2.from_angle((i+0.5)*TAU/WIDTH)
		var north := smoothstep(-0.3,0.97,-dir.y)
		var crest := 0.123+0.073*north+0.079*noise.get_noise_2dv(dir*2.6)
		var mid := 0.075+0.041*noise.get_noise_2dv(dir*4+Vector2(5,9))
		var low := 0.037+0.022*noise.get_noise_2dv(dir*7)
		var face := noise.get_noise_2dv(dir*2.6+dir.orthogonal()*0.12)
		image.set_pixel(i,0,Color(crest,mid,low,0.5+0.48*face))
	return ImageTexture.create_from_image(image)
