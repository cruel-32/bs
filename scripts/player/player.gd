extends CharacterBody3D
## 플레이어: 3인칭 카메라 + 걷기/달리기
## 조작: 방향키·WASD 걷기, 같은 방향을 빠르게 두 번 누르면 달리기,
## 공격은 좌클릭 또는 J, 방어는 Space 또는 키보드 모드의 K.
##       마우스 오른쪽은 비워 둠(시야 조절용 예정), 1~3 아이템 칸(예정), T 대화 손동작 켜고 끄기, O 복장 바꾸기, 마우스 회전 (클릭하면 마우스 잠금, Esc 로 풀기)
##       마우스 휠·트랙패드 핀치·터치 두 손가락 = 카메라 줌 (가까울수록 얼굴 높이를 봄)
## 겉모습: res://characters/ 에 VRoid 모델(.vrm/.glb)이 있으면 그것을, 없으면 사용자 제공 캐릭터(assets/characters/hero/,
##         scripts/character/atelier_girl.gd)를, 그것도 없으면 예전 기본 캐릭터(assets/characters/office_girl.glb:
##         Meshy 로 만든 모델에 tools/blender/rig_meshy.py 로 뼈·깜빡임을 입힘)를, 그것도 없으면 임시 도형 캐릭터를 쓴다.
##         (이전 기본 캐릭터 bs_girl.glb 는 tools/blender/make_girl.py 로 코드 생성)

const TouchControls := preload("res://scripts/ui/touch_controls.gd")
const HeroCombat := preload("res://scripts/combat/hero_combat.gd")
const CombatHud := preload("res://scripts/ui/combat_hud.gd")
const BoguData := preload("res://scripts/ui/bogu_data.gd")
const PlaceholderGirl := preload("res://scripts/character/placeholder_girl.gd")
const VrmGirl := preload("res://scripts/character/vrm_girl.gd")
const CHARACTER_DIR := "res://characters/"
const AtelierGirl := preload("res://scripts/character/atelier_girl.gd")
## 기본 캐릭터: 사용자 제공 모델 3벌(오피스룩·나시+돌핀팬츠·흰티+레깅스). 없으면 예전 오피스룩 모델
const DEFAULT_CHARACTER := "res://assets/characters/office_girl.glb"   # 12-16 삭제됨(사용자 지시) → 없으면 임시 캐릭터

@export var walk_speed := 1.4   ## Quick Walk 모션캡처의 자연스러운 속도 (보폭이 맞아 발이 안 미끄러짐)
@export var run_speed := 3.6    ## 12-17 사용자: 20% 빠르게 (전엔 Run_03 폭 75% 모션의 자연 속도 3.0). 걸음 위상은 실제 속도/보폭으로 진행해 발이 안 미끄러지고 발 구르기만 빨라짐
@export var accel := 14.0
@export var air_accel := 4.0
@export var turn_speed := 12.0
@export var mouse_sensitivity := 0.0025
@export var cam_distance := 4.2
@export var cam_height := 1.25
@export var cam_min_distance := 1.0
@export var cam_max_distance := 9.0
@export var cam_close_height := 1.45   ## 가장 가까이 당겼을 때 보는 높이 (얼굴)

const COYOTE := 0.1
const DOUBLE_TAP := 0.3          ## 같은 방향을 이 시간 안에 두 번 누르면 달리기
const GUARD_SPEED := 0.45        ## 가드 중 이동 속도 (걷기 대비)
## 달리다 가드: 그 자리에 서지 않고 달리던 방향으로 미끄러지며 이만큼(m/s²)씩 느려짐 (12-16 사용자).
const GUARD_SLIDE_DECEL := 3.5
const MOVE_ACTIONS := [&"move_forward", &"move_back", &"move_left", &"move_right"]
## 홀드 링크 커맨드는 키 그대로: W 위, S 아래, A 왼쪽, D 오른쪽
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
## 터치: 공격 버튼을 누른 채 끈 방향 (홀드 링크 커맨드용, touch_controls 가 넣음)
var cmd_drag := Vector2.ZERO
var sim_run := false
var _run_latched := false
var _last_tap := {}
var combat: Node                     ## 전투 (scripts/combat/hero_combat.gd)
var hud: Control                     ## HUD 및 메뉴 UI (scripts/ui/combat_hud.gd)
var _shake := 0.0                    ## 카메라 흔들림 세기
var _shake_zoom := 0.0               ## 강한 타격 순간 살짝 줌인
var _slowmo_t := 0.0
var _was_on_floor := true
var _last_vy := 0.0
var outfit := 0
var bogu_index := 0
var bogu_swap_cd := 0.0
var bogu_ult_cds := [0.0, 0.0, 0.0, 0.0, 0.0]
var sim_outfit := false
var atelier: AtelierGirl             ## Atelier 캐릭터일 때 복장·파츠 보기 상태 (아니면 null)
var _bubble: Sprite3D
var _anim_move := 0.0
var _anim_run := 0.0
var _anim_floor := true
var _anim_vy := 0.0
var _anim_frozen := false
var _bubble_t := -1.0
var _zoom_target := 0.0              ## 줌 목표 거리 (0 이면 cam_distance 로 시작)
var _coyote := 0.0

## PC 조작 모드 (12-16 사용자). false = 키보드+마우스 (좌클릭/J 공격, Space 가드, 마우스로 시야),
## true = 키보드 (쿼터뷰 고정 시야, J 공격, K 가드, 마우스 안 씀). Tab 으로 바꾸고 user://settings.cfg 에 기억
var keyboard_mode := false
const QUARTER_YAW := 0.7853982      ## 쿼터뷰: 45° 비스듬히
const QUARTER_PITCH := -0.7330383   ## 42° 내려다봄
const QUARTER_DIST := 7.0
const SETTINGS_PATH := "user://settings.cfg"
var _free_cam := []                  ## 키보드 모드로 가기 전 [yaw, pitch, 거리] (돌아올 때 되돌림)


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
	collision_mask = 1 | 2 | 4   # 지형·동굴 + 나무·바위 소품 + 적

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
	spring.collision_mask = 0   # 막힘 계산은 _place_camera 가 함 (스프링 암은 카메라를 매다는 마디로만 씀)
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

	combat = HeroCombat.new()
	combat.player = self
	combat.model = model
	add_child(combat)
	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 4
	add_child(hud_layer)
	hud = CombatHud.new()
	hud.player = self
	hud_layer.add_child(hud)

	# 터치 화면(폰·태블릿·터치 웹)이면 화면 조작 버튼
	if DisplayServer.is_touchscreen_available() or OS.get_environment("BS_TOUCH") != "":   # BS_TOUCH=1: PC 에서 터치 화면 시험
		var layer := CanvasLayer.new()
		add_child(layer)
		var tc: Control = TouchControls.new()
		tc.player = self
		tc.hud = hud
		layer.add_child(tc)
	elif OS.get_environment("BS_KEYBOARD") != "":   # 시험용: 키보드 모드로 시작
		set_keyboard_mode(true, false)
	else:
		var cfg := ConfigFile.new()
		if cfg.load(SETTINGS_PATH) == OK and cfg.get_value("control", "keyboard_mode", false):
			set_keyboard_mode(true, false)


func _make_model() -> Node3D:
	var path := _find_character_file()
	if path == "" and ResourceLoader.exists(AtelierGirl.DIR + AtelierGirl.BASE_FILE):
		atelier = AtelierGirl.new()
		var m: Node3D = VrmGirl.new()
		m.setup(atelier.build())
		m.leg_spread = AtelierGirl.LEG_SPREAD
		atelier.outfit = outfit
		atelier.apply()
		print("[player] 캐릭터 모델: hero (사용자 제공 3벌)")
		return m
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


## 키보드 모드 켜기/끄기. 켜면 시야를 쿼터뷰로 고정하고 마우스를 풀어 줌
func set_keyboard_mode(on: bool, save := true) -> void:
	if on == keyboard_mode:
		return
	keyboard_mode = on
	if on:
		_free_cam = [cam_yaw.rotation.y, cam_pitch.rotation.x, _zoom_target if _zoom_target > 0.0 else cam_distance]
		cam_yaw.rotation.y = QUARTER_YAW
		cam_pitch.rotation.x = QUARTER_PITCH
		_zoom_target = QUARTER_DIST
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif _free_cam.size() == 3:
		cam_yaw.rotation.y = _free_cam[0]
		cam_pitch.rotation.x = _free_cam[1]
		_zoom_target = _free_cam[2]
	if combat.attack_held:
		release_attack()
	if save:
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS_PATH)
		cfg.set_value("control", "keyboard_mode", on)
		cfg.save(SETTINGS_PATH)


func set_bogu(idx: int, in_combat := true) -> bool:
	idx = clampi(idx, 0, BoguData.LIST.size() - 1)
	if idx == bogu_index:
		return false
	if in_combat and bogu_swap_cd > 0.0:
		combat.log_line.emit("[보구] 교체 대기 중 (%.1f초)" % bogu_swap_cd, Color(1.0, 0.85, 0.45))
		return false
	bogu_index = idx
	var b := BoguData.get_bogu(idx)
	if atelier != null:
		outfit = int(b.outfit)
		atelier.outfit = outfit
		atelier.apply()
	if in_combat:
		bogu_swap_cd = BoguData.SWAP_COOLDOWN
		combat.full_invuln = maxf(combat.full_invuln, 0.3)
		shake(0.12, false)
		# 갈아입는 순간 주변 적 짧은 넉백 (docs/design/09_조작.md 9.3)
		for e in get_tree().get_nodes_in_group("enemy"):
			if not e.has_method("alive") or not e.alive():
				continue
			var d: Vector3 = e.global_position - global_position
			d.y = 0.0
			if d.length() < 3.5 and d.length() > 0.01:
				var push := d.normalized() * 1.4
				e.global_position += push
	combat.log_line.emit("[보구] %s 착용! (F: %s)" % [b.name, b.ultimate], Color(1.0, 0.9, 0.45))
	return true


func trigger_ultimate() -> bool:
	if combat == null or combat.is_stunned():
		return false
	var b := BoguData.get_bogu(bogu_index)
	var cd := float(bogu_ult_cds[bogu_index])
	if cd > 0.0:
		combat.log_line.emit("[궁극기] %s 쿨타임 (%.1f초)" % [b.ultimate, cd], Color(1.0, 0.78, 0.45))
		return false
	bogu_ult_cds[bogu_index] = float(b.cd)
	combat.unstoppable_t = maxf(combat.unstoppable_t, 0.5)
	combat.full_invuln = maxf(combat.full_invuln, 0.25)
	shake(0.22, true)
	combat.press_skill("skill_c")
	combat.log_line.emit("[궁극기] %s — %s!" % [b.name, b.ultimate], Color(1.0, 0.88, 0.35))
	return true


func is_ui_open() -> bool:
	return hud != null and hud.has_method("is_menu_open") and hud.is_menu_open()


func _unhandled_input(event: InputEvent) -> void:
	if is_ui_open():
		return
	if keyboard_mode:
		_keyboard_mode_input(event)
		return
	# 같은 방향 두 번 누르기 → 달리기 (입력 이벤트 시각으로 판정)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_G:
			spawn_goblin()
		if event.physical_keycode == KEY_H:
			spawn_goblin("slinger")
		if event.physical_keycode == KEY_B:
			spawn_goblin("ogre")
		for act in MOVE_ACTIONS:
			# 공격을 누른 채 = 홀드 링크 커맨드 입력 중 (hero_combat 가 매 틱 방향을 읽음). 달리기 판정엔 안 씀
			if event.is_action(act) and not combat.attack_held:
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
		# 마우스를 잠그면서 그 클릭도 공격으로 씀 (예전엔 잠그기만 하고 공격은 버려서, 시작·Esc 뒤 첫 클릭 평타가 안 나갔음)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if event.button_index == MOUSE_BUTTON_LEFT:
			press_attack("mouse")
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and not DisplayServer.is_touchscreen_available():
		# 터치 화면은 손가락이 마우스 클릭으로도 들어오므로 무시 (공격은 화면 버튼으로만)
		if event.pressed:
			press_attack("mouse")
		else:
			release_attack()
	elif event.is_action(&"attack") and not event.is_echo():
		if event.is_pressed():
			press_attack("key")
		else:
			release_attack()
	elif event.is_action(&"guard") and not event.is_echo():
		press_guard(event.is_pressed())
	elif event.is_action_pressed(&"dash") and not event.is_echo():
		press_dash()
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_camera(event.relative * mouse_sensitivity)


## 키보드 모드 입력: 마우스는 안 씀. J 공격, K 가드 (Space 는 가드 아님), 방향키·WASD 이동은 _physics_process 가 읽음
func _keyboard_mode_input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo:
		return
	if event.pressed:
		if event.physical_keycode == KEY_G:
			spawn_goblin()
		if event.physical_keycode == KEY_H:
			spawn_goblin("slinger")
		if event.physical_keycode == KEY_B:
			spawn_goblin("ogre")
		for act in MOVE_ACTIONS:
			if event.is_action(act) and not combat.attack_held:
				var now := Time.get_ticks_msec() / 1000.0
				if now - float(_last_tap.get(act, -10.0)) < DOUBLE_TAP:
					_run_latched = true
				_last_tap[act] = now
	if event.is_action(&"attack"):
		if event.pressed:
			press_attack("key")
		else:
			release_attack()
	elif event.physical_keycode == KEY_K:
		press_guard(event.pressed)
	elif event.pressed and event.is_action(&"dash"):
		press_dash()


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
	if bogu_swap_cd > 0.0:
		bogu_swap_cd = maxf(0.0, bogu_swap_cd - delta)
	for i in bogu_ult_cds.size():
		if float(bogu_ult_cds[i]) > 0.0:
			bogu_ult_cds[i] = maxf(0.0, float(bogu_ult_cds[i]) - delta)
	var on_floor := is_on_floor()
	if on_floor:
		_coyote = COYOTE
	else:
		_coyote -= delta
		velocity.y -= gravity * delta * combat.gravity_scale()

	# 착지: 떨어지던 속도에 비례해 무릎을 굽힘
	if on_floor and not _was_on_floor and _last_vy < -2.0 and model.has_method("land"):
		model.land(-_last_vy / 9.0)
	_was_on_floor = on_floor
	_last_vy = velocity.y

	# 이동 입력 (카메라가 보는 방향 기준). 같은 방향 두 번 → 달리기
	var input := Vector2.ZERO if is_ui_open() else Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if sim_move != Vector2.ZERO:
		input = sim_move
	if input == Vector2.ZERO:
		_run_latched = false
	var basis_y := Basis(Vector3.UP, cam_yaw.rotation.y)
	var dir := basis_y * Vector3(input.x, 0.0, input.y)
	var running := _run_latched or sim_run

	# 전투: 히트스톱이면 멈춤, 동작·경직·CC 중엔 전투가 정한 속도로, 좌클릭을 누르고 있으면 발 고정
	combat.tick(delta)
	var guard: bool = combat.guarding()
	if "guarding" in model:
		model.guarding = guard
	if combat.frozen():
		_anim_frozen = true
		return
	_anim_frozen = false
	var hv: Vector2
	if combat.guard_slide():
		# 관성: 땅에선 달리던 방향으로 미끄러지며 서서히 멈춤
		hv = Vector2(velocity.x, velocity.z)
		if on_floor:
			hv = hv.move_toward(Vector2.ZERO, GUARD_SLIDE_DECEL * delta)
	elif combat.busy():
		var cv: Vector3 = combat.body_velocity()
		hv = Vector2(cv.x, cv.z)
		if not on_floor and not combat.is_stunned() and not combat.in_air_move():
			hv = Vector2(velocity.x, velocity.z)
	elif combat.move_locked():
		hv = Vector2(velocity.x, velocity.z).move_toward(Vector2.ZERO, accel * delta * 3.0)
	else:
		var target := dir * (run_speed if running else walk_speed)
		if guard:
			target = dir.limit_length(1.0) * walk_speed * GUARD_SPEED
		var a := accel if on_floor else air_accel
		hv = Vector2(velocity.x, velocity.z).move_toward(Vector2(target.x, target.z), a * delta * maxf(run_speed, 1.0))
	velocity.x = hv.x
	velocity.z = hv.y
	move_and_slide()

	# 누른 방향으로 몸 돌리기 (모델 앞 = -Z). 킥 중엔 시선 고정(킥을 시작할 때만 입력 방향으로 돎), 가드 중엔 천천히.
	if dir.length() > 0.1 and hv.length() > 0.2 and not combat.move_locked() and not guard:
		var want := atan2(-dir.x, -dir.z)
		model.rotation.y = lerp_angle(model.rotation.y, want, 1.0 - exp(-turn_speed * delta))

	# 감정표현·대화
	if Input.is_action_just_pressed(&"outfit") or sim_outfit:
		sim_outfit = false
		if atelier:
			set_outfit((outfit + 1) % AtelierGirl.OUTFITS.size())
	if Input.is_action_just_pressed(&"talk") and "talking" in model:
		model.talking = not model.talking

	# 동작 값만 정해 두고 실제 포즈는 _process 에서 화면 프레임마다 갱신 (물리 틱보다 촘촘해서 부드러움)
	var speed := hv.length() if not combat.busy() else 0.0
	if "move_speed" in model:
		model.move_speed = speed      # 모션캡처 걸음 위상을 실제 속도에 맞춤 (발 미끄러짐 방지)
	_anim_move = clampf(speed / walk_speed, 0.0, 1.0)
	_anim_run = clampf((speed - walk_speed) / (run_speed - walk_speed), 0.0, 1.0)
	_anim_floor = is_on_floor()
	_anim_vy = velocity.y
	RenderingServer.global_shader_parameter_set(&"player_position", global_position)


## 복장 바꾸기: 같은 뼈에 붙은 옷 메시만 켜고 끔 (모델은 그대로)
func set_outfit(i: int) -> void:
	if atelier == null:
		return
	outfit = i
	atelier.outfit = i
	atelier.apply()
	print("[player] 복장: ", AtelierGirl.OUTFITS[i][0])


## 공격 버튼 누름·뗌 (마우스 왼쪽·J·터치 버튼)
## 땅에 있다고 봄: 바닥에 닿아 있거나, 방금(코요테 시간) 닿아 있었고 올라가는 중이 아님 (경사·턱에서 잠깐 뜨는 것 무시)
func grounded_for_attack() -> bool:
	return is_on_floor() or (_coyote > 0.0 and velocity.y <= 0.5)


func _notification(what: int) -> void:
	if what not in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		return
	sim_move = Vector2.ZERO
	sim_run = false
	cmd_drag = Vector2.ZERO
	_run_latched = false
	if is_instance_valid(combat):
		if combat.attack_held:
			release_attack()
		press_guard(false)


func press_attack(source := "touch") -> void:
	combat.press_attack(source)


func release_attack() -> void:
	combat.release_attack()


## 대시 (PC Shift, 모바일 대시 버튼). 방향은 지금 넣고 있는 이동 방향
func press_dash() -> void:
	combat.press_dash(command_vec())


func press_guard(pressed: bool) -> void:
	if not pressed:
		combat.release_guard()
		return
	combat.press_guard()


## 지금 넣고 있는 방향 (x 오른쪽, y 아래=뒤). 공격 버튼 끌기 > 키보드 > 이동 스틱 순
func command_vec() -> Vector2:
	if cmd_drag != Vector2.ZERO:
		return cmd_drag
	var v := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if v != Vector2.ZERO:
		return v
	return sim_move


## 방향 벡터를 카메라 기준 월드 방향으로
func cam_dir(v: Vector2) -> Vector3:
	return Basis(Vector3.UP, cam_yaw.rotation.y) * Vector3(v.x, 0.0, v.y).normalized()


## 시험용 고블린 한 마리를 앞쪽에 소환 (G 키·화면 왼쪽 위 버튼 = 근접 3m, H 키·그 옆 버튼 = 새총 7m, B 키 = 보스 오우거 9m)
func spawn_goblin(kind := "melee") -> void:
	var f := get_parent()
	if f and f.has_method("spawn_goblin"):
		var face := model.rotation.y
		var dist: float = {"melee": 3.0, "slinger": 7.0, "ogre": 9.0}.get(kind, 3.0)
		f.spawn_goblin(global_position + Vector3(-sin(face), 0.0, -cos(face)) * dist, kind)


## 적의 공격을 받음 (goblin.gd 가 부름)
func receive_hit(info: Dictionary) -> Dictionary:
	return combat.take_hit(info)


## 카메라 흔들림 (strong 이면 살짝 줌인도)
func shake(amount: float, strong := false) -> void:
	_shake = maxf(_shake, amount)
	if strong:
		_shake_zoom = 0.25


## 잠깐 느리게 (마무리 일격·퍼펙트 가드). 실제 시간 dur 초 동안 scale 배속
func slow_motion(scale: float, dur: float) -> void:
	Engine.time_scale = scale
	_slowmo_t = dur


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
	if not _anim_frozen and not combat.physics_pose():
		model.animate(_anim_move, _anim_run, _anim_floor, _anim_vy, delta)
	if _slowmo_t > 0.0:
		_slowmo_t -= delta / maxf(Engine.time_scale, 0.05)
		if _slowmo_t <= 0.0:
			Engine.time_scale = 1.0
	# 카메라는 부드럽게 따라옴 (물리 틱 사이 떨림 방지)
	if _zoom_target > 0.0:
		cam_distance = lerpf(cam_distance, _zoom_target, 1.0 - exp(-12.0 * delta))
		spring.spring_length = cam_distance
	# 가까이 당길수록 얼굴 쪽을 봄
	var close := clampf((3.0 - cam_distance) / (3.0 - cam_min_distance), 0.0, 1.0)
	# 물리 보간된 위치(화면에 그려지는 위치)를 따라감
	var want := get_global_transform_interpolated().origin + Vector3.UP * lerpf(cam_height, cam_close_height, close)
	cam_yaw.global_position = cam_yaw.global_position.lerp(want, 1.0 - exp(-18.0 * delta))
	_place_camera()


const CAM_GROUND_CLEARANCE := 0.35   ## 카메라는 땅(바닥)에서 이만큼 위에 둔다
const CAM_PROBE_RADIUS := 0.25

## 카메라 위치: 캐릭터 머리 쪽 기준점에서 뒤로 spring_length 만큼, 벽·지형·바위에 막히면 그 앞에서 멈춤.
## 아래에서 올려다봐도 땅속으로 들어가지 않게 땅 위로 올리고 기준점을 바라보게 한다.
## (SpringArm3D 는 물리 틱에만 계산돼 화면 프레임과 어긋나고 줌하면 덮어써지던 문제가 있어 직접 계산)
func _place_camera() -> void:
	var pivot := cam_pitch.global_position
	var back := cam_pitch.global_basis.z
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var probe := SphereShape3D.new()
	probe.radius = CAM_PROBE_RADIUS
	q.shape = probe
	q.transform = Transform3D(Basis.IDENTITY, pivot)
	var dist := spring.spring_length   # 줌·도구가 바꾸는 거리 (cam_distance 와 같이 움직임)
	q.motion = back * dist
	q.exclude = [get_rid()]
	q.collision_mask = 1   # 지형·동굴 벽만. 나무·바위(층 2)는 막지 않고 셰이더로 비쳐 보이게
	var frac: float = space.cast_motion(q)[0]
	var pos := pivot + back * dist * frac

	# 땅 높이: 카메라 바로 위(기준점 높이)에서 아래로 쏜 광선
	var top := Vector3(pos.x, maxf(pivot.y, pos.y) + 0.1, pos.z)
	var rq := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 60.0, 1, [get_rid()])
	var hit := space.intersect_ray(rq)
	if hit and pos.y < hit.position.y + CAM_GROUND_CLEARANCE:
		pos.y = hit.position.y + CAM_GROUND_CLEARANCE
	camera.global_position = pos
	if pos.distance_to(pivot) > 0.05:
		camera.look_at(pivot, Vector3.UP)
	# 타격 흔들림·줌인
	var dt := get_process_delta_time()
	if _shake > 0.001 or _shake_zoom > 0.001:
		camera.global_position += (camera.global_basis * Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0)) * _shake * 0.35 \
			+ (pivot - camera.global_position).normalized() * _shake_zoom
		_shake = move_toward(_shake, 0.0, dt * 1.2)
		_shake_zoom = move_toward(_shake_zoom, 0.0, dt * 1.5)
	RenderingServer.global_shader_parameter_set(&"camera_position", pos)
