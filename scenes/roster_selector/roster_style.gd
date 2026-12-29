extends RefCounted
## Flax paper and painted wood for planning at the expedition camp.
const PIXELS = preload("res://scenes/ui/pixel_style.gd")
const CAMP = preload("res://scenes/collection/observation_style.gd")
const INK := Color("283e32")
const MUTED := Color("52624f")
const LIGHT := Color("fff4db")
const PAPER := Color("f1e9d6")
const EDGE := Color("a69d83")
const SHEET_EDGE := Color("8a987e")
const DRAWER := Color("e6e3d1")
const SOFT := Color("dfe5d7")
const LOCKED := Color("d4dbce")
const LOCKED_INK := Color("536456")
const MOSS := Color("52694d")
const MOSS_EDGE := Color("708664")
const ACTIVE_PAPER := Color("e3ebd3")
const RECOMMENDATION_SELECTED := Color("c2cfb2")
const GOLD := Color("a78551")
const WARNING := Color("914e3d")
const SHADE := Color("2c3c31ba")
const COST_INK := UnitCard.RARITY_INK
const COST_PAPER := UnitCard.STONE_RARITY_PAPER
const PORTRAIT_PAPER := UnitCard.RARITY_PAPER
const PALE_WOOD := Color("dbcaac")

static var _paper_faces: Dictionary = {}
static var _wood_faces: Dictionary = {}
static var _grain: Image
static var _focus: StyleBoxFlat
static var _empty_focus := StyleBoxEmpty.new()

static func surface(fill := PAPER, edge := EDGE) -> StyleBoxTexture:
	var key := [fill, edge]
	if _paper_faces.has(key):
		return _paper_faces[key]
	var face := PIXELS.surface(fill, edge).duplicate() as StyleBoxTexture
	if fill.a > 0.0:
		if not _grain:
			_grain = CAMP.PAPER.get_image().get_region(Rect2i(160, 110, 1312, 640))
			_grain.resize(32, 32, Image.INTERPOLATE_LANCZOS)
		var image := face.texture.get_image()
		# Sample the painted paper from the camp artwork inside the crisp pixel frame.
		for y in range(4, 28):
			for x in range(4, 28):
				var tone := 1.0 + (_grain.get_pixel(x, y).get_luminance() - 0.75) * 0.30
				tone += lerpf(0.022, -0.027, y / 31.0)
				image.set_pixel(x, y, image.get_pixel(x, y) * Color(tone, tone, tone, 1.0))
		face.texture = ImageTexture.create_from_image(image)
	_paper_faces[key] = face
	return face

static func text_surface(fill := PAPER, edge := EDGE) -> StyleBoxTexture:
	return surface(fill, edge)

static func font_at(size: int) -> Font:
	return PIXELS.font_at(size)

static func theme() -> Theme:
	var result := MapArt.paper_theme()
	result.default_font = MapArt.map_font()
	result.default_font_size = 16
	for type in ["Panel", "PanelContainer", "TooltipPanel", "PopupMenu"]:
		result.set_stylebox("panel", type, surface())
	for type in ["Label", "Button", "LineEdit", "TooltipLabel", "PopupMenu"]:
		result.set_color("font_color", type, INK)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		result.set_stylebox(state, "Button", _wood_face(state, "neutral"))
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		result.set_color(state, "Button", INK)
	result.set_color("font_disabled_color", "Button", LOCKED_INK)
	result.set_stylebox("normal", "LineEdit", text_surface())
	result.set_stylebox("focus", "LineEdit", outline())
	result.set_color("caret_color", "LineEdit", INK)
	result.set_color("font_placeholder_color", "LineEdit", MUTED)
	return result

static func outline(tint := MOSS) -> StyleBoxFlat:
	if tint == MOSS and _focus:
		return _focus
	var face := StyleBoxFlat.new()
	face.draw_center = false
	face.border_color = tint
	face.set_border_width_all(2)
	face.set_corner_radius_all(4)
	face.anti_aliasing = false
	if tint == MOSS:
		_focus = face
	return face

static func _wood_face(state: String, material: String, stain := Color.WHITE) -> StyleBox:
	if state == "focus":
		return outline()
	if state == "disabled":
		return surface(LOCKED, SHEET_EDGE)
	var key := [state, material, stain]
	if _wood_faces.has(key):
		return _wood_faces[key]
	var tint := Color.WHITE
	match state:
		"hover": tint = Color(1.08, 1.07, 1.04)
		"pressed": tint = Color("c6cbb6")
		"hover_pressed": tint = Color("d7dac7")
	var face := CAMP.surface(material, tint * stain)
	face.content_margin_left = 10
	face.content_margin_right = 10
	face.content_margin_top = 4
	face.content_margin_bottom = 4
	_wood_faces[key] = face
	return face

static func button(node: Button, active := false) -> void:
	_paint_button(node, "gold" if active else "neutral", INK)

static func wood_choice(node: Button, selected: bool) -> void:
	var stain := RECOMMENDATION_SELECTED / PALE_WOOD if selected else Color.WHITE
	_paint_button(node, "neutral", INK, stain)
	if selected:
		node.add_theme_stylebox_override("focus", _empty_focus)

static func cost_button(node: Button, index: int, active: bool) -> void:
	var ink := LIGHT if active else INK
	var color: Color = COST_INK[index].darkened(0.32) if active else COST_PAPER[index]
	# Balance the warm wood before applying the matching cost color.
	var stain := Color(color.r / PALE_WOOD.r, color.g / PALE_WOOD.g, color.b / PALE_WOOD.b)
	_paint_button(node, "neutral", ink, stain)
	node.get_node("Paw").texture = icon("paw", 2, ink)
	node.get_node("Tier").add_theme_color_override("font_color", ink)
	node.get_node("Arrow").visible = active
	node.add_theme_stylebox_override("focus", _empty_focus)

static func pool_card(node: Button, active: bool) -> void:
	animal_card(node, active)
	if node.get_meta("swap", false):
		node.add_theme_stylebox_override("normal", surface(PORTRAIT_PAPER[4], COST_INK[4]))
		node.add_theme_stylebox_override("hover", surface(COST_PAPER[4], GOLD))
		node.add_theme_stylebox_override("pressed", surface(COST_PAPER[4].darkened(0.06), GOLD))

static func _paint_button(node: Button, material: String, ink: Color, stain := Color.WHITE) -> void:
	node.set_meta("pixel_ui", true)
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		node.add_theme_stylebox_override(state, _wood_face(state, material, stain))
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		node.add_theme_color_override(state, ink)
	node.add_theme_color_override("font_disabled_color", LOCKED_INK)

static func animal_card(node: Button, active := false) -> void:
	node.set_meta("pixel_ui", true)
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var fill := ACTIVE_PAPER if active else PAPER
	var edge := MOSS_EDGE if active else EDGE
	node.add_theme_stylebox_override("normal", surface(fill, edge))
	node.add_theme_stylebox_override("hover", surface(fill.lightened(0.10), MOSS_EDGE))
	node.add_theme_stylebox_override("pressed", surface(fill.darkened(0.07), MOSS))
	node.add_theme_stylebox_override("hover_pressed", surface(fill.darkened(0.03), MOSS))
	node.add_theme_stylebox_override("disabled", surface(LOCKED, MOSS_EDGE if active else SHEET_EDGE))
	node.add_theme_stylebox_override("focus", outline())

static func empty_slot(node: Button) -> void:
	animal_card(node)
	node.add_theme_stylebox_override("normal", surface(SOFT, SHEET_EDGE))
	node.add_theme_color_override("font_color", MUTED)

static func scrollbar(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 8
	for state in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = SOFT if state == "scroll" else GOLD if state == "grabber_pressed" else MOSS if state == "grabber_highlight" else SHEET_EDGE
		box.set_corner_radius_all(2)
		box.anti_aliasing = false
		box.content_margin_left = 4
		box.content_margin_right = 4
		bar.add_theme_stylebox_override(state, box)

static func icon(kind: String, scale := 2, tint := INK) -> Texture2D:
	return PIXELS.icon(kind, tint, scale)

static func restyle_dialog(dialog: Control) -> void:
	# The shared decision panel is also used outside this workflow; style only
	# this instance after present() has constructed its controls.
	dialog.theme = theme()
	for node in dialog.find_children("*", "Control", true, false):
		if node is PanelContainer:
			var paper := surface().duplicate()
			paper.set_content_margin_all(24)
			node.add_theme_stylebox_override("panel", paper)
		if node is Button: button(node)
		if node is Label:
			node.add_theme_color_override("font_color", INK)
			node.add_theme_font_override("font", font_at(30))
			node.add_theme_font_size_override("font_size", 30)
		if node is RichTextLabel:
			node.add_theme_color_override("default_color", INK)
			node.add_theme_font_size_override("normal_font_size", 16)
			node.focus_mode = Control.FOCUS_ALL
			node.gui_input.connect(_scroll_text.bind(node))
		if node is ScrollContainer: scrollbar(node)
		if node is ColorRect: node.color = SHADE
	var controls: Array[Control] = []
	for node in dialog.find_children("*", "Control", true, false):
		if node is ScrollContainer: node.follow_focus = true
		if node.focus_mode == Control.FOCUS_ALL and (not node is BaseButton or not node.disabled): controls.append(node)
	for index in controls.size():
		var next := controls[index].get_path_to(controls[(index + 1) % controls.size()])
		var previous := controls[index].get_path_to(controls[posmod(index - 1, controls.size())])
		controls[index].focus_next = next
		controls[index].focus_previous = previous
		for direction in ["left", "top"]: controls[index].set("focus_neighbor_" + direction, previous)
		for direction in ["right", "bottom"]: controls[index].set("focus_neighbor_" + direction, next)

static func _scroll_text(event: InputEvent, body: RichTextLabel) -> void:
	if not event is InputEventKey or not event.pressed: return
	var bar := body.get_v_scroll_bar()
	match event.keycode:
		KEY_DOWN: bar.value += 24
		KEY_UP: bar.value -= 24
		KEY_PAGEDOWN: bar.value += bar.page
		KEY_PAGEUP: bar.value -= bar.page
		KEY_HOME: bar.value = 0
		KEY_END: bar.value = bar.max_value
		_: return
	body.accept_event()
