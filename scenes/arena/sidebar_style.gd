extends RefCounted

static func style(fill := Color("eee9d4"), border := Color("557878"), radius := 16) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = border
	result.set_border_width_all(2)
	result.set_corner_radius_all(radius)
	result.corner_radius_top_right = maxi(4, radius - 6)
	result.corner_radius_bottom_left = maxi(4, radius - 6)
	result.corner_detail = 1
	result.anti_aliasing = false
	return result

static func label(parent: Node, text: String, at: Vector2, dimensions: Vector2, color := Color("363744"), font_size := 20) -> Label:
	var result := Label.new()
	result.text = text
	result.position = at
	result.size = dimensions
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result.add_theme_color_override("font_color", color)
	result.add_theme_font_size_override("font_size", font_size)
	parent.add_child(result)
	preload("res://scenes/ui/localized_layout.gd").bind(result, dimensions, font_size)
	return result

static func background(parent: Control) -> void:
	parent.theme = MapArt.paper_theme()
	parent.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var panel := Panel.new()
	panel.size = parent.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := style()
	paper.shadow_color = Color(0.18, 0.29, 0.22, 0.24)
	paper.shadow_offset = Vector2(0, 3)
	panel.add_theme_stylebox_override("panel", paper)
	parent.add_child(panel)
