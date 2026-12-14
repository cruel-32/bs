extends CharacterBody3D
## 플레이어: 3인칭 카메라 + 걷기/달리기/점프
## 조작: WASD 이동, Shift 달리기, Space 점프, 마우스 회전 (클릭하면 마우스 잠금, Esc 로 풀기)
##       마우스 휠·트랙패드 핀치·터치 두 손가락 = 카메라 줌 (가까울수록 얼굴 높이를 봄)
## 겉모습: res://characters/ 에 VRoid 모델(.vrm/.glb)이 있으면 그것을, 없으면 기본 캐릭터(assets/characters/office_girl.glb:
##         Meshy 로 만든 모델에 tools/blender/rig_meshy.py 로 뼈·깜빡임을 입힘)를, 그것도 없으면 임시 도형 캐릭터를 쓴다.
##         (이전 기본 캐릭터 bs_girl.glb 는 tools/blender/make_girl.py 로 코드 생성)

const TouchControls := preload("res://scripts/ui/touch_controls.gd")
const PlaceholderGirl := preload("res://scripts/character/placeholder_girl.gd")
const VrmGirl := preload("res://scripts/character/vrm_girl.gd")
const CHARACTER_DIR := "res://characters/"
const DEFAULT_CHARACTER := "res://assets/characters/office_girl.glb"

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

	_jump_buf = JUMP_BUFFER if (Input.is_action_just_pressed(&"jump") or sim_jump) else _jump_buf - delta
	sim_jump = false
	if _jump_buf > 0.0 and _coyote > 0.0:
		velocity.y = jump_velocity
		_jump_buf = 0.0
		_coyote = 0.0

	# 카메라가 보는 방향 기준 이동
	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if sim_move != Vector2.ZERO:
		input = sim_move
	var basis_y := Basis(Vector3.UP, cam_yaw.rotation.y)
	var dir := basis_y * Vector3(input.x, 0.0, input.y)
	var running := Input.is_action_pressed(&"run") or sim_run
	var target := dir * (run_speed if running else walk_speed)
	var a := accel if on_floor else air_accel
	var hv := Vector2(velocity.x, velocity.z).move_toward(Vector2(target.x, target.z), a * delta * maxf(run_speed, 1.0))
	velocity.x = hv.x
	velocity.z = hv.y
	move_and_slide()

	# 이동 방향으로 몸 돌리기 (모델 앞 = -Z)
	if hv.length() > 0.2:
		var want := atan2(-hv.x, -hv.y)
		model.rotation.y = lerp_angle(model.rotation.y, want, 1.0 - exp(-turn_speed * delta))

	var speed := hv.length()
	model.animate(clampf(speed / walk_speed, 0.0, 1.0), clampf((speed - walk_speed) / (run_speed - walk_speed), 0.0, 1.0),
			is_on_floor(), velocity.y, delta)
	RenderingServer.global_shader_parameter_set(&"player_position", global_position)


func _process(delta: float) -> void:
	# 카메라는 부드럽게 따라옴 (물리 틱 사이 떨림 방지)
	if _zoom_target > 0.0:
		cam_distance = lerpf(cam_distance, _zoom_target, 1.0 - exp(-12.0 * delta))
		spring.spring_length = cam_distance
		camera.position.z = cam_distance
	# 가까이 당길수록 얼굴 쪽을 봄
	var close := clampf((3.0 - cam_distance) / (3.0 - cam_min_distance), 0.0, 1.0)
	var want := global_position + Vector3.UP * lerpf(cam_height, cam_close_height, close)
	cam_yaw.global_position = cam_yaw.global_position.lerp(want, 1.0 - exp(-18.0 * delta))
