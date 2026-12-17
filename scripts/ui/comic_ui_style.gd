extends RefCounted
## 만화/웹툰풍 UI 공통 스타일·폰트·텍스처 헬퍼
## docs/hero_toon_ui.md 및 scripts/ui/toon.gd 규칙(Black Han Sans / Pretendard ExtraBold / Bangers, 먹선 #111111)을 따른다.

const Toon := preload("res://scripts/ui/toon.gd")
const COMIC_DIR := "res://assets/ui/comic/"
const HUD_DIR := "res://assets/ui/hud/"

const INK := Toon.INK
const SUB_INK := Color(0.24, 0.22, 0.20, 1.0)
const WHITE := Color(1.0, 1.0, 1.0, 1.0)
const GOLD := Toon.GOLD
const CREAM := Toon.PAPER
const DIM_BG := Color(0.05, 0.08, 0.14, 0.52)

static var _tex_cache := {}
static var _bangers_tracked: Font = null


static func display_font() -> Font:
	return Toon.headline


static func body_font() -> Font:
	return Toon.BODY


static func bangers_font() -> Font:
	if _bangers_tracked == null:
		_bangers_tracked = Toon.tracked(Toon.DAMAGE, 1)
	return _bangers_tracked


static func tex(name_: String) -> Texture2D:
	var key := "c:" + name_
	if not _tex_cache.has(key):
		var path := COMIC_DIR + name_ + ".png"
		_tex_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[key]


static func hud_tex(name_: String) -> Texture2D:
	var key := "h:" + name_
	if not _tex_cache.has(key):
		var path := HUD_DIR + name_ + ".png"
		_tex_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[key]


static func apply_label_style(
	lbl: Label,
	size: int,
	color := INK,
	outline_size := 0,
	font_override: Font = null,
	shadow_offset := Vector2i.ZERO
) -> void:
	var f := font_override if font_override != null else body_font()
	if f != null:
		lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	if outline_size > 0:
		lbl.add_theme_constant_override("outline_size", outline_size)
		lbl.add_theme_color_override("font_outline_color", INK)
	var sh := shadow_offset
	if sh == Vector2i.ZERO and outline_size >= 4:
		var px := int(clampf(roundf(float(size) * 0.075), 1.0, 4.0))
		sh = Vector2i(px, px)
	if sh != Vector2i.ZERO:
		lbl.add_theme_constant_override("shadow_offset_x", sh.x)
		lbl.add_theme_constant_override("shadow_offset_y", sh.y)
		lbl.add_theme_color_override("font_shadow_color", INK)


static func make_label(
	text_: String,
	size: int,
	color := INK,
	outline_size := 0,
	align := HORIZONTAL_ALIGNMENT_LEFT,
	shadow_offset := Vector2i.ZERO
) -> Label:
	var lbl := Label.new()
	lbl.text = text_
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	apply_label_style(lbl, size, color, outline_size, body_font(), shadow_offset)
	return lbl


static func make_display_label(
	text_: String,
	size: int,
	color := WHITE,
	outline_size := 8,
	align := HORIZONTAL_ALIGNMENT_CENTER,
	shadow_offset := Vector2i.ZERO
) -> Label:
	var lbl := Label.new()
	lbl.text = text_
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	apply_label_style(lbl, size, color, outline_size, display_font(), shadow_offset)
	return lbl


static func make_bangers_label(
	text_: String,
	size: int,
	color := GOLD,
	outline_size := 5,
	align := HORIZONTAL_ALIGNMENT_CENTER
) -> Label:
	var lbl := Label.new()
	lbl.text = text_
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	apply_label_style(lbl, size, color, outline_size, bangers_font())
	return lbl


static func make_panel(tex_name: String, margin := 24) -> NinePatchRect:
	var np := NinePatchRect.new()
	np.texture = tex(tex_name)
	np.patch_margin_left = margin
	np.patch_margin_top = margin
	np.patch_margin_right = margin
	np.patch_margin_bottom = margin
	np.mouse_filter = Control.MOUSE_FILTER_STOP
	return np


static func make_comic_button(
	tex_name: String,
	label_text: String,
	btn_size: Vector2,
	font_size := 17,
	text_color := WHITE,
	outline_size := 4
) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = tex(tex_name)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.custom_minimum_size = btn_size
	b.size = btn_size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var lbl := make_display_label(label_text, font_size, text_color, outline_size, HORIZONTAL_ALIGNMENT_CENTER)
	lbl.name = "Label"
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.offset_bottom = -2
	b.add_child(lbl)
	b.mouse_entered.connect(func(): b.modulate = Color(1.07, 1.07, 1.07))
	b.mouse_exited.connect(func(): b.modulate = Color.WHITE)
	b.button_down.connect(func(): b.modulate = Color(0.88, 0.88, 0.90))
	b.button_up.connect(func(): b.modulate = Color(1.07, 1.07, 1.07) if b.is_hovered() else Color.WHITE)
	return b


static func make_icon_button(tex_name: String, btn_size: Vector2, tooltip := "") -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = tex(tex_name)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.custom_minimum_size = btn_size
	b.size = btn_size
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tooltip
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.mouse_entered.connect(func(): b.modulate = Color(1.08, 1.08, 1.08))
	b.mouse_exited.connect(func(): b.modulate = Color.WHITE)
	b.button_down.connect(func(): b.modulate = Color(0.86, 0.86, 0.88))
	b.button_up.connect(func(): b.modulate = Color.WHITE)
	return b
