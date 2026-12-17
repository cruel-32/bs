extends Control

const Toon := preload("res://scripts/ui/toon.gd")
var anchor: Vector3
var rise := 0.0


func show_hit(pos: Vector3, value: int, color: Color, strong: bool) -> void:
	add_to_group("battle_overlay")
	anchor = pos
	mouse_filter = MOUSE_FILTER_IGNORE
	rotation_degrees = -5
	var burst := TextureRect.new()
	burst.texture = preload("res://assets/ui/toon/pop_starburst_header_empty.png")
	burst.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	burst.size = Vector2(142, 106) if strong else Vector2(109, 78)
	burst.position = -burst.size * 0.5
	burst.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(burst)
	var label := Label.new()
	label.text = str(value) + ("!" if strong else "")
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 54 if strong else 42)
	label.add_theme_constant_override("outline_size", 14 if strong else 12)
	label.add_theme_color_override("font_outline_color", Toon.INK)
	label.add_theme_color_override("font_shadow_color", Toon.INK)
	label.add_theme_constant_override("shadow_offset_x", 4)
	label.add_theme_constant_override("shadow_offset_y", 5)
	label.add_theme_constant_override("shadow_outline_size", 7)
	var font := FontVariation.new()
	font.base_font = Toon.DAMAGE
	font.spacing_glyph = 1
	font.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-0.12, 1), Vector2.ZERO)
	label.add_theme_font_override("font", font)
	add_child(label)
	label.position = -label.get_combined_minimum_size() * 0.5 - Vector2(4, 2)
	var material_fx := ShaderMaterial.new()
	material_fx.shader = preload("res://shaders/toon_damage.gdshader")
	material_fx.set_shader_parameter("height", label.get_combined_minimum_size().y)
	material_fx.set_shader_parameter("strong", strong)
	material_fx.set_shader_parameter("tint", color if color.b > color.r or color.g < 0.5 else Color.WHITE)
	label.material = material_fx
	_process(0)
	scale = Vector2.ONE * 0.3
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE * 1.35, 0.08).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(self, "scale", Vector2.ONE, 0.08)
	tw.tween_property(self, "rise", 65.0, 0.49)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.49)
	tw.tween_callback(queue_free)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	visible = camera != null and not camera.is_position_behind(anchor)
	if visible:
		position = camera.unproject_position(anchor) - Vector2(0, rise)
