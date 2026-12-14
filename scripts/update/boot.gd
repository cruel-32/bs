extends Node
## 업데이트 적용 (자동 로드 UpdateBoot — 반드시 자동 로드 목록 맨 위)
##
## Updater 가 받아 둔 업데이트 팩(user://update/patch-<빌드>.pck)을 다른 스크립트·장면이
## 읽히기 전에 덮어씌운다. 이 파일 자체는 업데이트로 바뀌지 않으므로(이미 실행 중) 최소한으로 유지.
## 팩 때문에 게임이 시작 직후 꺼지면 다음 실행 때 그 팩을 버리고 설치본으로 돌아간다.

const BuildInfo := preload("res://scripts/update/build_info.gd")

const DIR := "user://update/"
const STATE_FILE := DIR + "patch.json"
## 팩을 적용해 시작했다는 표시. 정상으로 몇 초 버티면 지움 → 남아 있으면 지난번에 팩 때문에 죽은 것
const TRY_FILE := DIR + "boot_try.txt"
const HEALTHY_AFTER := 8.0

var base_build := 0         ## 설치본(실행 파일·APK 와 함께 온 데이터)의 빌드 번호
var patch_build := 0        ## 적용한 업데이트 팩의 빌드 번호 (0 = 없음)
var patch_files := {}       ## 업데이트 팩에 든 파일 { "경로": md5 } — 다음 업데이트 때 재사용
var patch_file := ""        ## 사용 중인 팩 파일 이름
var note := ""              ## 팩을 안 쓴 이유 (디버그용)


func _init() -> void:
	base_build = BuildInfo.BUILD
	if not can_patch():
		return
	var st = read_state()
	if st.is_empty():
		_cleanup("")
		return
	var b := int(st.get("build", 0))
	var file := String(st.get("file", "")).get_file()
	if String(st.get("engine", "")) != engine_version():
		_drop("엔진 버전이 달라 업데이트 팩을 쓰지 않음")
		return
	if int(st.get("base_build", -1)) != base_build or b <= base_build:
		_drop("설치본이 바뀌어 업데이트 팩을 쓰지 않음")
		return
	if FileAccess.file_exists(TRY_FILE) and FileAccess.get_file_as_string(TRY_FILE).strip_edges() == str(b):
		_drop("지난번 실행이 비정상 종료되어 업데이트 팩을 쓰지 않음")
		return
	if file == "" or not FileAccess.file_exists(DIR + file) or not ProjectSettings.load_resource_pack(DIR + file, true):
		_drop("업데이트 팩을 열 수 없음")
		return
	patch_build = b
	patch_file = file
	patch_files = st.get("files", {})
	var tf := FileAccess.open(TRY_FILE, FileAccess.WRITE)
	if tf:
		tf.store_string(str(b))
		tf.close()
	_cleanup(file)
	print("[update] 업데이트 팩 적용: 빌드 %d (설치본 %d, 파일 %d개)" % [b, base_build, patch_files.size()])


func _ready() -> void:
	if patch_build > 0:
		get_tree().create_timer(HEALTHY_AFTER).timeout.connect(func(): DirAccess.remove_absolute(TRY_FILE))


## 정상 종료(창 닫기·quit)면 '시작 시도' 표시를 지운다 — 남는 건 비정상 종료뿐
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and patch_build > 0:
		DirAccess.remove_absolute(TRY_FILE)


## 지금 실행 중인 빌드 번호 (업데이트 팩이 있으면 그 번호)
func build() -> int:
	return patch_build if patch_build > 0 else base_build


## 이 기기에서 파일 단위 업데이트(팩)를 쓸 수 있나: 내보낸 PC·Android 앱
## BS_UPDATE_TEST=1 이면 에디터 바이너리(--main-pack)로도 시험 가능
static func can_patch() -> bool:
	if OS.has_feature("web"):
		return false
	if not (OS.has_feature("pc") or OS.has_feature("android")):
		return false
	return OS.has_feature("template") or OS.get_environment("BS_UPDATE_TEST") == "1"


static func engine_version() -> String:
	var e := Engine.get_version_info()
	return "%d.%d.%d" % [e.major, e.minor, e.patch]


static func read_state() -> Dictionary:
	if not FileAccess.file_exists(STATE_FILE):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(STATE_FILE))
	return d if typeof(d) == TYPE_DICTIONARY else {}


func _drop(why: String) -> void:
	note = why
	push_warning("[update] " + why)
	DirAccess.remove_absolute(STATE_FILE)
	DirAccess.remove_absolute(TRY_FILE)
	_cleanup("")


## 사용 중인 팩 말고 남은 팩·받다 만 파일은 지운다
static func _cleanup(keep: String) -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for f in DirAccess.get_files_at(DIR):
		if f.begins_with("patch-") and f != keep:
			DirAccess.remove_absolute(DIR + f)
	var dl := DIR + "dl/"
	if DirAccess.dir_exists_absolute(dl):
		for f in DirAccess.get_files_at(dl):
			DirAccess.remove_absolute(dl + f)
