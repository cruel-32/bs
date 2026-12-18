extends Node3D
## 필드 (scenes/main.tscn 의 루트)
## 하늘·조명·지형·풀·나무·바위·유적을 만들고 플레이어를 세운다.
## 배경 그래픽은 Small Party World(spw) 의 world.gd 를 그대로 가져와 게임/온라인 연결만 걷어냈다.

const Procedural := preload("res://scripts/world/procedural.gd")
const TERRAIN_SCRIPT := preload("res://scripts/world/terrain.gd")
const Lineup := preload("res://scripts/world/hero_lineup.gd")
const GRASS_SCRIPT := preload("res://scripts/world/grass.gd")
const CAVE_SCRIPT := preload("res://scripts/world/cave.gd")
const Toon := preload("res://scripts/world/toon.gd")
const GOBLIN_SCRIPT := preload("res://scripts/combat/goblin.gd")
const SLINGER_SCRIPT := preload("res://scripts/combat/goblin_slinger.gd")
const OGRE_SCRIPT := preload("res://scripts/combat/ogre.gd")
const PLAYER_SCRIPT := preload("res://scripts/player/player.gd")
const Horizon := preload("res://scripts/world/horizon.gd")
const SKY_SHADER := preload("res://shaders/sky.gdshader")
const TERRAIN_SHADER := preload("res://shaders/terrain.gdshader")
const GRASS_SHADER := preload("res://shaders/grass.gdshader")

const GRASS_A := Color(0.19, 0.43, 0.23)
const GRASS_B := Color(0.46, 0.63, 0.23)

## 그래픽 품질 3 높음 · 2 보통 · 1 낮음 (환경 변수 AA_QUALITY 로 바꿀 수 있음, 기본: PC 3 / 웹·모바일 2)
var quality := 3
var budget := preload("res://scripts/world/frame_budget.gd").new()
var stream_ms := 0.0
var grass_deferred := false

@export var grass_density := 2.5     # m²당 풀 덩어리 수 (덩어리 = 3가닥)
@export var grass_radius := 90.0     # 풀은 80m 밖에서 안 그려지므로 그 너머는 심지 않음
@export var tree_count := 55
@export var rock_count := 35
@export var arena_half := 18.0       # 중앙 평지 반폭

## 나무·바위·유적 충돌 층: 캐릭터는 부딪히지만 카메라는 막지 않음 (카메라를 가리면 비쳐 보이게 처리)
const PROPS_LAYER := 2
const SCENERY_MARGIN := 4.0          # 평지 바깥 이만큼부터 나무/바위 배치
const CAVE_POS := Vector2(0.0, -55.0)  # 동굴 언덕 중심 (x, z). 입구(z≈-24)는 +Z(시작 지점) 쪽

## 동굴 안(어둠 1)에서의 화면 조명. 밖(0)은 _build_environment 에서 정한 값.
## 해는 그대로 두고(입구로 들어오는 햇빛·밖 풍경은 밝게) 그림자 속 채움빛(shadow_fill)과 주변광을 없앤다.
## 하늘 주변광 비율. (ambient_light_energy 는 하늘 주변광 밝기를 바꾸지 못해서 sky_contribution 으로 줄인다)
const CAVE_SKY_AMBIENT := 0.03
const CAVE_EXPOSURE := 0.9
const CAVE_FOG_COLOR := Color(0.03, 0.04, 0.06)
const CAVE_FOG_DENSITY := 0.02

var bag := preload("res://scripts/world/trade.gd").new()
var patrols := preload("res://scripts/world/patrols.gd").new()
var meadow: Node
var ambience := preload("res://scripts/world/ambience.gd").new()
var grass: Node
var terrain: Node
var cave: Node3D
var env: Environment
var sun: DirectionalLight3D
var _outside := {}                     # 동굴 밖 조명 값 (되돌릴 때 씀)
var _darkness := 0.0
var player: CharacterBody3D
const Grove := preload("res://scripts/world/grove.gd")
var vegetation := ShaderMaterial.new()
var canopy: ShaderMaterial
var trees: Array[Mesh] = []
var shrubs: Array[Mesh] = []
var contact := Image.create(512,512,false,Image.FORMAT_R8)
var ground_mat: ShaderMaterial
var _scenery_groups := {}
var noise_tex: NoiseTexture2D
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	quality = _pick_quality()
	Toon.outline_enabled = quality >= 2
	if quality <= 2:
		grass_density = minf(grass_density, 1.0 if quality >= 2 else 0.5)
		grass_radius = minf(grass_radius, 60.0 if quality >= 2 else 40.0)
	rng.seed = 20261214
	_setup_input()
	noise_tex = _make_noise_texture(512, 0.012, 3, 7)
	_build_environment()
	cave = CAVE_SCRIPT.new()
	cave.name = "Cave"
	cave.position = Vector3(CAVE_POS.x, 0.0, CAVE_POS.y)
	_build_terrain()
	_build_grass()
	_apply_low_spec()
	budget.configure(OS.has_feature("mobile") and not OS.has_environment("AA_QUALITY"),quality)
	budget.apply(get_viewport(),sun)
	_scatter_trees()
	_scatter_rocks()
	ground_mat.set_shader_parameter("contact_map",ImageTexture.create_from_image(contact))
	contact = null
	_build_ruins()
	add_child(cave)
	cave.build()
	_spawn_player()
	meadow = preload("res://scripts/world/meadow.gd").new()
	meadow.name = "Meadow"
	add_child(meadow)
	ambience.name = "Ambience"
	add_child(ambience)
	var lineup := Lineup.new()
	lineup.name = "HeroLineup"
	add_child(lineup)


func _pick_quality() -> int:
	var env := OS.get_environment("AA_QUALITY")
	if env.is_valid_int():
		return clampi(env.to_int(), 1, 3)
	if OS.has_feature("web") or OS.has_feature("mobile"):
		return 2
	return 3


# ---------------------------------------------------------------- 입력
func _setup_input() -> void:
	_add_key_action(&"move_forward", [KEY_W, KEY_UP])
	_add_key_action(&"move_back", [KEY_S, KEY_DOWN])
	_add_key_action(&"move_left", [KEY_A, KEY_LEFT])
	_add_key_action(&"move_right", [KEY_D, KEY_RIGHT])
	_add_key_action(&"attack", [KEY_J])
	_add_key_action(&"guard", [KEY_SPACE])
	_add_key_action(&"dash", [KEY_SHIFT])   # 12-18 기획: 점프 대신 대시 (docs/design/09_조작.md 9.4)
	_add_key_action(&"talk", [KEY_T])
	_add_key_action(&"outfit", [KEY_O])
	# 숫자 1~3 은 아이템 칸 (예정). 감정표현 키는 없음 (스토리 연출에서만 player.emote 를 부름)


func _add_key_action(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _in_arena_zone(x: float, z: float, margin: float) -> bool:
	if terrain.roads.contains(x,z,3) or Vector2(x,z).distance_to(TERRAIN_SCRIPT.LAKE)<42 or cave.blocks(x, z) or Vector2(x,z).distance_to(TERRAIN_SCRIPT.VILLAGE) < 24:
		return true   # 동굴 언덕과 입구 앞은 비워 둠
	return absf(x) < arena_half + margin and absf(z) < arena_half + margin


func _make_noise_texture(px: int, freq: float, octaves: int, seed_value: int) -> NoiseTexture2D:
	var fn := FastNoiseLite.new()
	fn.seed = seed_value
	fn.frequency = freq
	fn.fractal_octaves = octaves
	var tex := NoiseTexture2D.new()
	tex.width = px
	tex.height = px
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = fn
	return tex


# ---------------------------------------------------------------- 하늘 / 조명
func _build_environment() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky_mat.set_shader_parameter("ridges",Horizon.panorama())
	sky_mat.set_shader_parameter("linear_sky",RenderingServer.get_current_rendering_method()!="gl_compatibility")
	sky_mat.set_shader_parameter("cloud_noise", _make_noise_texture(512, 0.006, 5, 99))

	var sky := Sky.new()
	sky.sky_material = sky_mat

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.29
	env.ambient_light_color = Color(0.0, 0.0, 0.0)   # 동굴 안에서 하늘 주변광을 줄이면 남는 색 (검정)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0

	# 대기 원근: 멀리 있는 산이 푸르게 바래 보이게
	env.fog_enabled = true
	env.fog_light_color = Color(0.70, 0.80, 0.93)
	env.fog_density = 0.00145
	env.fog_aerial_perspective = 0.30
	env.fog_sky_affect = 0.25
	env.fog_height = 2.0
	env.fog_height_density = 0.0025

	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.3

	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.03

	# Forward+ 전용 효과 (Compatibility 렌더러에선 지원 안 됨)
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		env.ssao_enabled = true
		env.ssao_radius = 1.5
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0025   # 하얀 볼류메트릭 안개가 화면 전체를 흐리게 해서 줄임
		env.volumetric_fog_albedo = Color(0.95, 0.97, 1.0)
		env.volumetric_fog_anisotropy = 0.3
		env.volumetric_fog_length = 120.0

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-38.0, -40.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 0.78
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_fade_start = 0.76
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.2
	add_child(sun)
	_remember_outside()


func _remember_outside() -> void:
	_outside = {
		"sky_ambient": env.ambient_light_sky_contribution, "exposure": env.tonemap_exposure,
		"fog_color": env.fog_light_color, "fog_density": env.fog_density,
		"fog_sky": env.fog_sky_affect, "vfog": env.volumetric_fog_density,
		"aerial": env.fog_aerial_perspective,
	}


# ---------------------------------------------------------------- 동굴 안 어둠
## 카메라가 동굴 안으로 들어갈수록 주변광·그림자 채움빛·노출을 낮추고 어두운 안개를 깐다.
## 동굴 벽 그림자만으로는 하늘 주변광과 툰 셰이더의 그림자 채움빛이 남아 충분히 어둡지 않다.
## 입구 구간은 해가 직접 비추는 바닥 + 남은 채움빛으로 조금 밝고, 굽은 통로는 깜깜, 안쪽 방은 등불(점광원)만으로 밝다.
func _process(delta: float) -> void:
	if player == null or cave == null:
		return
	var started := Time.get_ticks_usec()
	terrain.stream(player.global_position, player.velocity)
	# 지형 설치와 풀 생성을 분산하되 풀은 연속 두 프레임 미루지 않는다.
	grass_deferred = quality <= 2 and not grass_deferred and (terrain.installed_this_frame or Time.get_ticks_usec()-started > 1500)
	grass.stream(player.global_position,not grass_deferred)
	meadow.stream_regions(player.global_position+player.velocity.limit_length(8))
	patrols.stream(self,Vector2(player.position.x,player.position.z),delta)
	stream_ms = (Time.get_ticks_usec()-started)/1000.0
	var target: float = cave.darkness_at(player.camera.global_position)
	# 눈이 적응하듯 부드럽게 (약 0.4초)
	_darkness = move_toward(_darkness, target, delta * 2.5) if absf(target - _darkness) < 0.3 \
			else lerpf(_darkness, target, minf(1.0, delta * 6.0))
	_apply_darkness(_darkness)


func _apply_darkness(t: float) -> void:
	env.ambient_light_sky_contribution = lerpf(_outside.sky_ambient, CAVE_SKY_AMBIENT, t)
	RenderingServer.global_shader_parameter_set(&"shadow_fill", 1.0 - t)
	env.tonemap_exposure = lerpf(_outside.exposure, CAVE_EXPOSURE, t)
	# 안개: 색은 먼저 어두워지고(밝은 안개가 통로를 뿌옇게 덮지 않게) 짙기는 나중에 짙어짐.
	# 대기 원근은 하늘빛을 안개색으로 쓰므로 동굴 안에선 끔 (안 끄면 방이 파랗게 밝아짐)
	env.fog_light_color = (_outside.fog_color as Color).lerp(CAVE_FOG_COLOR, sqrt(t))
	env.fog_density = lerpf(_outside.fog_density, CAVE_FOG_DENSITY, t * t)
	env.fog_aerial_perspective = lerpf(_outside.aerial, 0.0, sqrt(t))
	env.fog_sky_affect = lerpf(_outside.fog_sky, 0.0, t)
	env.volumetric_fog_density = lerpf(_outside.vfog, 0.0, t)


# ---------------------------------------------------------------- 지형 / 풀
func _build_terrain() -> void:
	var mat := ShaderMaterial.new()
	ground_mat = mat
	mat.shader = TERRAIN_SHADER
	mat.set_shader_parameter("noise_tex", noise_tex)
	mat.set_shader_parameter("grass_a", GRASS_A)
	mat.set_shader_parameter("grass_b", GRASS_B)
	mat.set_shader_parameter("shade_softness", 0.25)
	mat.set_shader_parameter("rim_strength", 0.0)
	mat.set_shader_parameter("snow_height", 36.0)

	terrain = TERRAIN_SCRIPT.new()
	terrain.name = "Terrain"
	terrain.flat_half = arena_half + 4.0
	terrain.flat_spots.append_array(cave.flat_spots())
	add_child(terrain)
	mat.set_shader_parameter("roads",terrain.roads.texture())
	mat.set_shader_parameter("lake_center",TERRAIN_SCRIPT.LAKE)
	mat.set_shader_parameter("horizon_end",Horizon.FAR[quality])
	terrain.generate(mat)


func _build_grass() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = GRASS_SHADER
	mat.set_shader_parameter("noise_tex", noise_tex)
	mat.set_shader_parameter("grass_a", GRASS_A)
	mat.set_shader_parameter("grass_b", GRASS_B)
	mat.set_shader_parameter("tip_color", Color(0.53, 0.66, 0.24))
	mat.set_shader_parameter("rim_strength", 0.0)
	mat.set_shader_parameter("shade_softness", 0.25)

	grass = GRASS_SCRIPT.new()
	grass.name = "Grass"
	add_child(grass)
	# lawn_half 를 주지 않음: spw 는 낙석 표시 때문에 중앙 풀을 깎았지만 여기선 필드 전체에 풀
	var holes: Array[Vector3] = cave.grass_holes()
	for i in Lineup.MODELS.size():
		var point := Lineup.location(i)
		holes.append(Vector3(point.x,point.z,0.75))
	grass.generate(terrain, mat, grass_density, grass_radius, holes)


# ---------------------------------------------------------------- 나무 / 바위 / 유적
func _ground_point(x: float, z: float) -> Vector3:
	return Vector3(x, terrain.get_height(x, z), z)


func _stamp(pos: Vector3, size: float) -> void:
	var center := Vector2(pos.x,pos.z)*2+Vector2(256,256)
	var radius := size*2
	var span := ceili(radius)
	for x in range(-span,span+1):
		for z in range(-span,span+1):
			var p := Vector2i(center)+Vector2i(x,z)
			var value := 1.0-smoothstep(0.0,radius,Vector2(p).distance_to(center))
			if value>contact.get_pixelv(p).r:
				contact.set_pixelv(p,Color(value,0,0))


func _scatter_trees() -> void:
	vegetation.shader = preload("res://shaders/grove.gdshader")
	vegetation.set_shader_parameter("grain",noise_tex)
	vegetation.set_shader_parameter("shade_threshold",0.18)
	vegetation.set_shader_parameter("rim_strength",0.21)
	canopy = vegetation.duplicate()
	if quality>=2:
		var ink := Toon.outline(Color("#406841"),1.25).duplicate() as ShaderMaterial
		ink.set_shader_parameter("canopy_wind",true)
		canopy.next_pass = ink
	for i in 5:
		trees.append(Grove.new(128+i).broadleaf(i))
		shrubs.append(Grove.new(641+i).shrub(i))
	var placed := 0
	var tries := 0
	while placed < tree_count and tries < 3000:
		tries += 1
		var span := 100.0
		var x := rng.randf_range(-span, span)
		var z := rng.randf_range(-span, span)
		var d := Vector2(x, z).length()
		if d > span - 5.0 or _in_arena_zone(x, z, SCENERY_MARGIN):
			continue
		if terrain.get_slope(x, z) > 0.25 or terrain.get_height(x, z) > 14.0:
			continue
		var scale_factor := rng.randf_range(0.8,1.4)
		var variant := (rng.randi()%3+placed)%5
		_make_tree(_ground_point(x,z),scale_factor,variant)
		placed += 1
	_flush_scenery(310.0,self,null,112.0)


func _make_tree(pos: Vector3, s: float, variant: int) -> void:
	ambience.crowns.append(pos+Vector3.UP*3.8*s)
	var body := StaticBody3D.new()
	body.collision_layer = PROPS_LAYER
	body.position = pos
	body.rotation.y = rng.randf() * TAU
	add_child(body)

	var trunk_h := 3.4 * s
	var lod := _builder(_cell(pos))
	lod.block(pos + Vector3.UP*1.5*s,Vector3(0.44,3.0,0.44)*s,Color("#754531"))
	lod.rounded(pos + Vector3.UP*3.88*s,Vector3(2.18,2.0,2.18)*s,Color(Grove.LEAF[variant]))
	_add_scenery(trees[variant],canopy,body.transform.scaled_local(Vector3.ONE*s))
	_stamp(pos,2.1*s)
	# 기존 수관의 난수 소비 순서를 보존해 충돌체 위치를 유지한다.
	for j in 5:
		var a := j*TAU/5+rng.randf()*0.5
		var offset := Vector2(cos(a),sin(a))*(1.35+rng.randf()*1.2)
		var size := rng.randf_range(0.55,1.2)
		if j>=quality:
			continue
		var p := _ground_point(pos.x+offset.x,pos.z+offset.y)
		if terrain.is_path(p.x,p.z) or cave.blocks(p.x,p.z):
			continue
		var cell := _cell(pos)
		var shrub_id := posmod(cell.x+cell.y*2,5)
		_add_scenery(shrubs[shrub_id],vegetation,Transform3D(Basis(Vector3.UP,a).scaled(Vector3.ONE*size),p),pos)
		_stamp(p,size)

	var shape := CylinderShape3D.new()
	shape.radius = 0.3 * s
	shape.height = trunk_h
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = trunk_h * 0.5
	body.add_child(col)

func _scatter_rocks() -> void:
	var rock_mats: Array[ShaderMaterial] = [
		Toon.make(Color(0.44, 0.43, 0.45), {"shade_softness": 0.04, "rim_strength": 0.16, "moss": true, "stone_noise": noise_tex}),
		Toon.make(Color(0.50, 0.48, 0.45), {"shade_softness": 0.04, "rim_strength": 0.16, "moss": true, "stone_noise": noise_tex}),
	]
	var meshes: Array[ArrayMesh] = []
	for i in 6:
		meshes.append(Procedural.make_rock_mesh(100 + i))

	var placed := 0
	var tries := 0
	while placed < rock_count and tries < 3000:
		tries += 1
		var rspan := 105.0
		var x := rng.randf_range(-rspan, rspan)
		var z := rng.randf_range(-rspan, rspan)
		if _in_arena_zone(x, z, SCENERY_MARGIN):
			continue
		var s := rng.randf_range(0.5, 2.6)
		var original := rng.randi()%4
		var mesh: ArrayMesh = meshes[original]

		var body := StaticBody3D.new()
		body.collision_layer = PROPS_LAYER
		body.position = _ground_point(x, z) - Vector3(0, 0.25 * s, 0)
		body.rotation.y = rng.randf() * TAU
		body.scale = Vector3.ONE * s
		add_child(body)

		var mat := rock_mats[rng.randi() % rock_mats.size()]
		_add_scenery(mesh, mat, body.transform)
		_stamp(body.position,1.45*s)
		if placed%2==0:
			var edge := body.position+body.basis.x
			edge.y = terrain.get_height(edge.x,edge.z)
			if not terrain.is_path(edge.x,edge.z):
				_add_scenery(meshes[4+(placed/2)%2],mat,Transform3D(body.basis*0.34,edge),body.position)
		_builder(_cell(body.position)).rounded(body.position,Vector3(1.15,0.8,1)*s,mat.get_shader_parameter("albedo"))
		var col := CollisionShape3D.new()
		col.shape = mesh.create_convex_shape()
		body.add_child(col)
		placed += 1
	_flush_scenery(180.0,self,null,92.0)


func _build_ruins() -> void:
	var stone := Toon.make(Color(0.60, 0.58, 0.53), {"shade_softness": 0.05, "rim_strength": 0.3})
	var center := _ground_point(36.0, -34.0)

	var base := CylinderMesh.new()
	base.top_radius = 7.0
	base.bottom_radius = 7.4
	base.height = 0.6
	var base_body := StaticBody3D.new()
	base_body.collision_layer = PROPS_LAYER
	base_body.position = center + Vector3(0, 0.1, 0)
	add_child(base_body)
	var bmi := MeshInstance3D.new()
	bmi.mesh = base
	bmi.material_override = stone
	base_body.add_child(bmi)
	var bcol := CollisionShape3D.new()
	bcol.shape = base.create_convex_shape()
	base_body.add_child(bcol)

	var pillar_heights: Array[float] = [5.0, 2.2, 4.6, 1.4, 5.0, 3.1, 0.8]
	for i in pillar_heights.size():
		var a := i * TAU / pillar_heights.size()
		var h := pillar_heights[i]
		var p := center + Vector3(cos(a) * 5.5, 0.4 + h * 0.5, sin(a) * 5.5)
		var pm := CylinderMesh.new()
		pm.top_radius = 0.45
		pm.bottom_radius = 0.5
		pm.height = h
		pm.radial_segments = 12
		var body := StaticBody3D.new()
		body.collision_layer = PROPS_LAYER
		body.position = p
		add_child(body)
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = stone
		body.add_child(mi)
		var shape := CylinderShape3D.new()
		shape.radius = 0.5
		shape.height = h
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)


# ---------------------------------------------------------------- 성능
func _apply_low_spec() -> void:
	if quality >= 3:
		return
	get_viewport().msaa_3d = Viewport.MSAA_2X
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.directional_shadow_max_distance = 60.0
	if quality <= 1:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		get_viewport().scaling_3d_scale = 0.75
		if sun:
			sun.directional_shadow_max_distance = 35.0
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL


## 같은 모양과 재질을 공유하는 배경은 셀별로 함께 그린다. 충돌체는 각 소품의 원래 위치에 둔다.
const BATCH_CELL := 50.0
const LodBuilder := preload("res://scripts/world/scenery_lod.gd")
var _proxies := {}


func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x/BATCH_CELL),floori(at.z/BATCH_CELL))


func _builder(cell: Vector2i) -> LodBuilder:
	if not _proxies.has(cell):
		_proxies[cell] = LodBuilder.new()
	return _proxies[cell]


func _cluster(builder: LodBuilder, start: float, end: float, parent: Node) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "SceneryCluster"
	node.mesh = builder.finish()
	node.visibility_range_begin = start
	node.visibility_range_begin_margin = 8.0
	node.visibility_range_end = end
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _add_scenery(mesh: Mesh, mat: Material, xf: Transform3D, anchor := Vector3.INF) -> void:
	var cell := _cell(xf.origin if anchor == Vector3.INF else anchor)
	var key := "%d|%d|%d|%d" % [mesh.get_instance_id(), mat.get_instance_id(),
			cell.x, cell.y]
	if not _scenery_groups.has(key):
		_scenery_groups[key] = {"mesh": mesh, "material": mat, "transforms": [], "cell": cell}
	_scenery_groups[key].transforms.append(xf)


func _flush_scenery(distance := 0.0, parent: Node = self, proxy: Mesh = null, start := 0.0, treeline: Material = null) -> void:
	var clusters := {}
	if proxy:
		# 3×3 소나무 셀을 원경에서 하나로 묶는다.
		for group: Dictionary in _scenery_groups.values():
			var region := Vector2i((Vector2(group.cell)/3.0).floor())
			for xf in group.transforms:
				_builder(region).forest_peak(xf)
		for region in _proxies:
			var cluster := _cluster(_proxies[region],355.0,0.0,parent)
			cluster.mesh.surface_set_material(0,treeline)
			clusters[region] = cluster
	else:
		for cell in _proxies:
			clusters[cell] = _cluster(_proxies[cell],start,distance,parent)
	_proxies.clear()
	for group: Dictionary in _scenery_groups.values():
		var transforms: Array = group.transforms
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = group.mesh
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i, transforms[i])
		var visual := MultiMeshInstance3D.new()
		visual.name = "Scenery"
		visual.visibility_range_end = distance
		visual.multimesh = batch
		visual.material_override = group.material
		if group.material == vegetation and not proxy:
			visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(visual)
		if proxy:
			# 같은 중심과 여유 폭을 써서 한 셀의 두 단계가 함께 교체된다.
			var bounds := visual.get_aabb().grow(2.0)
			visual.custom_aabb = bounds
			visual.visibility_range_end = 0
			var far := MultiMeshInstance3D.new()
			far.multimesh = MultiMesh.new()
			far.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			far.multimesh.instance_count = transforms.size()
			for i in transforms.size():
				far.multimesh.set_instance_transform(i, transforms[i])
			far.multimesh.mesh = proxy
			far.custom_aabb = bounds
			far.visibility_range_begin = distance
			far.visibility_range_begin_margin = 8
			far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(far)
			visual.visibility_parent = visual.get_path_to(far)
			var region := Vector2i((Vector2(group.cell)/3.0).floor())
			far.visibility_parent = far.get_path_to(clusters[region])
		elif clusters.has(group.cell):
			visual.visibility_range_end = 0
			visual.visibility_parent = visual.get_path_to(clusters[group.cell])
	_scenery_groups.clear()


# ---------------------------------------------------------------- 플레이어
func _spawn_player() -> void:
	player = PLAYER_SCRIPT.new()
	player.name = "Player"
	player.position = _ground_point(0.0, 6.0) + Vector3.UP * 0.1
	add_child(player)
	player.camera.far = Horizon.FAR[quality]


## 전투 시험용 고블린 한 마리 (플레이어의 소환 버튼·G 키). 쓰러지면 사라짐
func spawn_goblin(at: Vector3, kind := "melee", title := "") -> CharacterBody3D:
	var scr: Script = {"slinger": SLINGER_SCRIPT, "ogre": OGRE_SCRIPT}.get(kind, GOBLIN_SCRIPT)
	var g: CharacterBody3D = scr.new()
	g.name = {"slinger": "GoblinSlinger", "ogre": "Ogre"}.get(kind, "Goblin")
	g.position = _ground_point(at.x, at.z) + Vector3.UP * 0.1
	if not title.is_empty():
		g.display_name = title
	g.target = player
	g.ground_loaded = terrain.ground_loaded
	add_child(g)
	return g


func _exit_tree() -> void:
	if budget.adaptive:
		Engine.max_fps = budget.initial_cap
	if budget.log_file:
		budget.toggle_log()
