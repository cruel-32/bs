extends RefCounted

const INK := Color("#111111")
const PAPER := Color("#fffdf5")
const GOLD := Color("#ffe047")
const BLUE := Color("#38bdf8")
const RED := Color("#e63946")
const BURST := preload("res://assets/ui/toon/attack_starburst_base.svg")
const HERO := preload("res://assets/ui/toon/jinah.png")
const BODY := preload("res://assets/fonts/Pretendard-ExtraBold.woff2")
const DISPLAY := preload("res://assets/fonts/BlackHanSans-Regular.ttf")
const DAMAGE := preload("res://assets/fonts/Bangers-Regular.ttf")
static var headline := tracked(DISPLAY, -1)
static var dialogue := tracked(BODY, -1)


static func tracked(base: Font, spacing: int) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = base
	font.spacing_glyph = spacing
	font.fallbacks = [BODY] if base != BODY else []
	return font


## 같은 기준선과 정렬을 사용해 그림자 → 검은 외곽선 → 글자 순서로 그린다.
static func lettering(canvas: Control, font: Font, at: Vector2, text: String, fs: int,
		fill: Color, stroke: int, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	if stroke > 0:
		var ink := Color(INK, fill.a)
		var offset := Vector2.ONE * clampf(roundf(fs * 0.075), 1, 4)
		canvas.draw_string_outline(font, at + offset, text, align, width, fs, stroke, ink)
		canvas.draw_string_outline(font, at, text, align, width, fs, stroke, ink)
	canvas.draw_string(font, at, text, align, width, fs, fill)


static func plate(canvas: Control, rect: Rect2, fill: Color, lean := 6.0, dots := false) -> void:
	var p := rect.position
	var e := rect.end
	var points := PackedVector2Array([p + Vector2(lean, 0), Vector2(e.x, p.y),
		e - Vector2(lean, 0), Vector2(p.x, e.y)])
	var shadow := points.duplicate()
	for i in shadow.size():
		shadow[i] += Vector2(4, 4)
	if fill.a == 1.0:
		canvas.draw_colored_polygon(shadow, INK)
	canvas.draw_colored_polygon(points, fill)
	points.append(points[0])
	canvas.draw_polyline(points, INK, 4, true)
	if dots:
		for row in range(6, int(rect.size.y) - 3, 6):
			for col in range(8, mini(int(rect.size.x) - 8, 52) - row / 2, 6):
				canvas.draw_circle(Vector2(e.x - lean - col, p.y + row), 1.4, Color(0, 0, 0, 0.2))


static func button(b: Button, fill: Color, font_size := 16) -> void:
	b.add_theme_font_override("font", DISPLAY)
	b.add_theme_font_size_override("font_size", font_size)
	for state in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = fill.lightened(0.3) if state == "hover" else fill
		box.border_color = INK
		box.set_border_width_all(3)
		box.set_content_margin_all(8)
		box.shadow_color = INK
		box.shadow_offset = Vector2(4, 4) if "pressed" not in state else Vector2.ONE
		box.shadow_size = 1
		box.skew = Vector2(-0.11, 0)
		b.add_theme_stylebox_override(state, box)
		b.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", INK)
	b.add_theme_color_override("font_focus_color", INK)


## 모바일 화면의 물리 픽셀을 프로젝트의 논리 좌표로 변환한다.
static func safe_rect(viewport: Viewport) -> Rect2:
	var full := viewport.get_visible_rect()
	if not OS.has_feature("mobile"):
		return full
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if not safe.has_area():
		return full
	var logical := viewport.get_screen_transform().affine_inverse() * safe
	return full.intersection(logical) if full.intersects(logical) else full
