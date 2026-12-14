extends CharacterBody3D
## 플레이어: 3인칭 카메라 + 걷기/달리기/점프
## 조작: 방향키·WASD 걷기, 같은 방향을 빠르게 두 번 누르면 달리기, Shift 회피(시선 고정, 누른 방향으로 짧은 대시),
##       Space 점프, 1~8 감정표현(말풍선 표정), T 대화 손동작 켜고 끄기, O 복장 바꾸기·V 몸만/옷만 보기(왼쪽 위 버튼으로도), 마우스 회전 (클릭하면 마우스 잠금, Esc 로 풀기)
##       마우스 휠·트랙패드 핀치·터치 두 손가락 = 카메라 줌 (가까울수록 얼굴 높이를 봄)
## 겉모습: res://characters/ 에 VRoid 모델(.vrm/.glb)이 있으면 그것을, 없으면 기본 캐릭터(assets/characters/girl.glb:
##         공통 몸 하나 + 갈아입는 옷 여러 벌. tools/blender/rig_meshy.py 로 몸에 뼈를 입히고 tools/blender/dress.py 로 옷을 입힘)를,
##         그것도 없으면 임시 도형 캐릭터를 쓴다. (이전 기본 캐릭터 bs_girl.glb 는 tools/blender/make_girl.py 로 코드 생성)

const TouchControls := preload("res://scripts/ui/touch_controls.gd")
const PlaceholderGirl := preload("res://scripts/character/placeholder_girl.gd")
const VrmGirl := preload("res://scripts/character/vrm_girl.gd")
const CHARACTER_DIR := "res://characters/"
const DEFAULT_CHARACTER := "res://assets/characters/girl.glb"
## 복장 (O 키 / 왼쪽 위 버튼으로 바꿈). 0번 = 옷 없음(공통 몸만). 이름은 girl.glb 안의 옷 메시 Outfit_<이름>
const OUTFIT_NAMES := ["없음", "오피스룩", "나시+반바지", "흰티+레깅스"]
const OUTFITS := ["", "office", "tank_shorts", "tee_leggings"]
## 확인용 보기 (V 키 / 버튼): 전체, 몸만, 옷만
const VIEW_NAMES := ["전체", "몸만", "옷만"]
## 옷 조각 이름 (셋째 줄 버튼: 고른 옷의 조각을 하나씩 입고 벗기)
const PIECE_NAMES := {"top": "상의", "bottom": "하의", "legwear": "스타킹", "shoes": "신발"}

@export var walk_speed := 2.6
@export var run_speed := 6.0
@export var accel := 14.0
@export var air_accel := 4.0
@export var jump_velocity := 5.2
@export var turn_speed := 12.0
@export var mouse_sensitivity := 0.0025
@export var cam_distance := 4.2
@export var cam_height := 1.25
@export var cam_min_distance := 1.0
@export var cam_max_distance := 9.0
@export var cam_close_height := 1.45   ## 가장 가까이 당겼을 때 보는 높이 (얼굴)

const COYOTE := 0.1
const JUMP_BUFFER := 0.12
const DOUBLE_TAP := 0.3          ## 같은 방향을 이 시간 안에 두 번 누르면 달리기
const JUMP_SQUAT := 0.08         ## 점프 전 웅크리는 시간
const DODGE_TIME := 0.3
const DODGE_SPEED := 9.0
const DODGE_COOLDOWN := 0.5
const MOVE_ACTIONS := [&"move_forward", &"move_back", &"move_left", &"move_right"]
## 감정표현: 키 번호 → [말풍선 표정 그림, 몸동작 클립]
const EMOTES := [["laugh", "joy"], ["smile", "wave"], ["angry", "angry"], ["sad", "sad"],
	["rage", "angry"], ["panic", "panic"], ["surprise", "surprise"], ["touched", "touched"]]
const EMOTE_DIR := "res://assets/ui/emotes/"

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var model: Node3D                 ## 겉모습 (animate(속도 비율, 달리기 비율, 바닥 여부, 세로 속도, delta) 를 가짐)
var cam_yaw: Node3D
var cam_pitch: Node3D
var spring: SpringArm3D
var camera: Camera3D
## 자동 조작 (스크린샷·테스트 도구용): sim_move 가 0 이 아니면 키 입력 대신 씀
var sim_move := Vector2.ZERO
var sim_run := false
var sim_jump := false
var sim_dodge := false
var _run_latched := false
var _last_tap := {}
var _jump_delay := -1.0
var _dodge_t := 0.0
var _dodge_cd := 0.0
var _dodge_vel := Vector3.ZERO
var _was_on_floor := true
var _last_vy := 0.0
var outfit := 0
var sim_outfit := false
var _bubble: Sprite3D
var _anim_move := 0.0
var _anim_run := 0.0
var _anim_floor := true
var _anim_vy := 0.0
var _bubble_t := -1.0
var _zoom_target := 0.0              ## 줌 목표 거리 (0 이면 cam_distance 로 시작)
var _coyote := 0.0
var _jump_buf := 0.0


func _ready() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.55
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.775
	add_child(col)
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)

	model = _make_model()
	add_child(model)

	# 카메라: yaw(좌우) → pitch(위아래) → 스프링 암(벽·지형에 막히면 당겨짐) → 카메라
	cam_yaw = Node3D.new()
	cam_yaw.name = "CamYaw"
	cam_yaw.top_level = true
	cam_yaw.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # 화면 프레임마다 직접 옮김
	add_child(cam_yaw)
	cam_pitch = Node3D.new()
	cam_pitch.rotation.x = deg_to_rad(-14.0)
	cam_yaw.add_child(cam_pitch)
	spring = SpringArm3D.new()
	spring.spring_length = cam_distance
	spring.margin = 0.2
	spring.add_excluded_object(get_rid())
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	spring.shape = probe
	cam_pitch.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 60.0
	camera.far = 600.0
	spring.add_child(camera)
	camera.position.z = cam_distance
	camera.current = true
	cam_yaw.global_position = global_position + Vector3.UP * cam_height

	_make_outfit_panel()

	# 터치 화면(폰·태블릿·터치 웹)이면 화면 조작 버튼
	if DisplayServer.is_touchscreen_available():
		var layer := CanvasLayer.new()
		add_child(layer)
		var tc: Control = TouchControls.new()
		tc.player = self
		layer.add_child(tc)


func _make_model() -> Node3D:
	var path := _find_character_file()
	if path == "" and ResourceLoader.exists(DEFAULT_CHARACTER):
		path = DEFAULT_CHARACTER
	if path != "":
		var packed = load(path)
		if packed is PackedScene:
			var m: Node3D = VrmGirl.new()
			m.setup(packed.instantiate())
			print("[player] 캐릭터 모델: ", path)
			return m
		push_warning("캐릭터 파일을 불러오지 못해 임시 캐릭터를 씁니다: " + path)
	return PlaceholderGirl.new()


## characters/ 폴더의 첫 .vrm / .glb / .gltf (내보낸 빌드에선 .import/.remap 이 붙어 있으므로 떼고 본다)
func _find_character_file() -> String:
	var dir := DirAccess.open(CHARACTER_DIR)
	if dir == null:
		return ""
	var files := dir.get_files()
	files.sort()
	for f in files:
		var name := f.trim_suffix(".import").trim_suffix(".remap")
		if name.get_extension().to_lower() in ["vrm", "glb", "gltf"] and ResourceLoader.exists(CHARACTER_DIR + name):
			return CHARACTER_DIR + name
	return ""


func _unhandled_input(event: InputEvent) -> void:
	# 같은 방향 두 번 누르기 → 달리기 (입력 이벤트 시각으로 판정)
	if event is InputEventKey and event.pressed and not event.echo:
		for act in MOVE_ACTIONS:
			if event.is_action(act):
				var now := Time.get_ticks_msec() / 1000.0
				if now - float(_last_tap.get(act, -10.0)) < DOUBLE_TAP:
					_run_latched = true
				_last_tap[act] = now
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_camera(0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88)
	elif event is InputEventMagnifyGesture:
		zoom_camera(1.0 / maxf(event.factor, 0.01))
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_camera(event.relative * mouse_sensitivity)


## 카메라 줌: 거리에 ratio 를 곱함 (1 보다 작으면 가까이)
func zoom_camera(ratio: float) -> void:
	if _zoom_target <= 0.0:
		_zoom_target = cam_distance
	_zoom_target = clampf(_zoom_target * ratio, cam_min_distance, cam_max_distance)


## 카메라 돌리기 (x = 좌우, y = 위아래, 라디안)
func rotate_camera(d: Vector2) -> void:
	cam_yaw.rotation.y -= d.x
	cam_pitch.rotation.x = clampf(cam_pitch.rotation.x - d.y, deg_to_rad(-70.0), deg_to_rad(35.0))


func _physics_process(delta: float) -> void:
	var on_floor := is_on_floor()
	if on_floor:
		_coyote = COYOTE
	else:
		_coyote -= delta
		velocity.y -= gravity * delta

	# 착지: 떨어지던 속도에 비례해 무릎을 굽힘
	if on_floor and not _was_on_floor and _last_vy < -2.0 and model.has_method("land"):
		model.land(-_last_vy / 9.0)
	_was_on_floor = on_floor
	_last_vy = velocity.y

	# 점프: 누르면 잠깐 웅크렸다가 뛰어오름
	_jump_buf = JUMP_BUFFER if (Input.is_action_just_pressed(&"jump") or sim_jump) else _jump_buf - delta
	sim_jump = false
	if _jump_buf > 0.0 and _coyote > 0.0 and _jump_delay < 0.0 and _dodge_t <= 0.0:
		_jump_delay = JUMP_SQUAT
		_jump_buf = 0.0
		if model.has_method("jump_start"):
			model.jump_start()
	if _jump_delay >= 0.0:
		_jump_delay -= delta
		if _jump_delay < 0.0:
			velocity.y = jump_velocity
			_coyote = 0.0

	# 이동 입력 (카메라가 보는 방향 기준). 같은 방향 두 번 → 달리기
	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if sim_move != Vector2.ZERO:
		input = sim_move
	if input == Vector2.ZERO:
		_run_latched = false
	var basis_y := Basis(Vector3.UP, cam_yaw.rotation.y)
	var dir := basis_y * Vector3(input.x, 0.0, input.y)
	var running := _run_latched or sim_run

	# 회피: 시선은 그대로, 누른 방향(없으면 뒤)으로 짧은 대시
	_dodge_cd -= delta
	if (Input.is_action_just_pressed(&"dodge") or sim_dodge) and on_floor and _dodge_cd <= 0.0 and _jump_delay < 0.0:
		var face := model.rotation.y
		var fwd := Vector3(-sin(face), 0.0, -cos(face))
		var right := Vector3(cos(face), 0.0, -sin(face))
		var d := dir.normalized() if dir.length() > 0.1 else -fwd
		_dodge_vel = d * DODGE_SPEED
		_dodge_t = DODGE_TIME
		_dodge_cd = DODGE_COOLDOWN
		if model.has_method("dodge"):
			model.dodge(Vector2(d.dot(right), d.dot(fwd)))
	sim_dodge = false

	var hv: Vector2
	if _dodge_t > 0.0:
		_dodge_t -= delta
		var k := clampf(_dodge_t / DODGE_TIME, 0.0, 1.0)
		var v := _dodge_vel * (0.25 + 0.75 * k * k)     # 처음엔 빠르고 끝에서 감속
		hv = Vector2(v.x, v.z)
	else:
		var target := dir * (run_speed if running else walk_speed)
		var a := accel if on_floor else air_accel
		hv = Vector2(velocity.x, velocity.z).move_toward(Vector2(target.x, target.z), a * delta * maxf(run_speed, 1.0))
	velocity.x = hv.x
	velocity.z = hv.y
	move_and_slide()

	# 이동 방향으로 몸 돌리기 (모델 앞 = -Z). 회피 중엔 시선 고정
	if hv.length() > 0.2 and _dodge_t <= 0.0:
		var want := atan2(-hv.x, -hv.y)
		model.rotation.y = lerp_angle(model.rotation.y, want, 1.0 - exp(-turn_speed * delta))

	# 감정표현·대화
	for i in EMOTES.size():
		if Input.is_action_just_pressed(StringName("emote_%d" % (i + 1))):
			emote(i)
	if Input.is_action_just_pressed(&"outfit") or sim_outfit:
		sim_outfit = false
		set_outfit((outfit + 1) % OUTFITS.size())
	if Input.is_action_just_pressed(&"view"):
		set_view((view + 1) % VIEW_NAMES.size())
	if Input.is_action_just_pressed(&"talk") and "talking" in model:
		model.talking = not model.talking

	# 동작 값만 정해 두고 실제 포즈는 _process 에서 화면 프레임마다 갱신 (물리 틱보다 촘촘해서 부드러움)
	var speed := hv.length() if _dodge_t <= 0.0 else 0.0
	_anim_move = clampf(speed / walk_speed, 0.0, 1.0)
	_anim_run = clampf((speed - walk_speed) / (run_speed - walk_speed), 0.0, 1.0)
	_anim_floor = is_on_floor()
	_anim_vy = velocity.y
	RenderingServer.global_shader_parameter_set(&"player_position", global_position)


## 임시 UI: 왼쪽 위 복장 버튼 (마우스·터치 모두). 마우스가 잠겨 있으면 Esc 로 풀고 누름
var outfit_panel: Control
var _outfit_buttons: Array[Button] = []
var _view_buttons: Array[Button] = []
var _piece_row: HBoxContainer
var view := 0


func _make_outfit_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var rows := VBoxContainer.new()
	rows.position = Vector2(16, 14)
	rows.add_theme_constant_override("separation", 8)
	layer.add_child(rows)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	rows.add_child(box)
	var title := Label.new()
	title.text = "복장 (O)"
	title.custom_minimum_size.x = 82
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	title.add_theme_constant_override("outline_size", 6)
	box.add_child(title)
	for i in OUTFITS.size():
		var b := Button.new()
		b.text = OUTFIT_NAMES[i] if i < OUTFIT_NAMES.size() else str(i + 1)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(118, 44)
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_color_override("font_pressed_color", Color(1.0, 0.82, 0.3))   # 지금 입은 복장은 노란 글씨
		b.pressed.connect(set_outfit.bind(i))
		box.add_child(b)
		_outfit_buttons.append(b)
	# 둘째 줄: 확인용 보기 (몸만 / 옷만 따로 보기)
	var vbox := HBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	rows.add_child(vbox)
	var vt := Label.new()
	vt.text = "보기 (V)"
	vt.custom_minimum_size.x = 82
	vt.add_theme_font_size_override("font_size", 20)
	vt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	vt.add_theme_constant_override("outline_size", 6)
	vbox.add_child(vt)
	for i in VIEW_NAMES.size():
		var b := Button.new()
		b.text = VIEW_NAMES[i]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(118, 44)
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_color_override("font_pressed_color", Color(1.0, 0.82, 0.3))
		b.pressed.connect(set_view.bind(i))
		vbox.add_child(b)
		_view_buttons.append(b)
	# 셋째 줄: 고른 옷의 조각 (상의·하의·스타킹·신발) 따로 입고 벗기
	_piece_row = HBoxContainer.new()
	_piece_row.add_theme_constant_override("separation", 8)
	rows.add_child(_piece_row)
	outfit_panel = rows
	_sync_outfit_buttons()


func _sync_outfit_buttons() -> void:
	for i in _outfit_buttons.size():
		_outfit_buttons[i].set_pressed_no_signal(i == outfit)
	for i in _view_buttons.size():
		_view_buttons[i].set_pressed_no_signal(i == view)
	_rebuild_piece_row()


func _rebuild_piece_row() -> void:
	if _piece_row == null:
		return
	for c in _piece_row.get_children():
		c.queue_free()
	var g := model as VrmGirl
	if g == null or g.outfit == "":
		return
	var t := Label.new()
	t.text = "조각"
	t.custom_minimum_size.x = 82
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	t.add_theme_constant_override("outline_size", 6)
	_piece_row.add_child(t)
	for pc in g.pieces[g.outfit]:
		var full := "%s__%s" % [g.outfit, pc]
		var b := Button.new()
		b.text = PIECE_NAMES.get(pc, pc)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(118, 44)
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_color_override("font_pressed_color", Color(1.0, 0.82, 0.3))
		b.set_pressed_no_signal(g.worn.has(full))
		b.toggled.connect(func(on: bool) -> void: g.set_piece(full, on))
		_piece_row.add_child(b)


## 확인용 보기 바꾸기: 0 전체, 1 몸만, 2 옷만
func set_view(i: int) -> void:
	view = i
	if model is VrmGirl:
		(model as VrmGirl).set_view(i)
	_sync_outfit_buttons()


## 복장 바꾸기: 공통 몸은 그대로 두고 옷 메시만 바꿈 (VRoid 모델처럼 옷이 없는 모델이면 아무것도 안 함)
func set_outfit(i: int) -> void:
	if model is VrmGirl and (OUTFITS[i] == "" or (model as VrmGirl).outfits.has(OUTFITS[i])):
		(model as VrmGirl).set_outfit(OUTFITS[i])   # 몸은 그대로 두고 옷만 갈아입음
		outfit = i
		print("[player] 복장: ", OUTFITS[i])
	_sync_outfit_buttons()


## 감정표현 i (0~7): 머리 위 말풍선에 표정 + 몸동작
func emote(i: int) -> void:
	var e: Array = EMOTES[i]
	if model.has_method("play_action"):
		model.play_action(e[1])
	var tex = load(EMOTE_DIR + e[0] + ".png")
	if tex == null:
		return
	if _bubble == null:
		_bubble = Sprite3D.new()
		_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_bubble.no_depth_test = true
		_bubble.shaded = false
		_bubble.render_priority = 10
		_bubble.pixel_size = 0.0017
		_bubble.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		_bubble.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		add_child(_bubble)
	_bubble.texture = tex
	_bubble_t = 0.0


func _update_bubble(delta: float) -> void:
	if _bubble == null:
		return
	if _bubble_t < 0.0:
		_bubble.visible = false
		return
	_bubble_t += delta
	const SHOW := 2.4
	var t := _bubble_t
	# 톡 튀어나왔다가(살짝 커졌다 돌아옴) 끝에 작아지며 사라짐
	var sc := 1.0
	if t < 0.25:
		var u := t / 0.25
		sc = sin(u * PI * 0.5) * (1.0 + 0.15 * sin(u * PI))
	elif t > SHOW - 0.2:
		sc = clampf((SHOW - t) / 0.2, 0.0, 1.0)
	_bubble.visible = t < SHOW
	if t >= SHOW:
		_bubble_t = -1.0
	_bubble.scale = Vector3.ONE * maxf(sc, 0.001)
	_bubble.position = Vector3(0.0, 1.98 + 0.03 * sin(t * 4.0), 0.0)
	_bubble.modulate.a = clampf(sc * 1.5, 0.0, 1.0)


func _process(delta: float) -> void:
	_update_bubble(delta)
	model.animate(_anim_move, _anim_run, _anim_floor, _anim_vy, delta)
	# 카메라는 부드럽게 따라옴 (물리 틱 사이 떨림 방지)
	if _zoom_target > 0.0:
		cam_distance = lerpf(cam_distance, _zoom_target, 1.0 - exp(-12.0 * delta))
		spring.spring_length = cam_distance
		camera.position.z = cam_distance
	# 가까이 당길수록 얼굴 쪽을 봄
	var close := clampf((3.0 - cam_distance) / (3.0 - cam_min_distance), 0.0, 1.0)
	# 물리 보간된 위치(화면에 그려지는 위치)를 따라감
	var want := get_global_transform_interpolated().origin + Vector3.UP * lerpf(cam_height, cam_close_height, close)
	cam_yaw.global_position = cam_yaw.global_position.lerp(want, 1.0 - exp(-18.0 * delta))
