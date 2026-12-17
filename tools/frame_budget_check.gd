extends SceneTree
## 합성 시간으로 정책과 기록만 검증한다. 기기의 성능 측정값이 아니다.
const Budget := preload("res://scripts/world/frame_budget.gd")


func window(budget, ms: float) -> void:
	while not budget.sample(ms,1.0):
		pass
	budget.adjust()
	budget.reset_window()


func _initialize() -> void:
	var budget := Budget.new()
	budget.configure(true,2)
	assert(budget.adaptive)
	for i in 9:
		window(budget,25.0)
	assert(budget.level == 0 and budget.target() == 30)
	for i in 31:
		window(budget,33.3)
	assert(budget.level == 1 and budget.target() == 60)
	for i in 22:
		window(budget,16.67)
	assert(budget.level == 3)
	budget.interrupt()
	budget.toggle_log()
	assert(budget.log_file != null)
	for i in 600:
		for j in 100:
			budget.sample(10 if j < 99 else 1010,2.5)
		assert(budget.p95 == 10 and budget.p99 == 10 and budget.worst == 1010)
		budget.record(1.0,20,100,200,Vector3.ZERO)
		budget.reset_window()
	assert(budget.log_file == null and budget.recorded == 1200)
	var rows := FileAccess.get_file_as_string(budget.log_path).split("\n",false)
	assert(rows.size() == 601 and rows[-1].begins_with("1200.000,"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(budget.log_path))
	print("Frame budget checks passed")
	quit()
