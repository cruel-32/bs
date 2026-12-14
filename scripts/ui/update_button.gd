extends VBoxContainer
## 업데이트 버튼 (scenes/ui/update_button.tscn) — 화면만 담당, 기능은 자동 로드 Updater 에 있음.
## 어느 씬에든 이 씬을 넣기만 하면 동작한다.

@onready var button: Button = $Button
@onready var bar: ProgressBar = $Bar
@onready var label: Label = $Status


func _ready() -> void:
	button.pressed.connect(Updater.start)
	Updater.changed.connect(_refresh)
	Updater.progress.connect(func(r: float): bar.value = r * 100.0)
	_refresh()


func _refresh() -> void:
	button.text = Updater.button_text()
	button.disabled = not Updater.can_press()
	var busy: bool = Updater.state in [Updater.State.DOWNLOADING, Updater.State.PREPARING]
	bar.visible = busy
	if not busy:
		bar.value = 0.0
	label.text = Updater.status_text()
	label.visible = label.text != ""
	# 새 버전이 있으면 노란 글씨로 눈에 띄게
	var hot: bool = Updater.has_update() or Updater.state == Updater.State.READY
	button.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3) if hot else Color(1, 1, 1))
