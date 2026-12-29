extends RefCounted

const INK := Color("111b20")
const TEXT := Color("f7f8ee")
const MUTED := Color("dce5df")

static func apply(control: Control, size := 16) -> void:
	control.add_theme_font_override("font", MapArt.map_font())
	control.add_theme_font_size_override("font_size", size)
	control.add_theme_color_override("font_outline_color", INK)
	control.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.04, 0.9))
	control.add_theme_constant_override("outline_size", 2)
	control.add_theme_constant_override("shadow_offset_x", 1)
	control.add_theme_constant_override("shadow_offset_y", 1)
