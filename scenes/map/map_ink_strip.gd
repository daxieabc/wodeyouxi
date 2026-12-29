extends Control
## The raised edge of the map legend, painted underneath its six landmarks.
const STYLE := preload("res://scenes/map/map_cartographer_style.gd")
const QUILL := preload("res://assets/ui/map_icons/route_quill.svg")
const STROKE := preload("res://assets/ui/map_icons/route_stroke.svg")
const UNDO := preload("res://assets/ui/map_icons/route_undo.svg")
const ERASER := preload("res://assets/ui/map_icons/route_eraser.svg")
const OPEN_WIDTH := 388
const FOLDED_WIDTH := 104
const HEIGHT := 44
const FEATHER_TINT := [Color.WHITE, Color("ffe4bb"), Color("dbe5ff")]

var chapter := 0
var _outline := PackedVector2Array()

func fit(footer: TextureRect, expanded: bool) -> void:
	size = Vector2(OPEN_WIDTH if expanded else FOLDED_WIDTH, HEIGHT)
	# Leave the end ornament and the full height of each legend button free.
	position = Vector2(footer.position.x + footer.size.x - 56 - size.x, footer.position.y + 8 - HEIGHT)
	_outline = _edge(size.x, expanded)
	queue_redraw()

func _has_point(point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(point, _outline)

func _edge(w: float, expanded: bool) -> PackedVector2Array:
	var edge := PackedVector2Array([
		Vector2(0,44), Vector2(4,42), Vector2(5,38), Vector2(8,37),
		Vector2(9,31), Vector2(8,28), Vector2(11,26), Vector2(11,20),
		Vector2(15,19), Vector2(15,15), Vector2(19,14), Vector2(20,10),
		Vector2(25,9), Vector2(26,6), Vector2(34,5), Vector2(37,3), Vector2(47,2),
	])
	if expanded:
		edge.append_array(PackedVector2Array([
			Vector2(78,3), Vector2(80,4), Vector2(102,4), Vector2(105,2),
			Vector2(149,2), Vector2(151,3), Vector2(192,3), Vector2(195,5),
			Vector2(202,5), Vector2(205,3), Vector2(224,2), Vector2(227,3),
			Vector2(270,3), Vector2(274,2), Vector2(312,2), Vector2(316,3),
		]))
	edge.append_array(PackedVector2Array([
		Vector2(w-44,3), Vector2(w-39,2), Vector2(w-17,2), Vector2(w-14,4),
		Vector2(w-8,3), Vector2(w-5,6), Vector2(w-4,11), Vector2(w-3,17),
		Vector2(w-2,19), Vector2(w-2,40), Vector2(w,44),
	]))
	return edge

func _draw() -> void:
	if _outline.is_empty(): return
	var colors := STYLE.palette(chapter)
	# Sample unprinted fibres from this chapter's original parchment. Continue
	# past the torn top of the footer without drawing a line across the join.
	var strip := STYLE.strip(chapter)
	var polygon := _outline.duplicate()
	polygon.append(Vector2(size.x, 52))
	polygon.append(Vector2(0, 52))
	var uv := PackedVector2Array()
	for point in polygon:
		var sample := Vector2(strip.region.end.x - 94, strip.region.position.y + 25)
		sample += (point - Vector2(size.x, 0)) * Vector2(1.24, 1.52)
		uv.append(sample / strip.atlas.get_size())
	draw_polyline(_outline, Color(colors.ink, 0.14), 4.0)
	draw_polygon(polygon, PackedColorArray([Color.WHITE]), uv, strip.atlas)
	draw_polyline(_outline, Color(colors.ink, 0.82), 1.0)
	# A small folded corner catches the light just beyond the arrow.
	var x := size.x - 6.0
	draw_colored_polygon(PackedVector2Array([Vector2(x-9,13), Vector2(x-1,5), Vector2(x+1,17)]), Color(colors.shade, 0.38))
	draw_colored_polygon(PackedVector2Array([Vector2(x-9,12), Vector2(x-2,5), Vector2(x,14)]), colors.paper.lightened(0.48))
	draw_line(Vector2(x-9,12), Vector2(x,14), Color(colors.shade, 0.8))
	if size.x == OPEN_WIDTH:
		draw_rect(Rect2(151, 14, 1, 19), Color(colors.muted, 0.76))

func style_button(button: Button, icon: Texture2D, tint: Color) -> void:
	var colors := STYLE.palette(chapter)
	button.icon = icon
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_constant_override("h_separation", 7)
	for state in ["normal", "disabled", "hover", "pressed", "hover_pressed", "focus"]:
		var face := StyleBoxFlat.new()
		face.set_content_margin_all(0)
		face.anti_aliasing = false
		face.draw_center = false
		if state in ["hover", "pressed", "hover_pressed", "focus"]:
			face.border_width_bottom = 2 if state != "focus" else 1
			face.border_color = Color(colors.dark, 0.60)
			face.expand_margin_left = -9
			face.expand_margin_right = -9
			face.expand_margin_bottom = -2
		if button.toggle_mode and state in ["pressed", "hover_pressed"]:
			face.draw_center = true
			face.bg_color = Color("d898404a")
			face.border_color = Color("a65b2e")
			face.expand_margin_left = -3
			face.expand_margin_right = -3
			face.set_corner_radius_all(12)
		button.add_theme_stylebox_override(state, face)
	button.add_theme_color_override("font_color", colors.ink)
	button.add_theme_color_override("font_disabled_color", colors.muted)
	button.add_theme_color_override("icon_normal_color", tint)
	button.add_theme_color_override("icon_disabled_color", Color(tint, 0.52))
	for state in ["hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_color_override("font_" + state + "_color", colors.ink.darkened(0.24))
		button.add_theme_color_override("icon_" + state + "_color", tint.darkened(0.12))
