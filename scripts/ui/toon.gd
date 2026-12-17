extends RefCounted

const INK := Color("#111111")
const PAPER := Color("#fffdf5")
const GOLD := Color("#ffe047")
const BLUE := Color("#38bdf8")
const RED := Color("#e63946")
const BURST := preload("res://assets/ui/toon/attack_starburst_base.svg")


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
	b.add_theme_font_size_override("font_size", font_size)
	for state in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = fill.lightened(0.3) if state == "hover" else fill
		box.border_color = INK
		box.set_border_width_all(3)
		box.set_content_margin_all(6)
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
