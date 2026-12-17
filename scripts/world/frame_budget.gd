extends RefCounted
## 실제 프레임 간격을 2초 단위로 평가한다. 모드 변경 직후 한 구간은 무시한다.
const SCALES := [0.65, 0.75, 0.85, 1.0]
const SHADOWS := [28.0, 35.0, 45.0, 60.0]
var log_path := ""
var retry_windows := 30
var level := 3
var adaptive := false
var samples := PackedFloat32Array()
var elapsed := 0.0
var slow := 0
var stable := 0
var settling := true
var average := 0.0
var p95 := 0.0
var p99 := 0.0
var worst := 0.0
var stream_peak := 0.0
var log_file: FileAccess
var recorded := 0.0
var initial_cap := 0


func configure(mobile: bool, quality: int) -> void:
	initial_cap = Engine.max_fps
	adaptive = mobile and initial_cap == 0
	level = 1 if quality == 1 else 3


func target() -> int:
	return 30 if level == 0 else 60


func apply(view: Viewport, sun: DirectionalLight3D) -> void:
	if not adaptive:
		return
	Engine.max_fps = target()
	view.scaling_3d_scale = SCALES[level]
	view.msaa_3d = Viewport.MSAA_2X if level == 3 else Viewport.MSAA_DISABLED
	sun.directional_shadow_max_distance = SHADOWS[level]


func reset_window() -> void:
	samples.clear()
	elapsed = 0
	stream_peak = 0


func interrupt() -> void:
	reset_window()
	slow = 0
	stable = 0
	settling = true


func sample(ms: float, stream_ms: float) -> bool:
	if ms <= 0:
		return false
	samples.append(ms)
	elapsed += ms
	stream_peak = maxf(stream_peak,stream_ms)
	if elapsed < 2000:
		return false
	samples.sort()
	average = elapsed / samples.size()
	p95 = samples[ceili(samples.size()*0.95)-1]
	p99 = samples[ceili(samples.size()*0.99)-1]
	worst = samples[-1]
	return true


func adjust() -> bool:
	if not adaptive or settling:
		settling = false
		return false
	var budget := 1000.0 / target()
	slow = slow+1 if average > budget*1.12 or p95 > budget*1.45 else 0
	stable = stable+1 if average < budget*1.05 and p95 < budget*1.14 else 0
	if slow >= 2 and level > 0:
		level -= 1
	elif level == 0 and stable >= retry_windows:
		# 30 FPS 제한 중에는 렌더링 여유를 직접 알 수 없어 복귀 간격을 늘린다.
		retry_windows = mini(150,retry_windows*2)
		level = 1
	elif stable >= 10 and level > 0 and level < 3:
		level += 1
	else:
		return false
	interrupt()
	return true


func toggle_log() -> void:
	if log_file:
		log_file.close()
		log_file = null
		return
	log_path = "user://frame_times_%d_%d.csv" % [int(Time.get_unix_time_from_system()),Time.get_ticks_usec()]
	log_file = FileAccess.open(log_path,FileAccess.WRITE)
	if log_file:
		recorded = 0
		reset_window()
		log_file.store_line("seconds,cap,scale,mean_ms,p95_ms,p99_ms,max_ms,stream_max_ms,static_mib,draw_calls,primitives,x,z")


func record(scale: float, memory: float, draws: int, primitives: int, pos: Vector3) -> void:
	if not log_file:
		return
	recorded += elapsed/1000.0
	log_file.store_line("%.3f,%d,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.1f,%d,%d,%.1f,%.1f" % [
		recorded,Engine.max_fps,scale,average,p95,p99,worst,stream_peak,memory,draws,primitives,pos.x,pos.z])
	if recorded >= 1200:
		toggle_log()
	elif int(recorded/30) != int((recorded-elapsed/1000.0)/30):
		log_file.flush()
