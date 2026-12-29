extends Button
## A branch is one large hit target, with a live preview using the real sprite.
const PIXEL := preload("res://scenes/ui/pixel_style.gd")
const STYLE := preload("res://scenes/ui/evolution_style.gd")
const SPECIMEN := preload("res://scenes/bestiary/specimen_sprite.gd")
const DIMENSIONS := Vector2(380, 342)
var _tint := STYLE.ACCENT
var _specimen := SPECIMEN.new()
var _stamp := TextureRect.new()
var _title := Label.new()
var _summary := Label.new()
var _ink := STYLE.TEXT

func _ready() -> void:
	custom_minimum_size = DIMENSIONS
	size = DIMENSIONS
	clip_contents = true
	toggle_mode = true
	set_meta("pixel_ui", true)
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	focus_mode = Control.FOCUS_ALL
	for label in [_title, _summary]:
		add_child(label)
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_override("font", PIXEL.font())
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", STYLE.TEXT)
	_title.name = "BranchName"
	_title.position = Vector2(12, 130)
	_title.size = Vector2(356, 42)
	_summary.name = "BranchDescription"
	_summary.position = Vector2(16, 183)
	_summary.size = Vector2(348, 142)
	_summary.add_theme_constant_override("line_spacing", 5)
	_stamp.position = Vector2(22, 23)
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stamp)
	_specimen.set_meta("hero_preview", true)
	add_child(_specimen)

func present(stats: UnitStats, branch: int, data: Dictionary, title_size: int) -> void:
	_tint = STYLE.color(data.element)
	_ink = _tint.lightened(.6)
	_stamp.texture = STYLE.stamp(data.element, 3)
	_title.text = data.name
	_title.add_theme_font_size_override("font_size", title_size)
	_title.add_theme_color_override("font_color", _ink)
	_summary.text = data.description
	accessibility_name = "%s · %s" % [_title.text, _summary.text]
	# Use an isolated copy. Choosing a preview never mutates the board or profile.
	var sample := stats.duplicate() as UnitStats
	sample.evolution_branch = branch
	_specimen.configure_preview(sample, true)
	_specimen.facing = &"down_right" if branch == 0 else &"down_left"
	_specimen.preview_action(&"idle")
	var zoom := 108.0 / stats.get_body_extent()
	_specimen.set_preview_zoom(zoom)
	_specimen.position = Vector2(DIMENSIONS.x * .5, roundf(111 - 16 * zoom))
	var base := Color("283d53")
	add_theme_stylebox_override("normal", STYLE.relief(base.lerp(_tint, .025)))
	add_theme_stylebox_override("hover", STYLE.relief(base.lerp(_tint, .105), _tint))
	add_theme_stylebox_override("pressed", STYLE.relief(base.lerp(_tint, .13), _ink, 2))
	add_theme_stylebox_override("hover_pressed", STYLE.relief(base.lerp(_tint, .14), _ink, 2))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	queue_redraw()

func set_chosen(value: bool) -> void:
	set_pressed_no_signal(value)
	queue_redraw()

func _draw() -> void:
	STYLE.flag(self, Vector2(18, 18), _tint)
	# Stepped sun behind the specimen, matching the element banner.
	var at := Vector2(190, 65)
	for y in range(-13, 14):
		var w := roundf(sqrt(14 * 14 - y * y)) * 4.0
		draw_rect(Rect2(at.x - w, at.y + y * 4, w * 2, 4), Color(_tint, .3 - y * .009))
	_draw_island()
	for point: Vector2 in [Vector2(99, 57), Vector2(263, 34), Vector2(276, 91), Vector2(110, 107)]:
		draw_rect(Rect2(point - Vector2(4, 1), Vector2(10, 4)), Color(_tint, .64))
		draw_rect(Rect2(point - Vector2(1, 4), Vector2(4, 10)), Color(_tint, .64))
	draw_rect(Rect2(38, 178, 143, 1), Color(_ink, .32))
	draw_rect(Rect2(199, 178, 143, 1), Color(_ink, .32))
	draw_rect(Rect2(188, 176, 5, 5), Color(_ink, .56))
	if button_pressed:
		draw_rect(Rect2(22, 1, 336, 3), _tint.darkened(.18))
		draw_style_box(STYLE.relief(STYLE.ACCENT, STYLE.FRAME, 3), Rect2(324, 16, 38, 38))
		for step in 7:
			draw_rect(Rect2(332 + step * 3, 36 - absi(step - 2) * 3, 5, 5), STYLE.FRAME)

func _draw_island() -> void:
	# A grass shelf over a shaded cross-section of earth, with a stepped rim.
	var turf := Color("89aa53").lerp(_tint, .14)
	var rows := [58, 66, 72, 76, 76, 76, 76, 74, 72, 69, 66, 62, 58, 52]
	for i in rows.size():
		var w: int = rows[i]
		draw_rect(Rect2(188 - w, 100 + i * 2, 4 + w * 2, 2), STYLE.FRAME)
		if i == 0 or i == rows.size()-1: continue
		var color := turf
		match i:
			1, 2: color = turf.lightened(.29)
			7, 8: color = turf.darkened(.33)
			9, 10: color = Color("ac7547")
			11, 12: color = Color("744635")
		draw_rect(Rect2(190 - w, 100 + i * 2, w * 2, 2), color)
	for x in [127, 135, 155, 180, 212, 238, 245]:
		draw_rect(Rect2(x, 118, 5, 3), turf.darkened(.4))
		draw_rect(Rect2(x + 7, 120, 4, 3), Color("d59455"))
	for x in [128, 142, 231, 251]:
		draw_rect(Rect2(x, 101, 4, 5), turf.darkened(.2))
		draw_rect(Rect2(x - 2, 99, 3, 5), turf.lightened(.35))
		draw_rect(Rect2(x + 4, 97, 3, 7), turf.lightened(.19))
	for i in 4:
		var w := 42 - absi(1 - i) * 8
		draw_rect(Rect2(190 - w, 106 + 2 * i, w * 2, 2), Color(STYLE.FRAME, .45))
