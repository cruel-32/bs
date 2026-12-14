extends Node
## 업데이트 확인·받기 (자동 로드 Updater) — UI 와 분리된 기능. 버튼은 scenes/ui/update_button.tscn
##
## 어느 씬에서든:
##   Updater.check()          서버에 새 빌드가 있는지 확인 (게임 시작 때 한 번 자동으로 함)
##   Updater.start()          지금 상태에 맞는 일을 함 (받기 / 다시 시작 / 새로고침 / 전체 설치 페이지)
##   Updater.changed          상태가 바뀔 때마다 (state, button_text(), status_text() 를 다시 읽으면 됨)
##   Updater.progress(ratio)  받는 중 0~1
##
## 플랫폼별 방식
##   Windows·Android 앱: 서버의 파일 목록(update/<플랫폼>/manifest.json)을 내 파일과 비교해
##       바뀐 파일만 받고, 업데이트 팩(user://update/patch-<빌드>.pck)으로 묶어 둔다 → 다시 시작하면 UpdateBoot 가 적용
##       (엔진·프로젝트 설정(project.godot)이 바뀐 빌드는 팩으로 못 바꾸므로 전체 설치 페이지를 연다)
##   웹: 페이지를 새로고침 (웹은 항상 서버의 최신 파일을 받는다)
## 서버 파일은 CI(deploy/web-build/build.sh, tools/make_update.gd)가 만든다.

signal changed
signal progress(ratio: float)
signal finished(ok: bool, message: String)

enum State { DISABLED, IDLE, CHECKING, UP_TO_DATE, AVAILABLE, PREPARING, DOWNLOADING, READY, FAILED }

const SITE := "https://bs.cloudish.cloud"
const TIMEOUT := 15.0
## 업데이트로 바꿀 수 없는 파일 (바뀌었으면 전체 설치)
const FULL_ONLY := ["project.binary"]

var state := State.IDLE
var manifest: Dictionary = {}
var latest := 0                 ## 서버의 최신 빌드 번호 (모르면 0)
var message := ""               ## 실패 등 안내 문구
var download_bytes := 0         ## 이번에 받을 크기 (준비 뒤 알 수 있음)
var download_count := 0         ## 이번에 받을 파일 수
var site := OS.get_environment("BS_UPDATE_SITE") if OS.get_environment("BS_UPDATE_SITE") != "" else SITE

var _http: HTTPRequest
var _dl: HTTPRequest
var _thread: Thread
var _plan: Dictionary = {}      ## { files: {경로: md5}, download: [[경로, 정보]...] }
var _queue: Array = []
var _done_bytes := 0
var _cur: Array = []


func _ready() -> void:
	if current_build() <= 0 and OS.get_environment("BS_UPDATE_TEST") != "1":
		state = State.DISABLED      # 개발 버전(에디터·로컬 빌드)
		message = "개발 버전"
		return
	if DisplayServer.get_name() == "headless" and OS.get_environment("BS_UPDATE_TEST") != "1":
		state = State.DISABLED
		return
	check()


func _exit_tree() -> void:
	if _thread and _thread.is_started():
		_thread.wait_to_finish()


func current_build() -> int:
	return UpdateBoot.build()


## 이 기기의 업데이트 종류: "patch" 파일 단위 · "full" 전체 설치 · "reload" 웹 새로고침 · "" 지원 안 함
func method() -> String:
	if OS.has_feature("web"):
		return "reload"
	if platform() == "":
		return ""
	if manifest.is_empty():
		return ""
	if not UpdateBoot.can_patch() or String(manifest.get("engine", "")) != UpdateBoot.engine_version():
		return "full"
	var files: Dictionary = manifest.get("files", {})
	for p in FULL_ONLY:
		if files.has(p) and FileAccess.get_md5("res://" + p) != String(files[p].get("md5", "")):
			return "full"
	return "patch"


## 서버 파일 목록 폴더 이름
static func platform() -> String:
	if OS.has_feature("web"):
		return "web"
	if OS.has_feature("android"):
		return "android"
	if OS.has_feature("windows"):
		return "windows"
	if OS.has_feature("linux"):
		return "linux"      # 배포하지 않음 (로컬 시험용)
	return ""


func has_update() -> bool:
	return latest > current_build()


## 버튼 글자
func button_text() -> String:
	match state:
		State.DISABLED:
			return "업데이트 (개발 버전)"
		State.CHECKING:
			return "확인 중…"
		State.PREPARING:
			return "준비 중…"
		State.DOWNLOADING:
			return "받는 중…"
		State.READY:
			return "다시 시작해서 적용" if OS.has_feature("pc") else "다시 켜서 적용"
		State.UP_TO_DATE:
			return "최신 버전"
		State.FAILED:
			return "다시 시도"
	if has_update():
		match method():
			"reload":
				return "새로고침"
			"full":
				return "새 버전 받기"
		return "업데이트"
	return "업데이트 확인"


## 버튼 옆·아래에 보일 설명 한 줄
func status_text() -> String:
	match state:
		State.DISABLED:
			return message
		State.UP_TO_DATE:
			return "빌드 %d" % current_build()
		State.AVAILABLE:
			return "빌드 %d → %d" % [current_build(), latest]
		State.DOWNLOADING:
			return "%d개 파일 · %s" % [download_count, _size_text(download_bytes)]
		State.READY:
			return "빌드 %d 받음" % latest
		State.FAILED, State.IDLE:
			return message
	return ""


## 버튼을 누를 수 있나
func can_press() -> bool:
	return state in [State.IDLE, State.UP_TO_DATE, State.AVAILABLE, State.READY, State.FAILED]


## 버튼을 누름 — 지금 상태에 맞는 일을 한다
func start() -> void:
	match state:
		State.DISABLED, State.CHECKING, State.PREPARING, State.DOWNLOADING:
			return
		State.READY:
			restart()
			return
		State.IDLE, State.UP_TO_DATE:
			check()
			return
	if state == State.FAILED and not has_update():
		check()
		return
	if not has_update():
		check()
		return
	match method():
		"reload":
			JavaScriptBridge.eval("location.reload()")
		"full":
			var url := String(manifest.get("full", "/"))
			OS.shell_open(url if url.begins_with("http") else site + url)
		"patch":
			_prepare()


## 서버에 새 빌드가 있는지 확인
func check() -> void:
	if state in [State.DISABLED, State.CHECKING, State.PREPARING, State.DOWNLOADING, State.READY]:
		return
	var p := platform()
	if p == "":
		_set_state(State.IDLE, "이 기기는 업데이트를 지원하지 않아요")
		return
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = TIMEOUT
		add_child(_http)
		_http.request_completed.connect(_on_manifest)
	_set_state(State.CHECKING)
	var url := "%s/update/%s/manifest.json?t=%d" % [site, p, int(Time.get_unix_time_from_system())]
	if _http.request(url) != OK:
		_set_state(State.IDLE, "업데이트 정보를 받을 수 없어요")


func _on_manifest(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_set_state(State.IDLE, "업데이트 정보를 받을 수 없어요")      # 오프라인 등: 조용히
		return
	var d = JSON.parse_string(body.get_string_from_utf8())
	if typeof(d) != TYPE_DICTIONARY:
		_set_state(State.IDLE, "업데이트 정보가 올바르지 않아요")
		return
	apply_manifest(d)


## 받은 파일 목록으로 상태 결정 (시험에서도 직접 부름)
func apply_manifest(d: Dictionary) -> void:
	manifest = d
	latest = int(d.get("build", 0))
	_set_state(State.AVAILABLE if has_update() else State.UP_TO_DATE)


# ---------------------------------------------------------------- 바뀐 파일 찾기 (스레드: 파일 해시)
func _prepare() -> void:
	_set_state(State.PREPARING)
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	_thread = Thread.new()
	_thread.start(_diff.bind(manifest.get("files", {}), UpdateBoot.patch_files.duplicate()))


## 새 업데이트 팩에 넣을 파일과, 그중 받아야 할 파일을 고른다
##   팩에 이미 같은 내용이 있으면 재사용, 설치본과 같으면 넣지 않음, 나머지는 받기
static func diff(files: Dictionary, old_patch: Dictionary) -> Dictionary:
	var keep := {}
	var download := []
	for path in files:
		if path in FULL_ONLY:
			continue
		var info: Dictionary = files[path]
		var md5 := String(info.get("md5", ""))
		if old_patch.has(path):
			if String(old_patch[path]) == md5:
				keep[path] = md5
				continue
		elif FileAccess.get_md5("res://" + path) == md5:
			continue
		keep[path] = md5
		download.append([path, info])
	return {"files": keep, "download": download}


func _diff(files: Dictionary, old_patch: Dictionary) -> void:
	var plan := diff(files, old_patch)
	_after_diff.call_deferred(plan)


func _after_diff(plan: Dictionary) -> void:
	_thread.wait_to_finish()
	_plan = plan
	_queue = plan.download.duplicate()
	download_count = _queue.size()
	download_bytes = 0
	for item in _queue:
		download_bytes += int(item[1].get("size", 0))
	_done_bytes = 0
	DirAccess.make_dir_recursive_absolute(UpdateBoot.DIR + "dl/")
	_set_state(State.DOWNLOADING)
	print("[update] 빌드 %d: 바뀐 파일 %d개 (%s) 받기, 팩 전체 %d개" % [latest, download_count, _size_text(download_bytes), plan.files.size()])
	_next_download()


# ---------------------------------------------------------------- 받기
func _next_download() -> void:
	if _queue.is_empty():
		_build_pack()
		return
	_cur = _queue.pop_front()
	var info: Dictionary = _cur[1]
	if _dl == null:
		_dl = HTTPRequest.new()
		_dl.timeout = 300.0
		_dl.use_threads = true
		add_child(_dl)
		_dl.request_completed.connect(_on_file)
	_dl.download_file = _dl_path(String(info.md5))
	var base := String(manifest.get("files_url", "files/"))
	var url := "%s/update/%s/%s%s" % [site, platform(), base, info.md5]
	if _dl.request(url) != OK:
		_fail("업데이트를 받을 수 없어요")


func _process(_delta: float) -> void:
	if state == State.DOWNLOADING and _dl and download_bytes > 0:
		var now := _done_bytes + maxi(_dl.get_downloaded_bytes(), 0)
		progress.emit(clampf(float(now) / download_bytes, 0.0, 1.0))


func _on_file(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	var info: Dictionary = _cur[1]
	var path := _dl_path(String(info.md5))
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(path)
		_fail("받는 중 문제가 생겼어요 (다시 눌러 주세요)")
		return
	if FileAccess.get_sha256(path) != String(info.get("sha256", "")):
		DirAccess.remove_absolute(path)
		_fail("받은 파일이 손상됐어요 (다시 눌러 주세요)")
		return
	_done_bytes += int(info.get("size", 0))
	_next_download()


func _dl_path(md5: String) -> String:
	return UpdateBoot.DIR + "dl/" + md5


# ---------------------------------------------------------------- 업데이트 팩 만들기
func _build_pack() -> void:
	var name := "patch-%d.pck" % latest
	var part := UpdateBoot.DIR + name + ".part"
	var pk := PCKPacker.new()
	if pk.pck_start(part) != OK:
		_fail("업데이트 팩을 만들 수 없어요")
		return
	var downloaded := {}
	for item in _plan.download:
		downloaded[item[0]] = _dl_path(String(item[1].md5))
	for path in _plan.files:
		# 받은 파일, 아니면 지금 팩에 들어 있는 같은 내용(res:// 로 읽힘)
		var src: String = downloaded.get(path, "res://" + path)
		if pk.add_file("res://" + path, src) != OK:
			DirAccess.remove_absolute(part)
			_fail("업데이트 팩을 만들 수 없어요 (%s)" % path)
			return
	if pk.flush() != OK:
		DirAccess.remove_absolute(part)
		_fail("업데이트 팩을 저장할 수 없어요")
		return
	var final := UpdateBoot.DIR + name
	if final.get_file() == UpdateBoot.patch_file:
		_fail("이미 적용된 업데이트예요")
		return
	DirAccess.remove_absolute(final)
	if DirAccess.rename_absolute(part, final) != OK:
		_fail("업데이트 팩을 저장할 수 없어요")
		return
	var f := FileAccess.open(UpdateBoot.STATE_FILE, FileAccess.WRITE)
	if f == null:
		_fail("업데이트 정보를 저장할 수 없어요")
		return
	f.store_string(JSON.stringify({
		"build": latest,
		"base_build": UpdateBoot.base_build,
		"engine": UpdateBoot.engine_version(),
		"file": name,
		"files": _plan.files,
	}))
	f.close()
	DirAccess.remove_absolute(UpdateBoot.TRY_FILE)
	for path in downloaded.values():
		DirAccess.remove_absolute(path)
	progress.emit(1.0)
	_set_state(State.READY)
	finished.emit(true, "업데이트를 받았어요. 다시 시작하면 적용돼요")


## 받아 둔 업데이트를 적용하려고 게임을 다시 켠다 (Android 는 다시 켜는 기능이 없어 종료만)
func restart() -> void:
	if OS.has_feature("pc"):
		OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


func _fail(msg: String) -> void:
	_set_state(State.FAILED, msg)
	finished.emit(false, msg)


func _set_state(s: State, msg := "") -> void:
	state = s
	message = msg
	changed.emit()


static func _size_text(bytes: int) -> String:
	if bytes >= 1048576:
		return "%.1f MB" % (bytes / 1048576.0)
	return "%d KB" % maxi(1, ceili(bytes / 1024.0))
