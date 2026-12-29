extends RefCounted
## Main-menu-only styling; other screens retain their existing paper theme.
const PIXELS = preload("res://scenes/ui/pixel_style.gd")
const ART = preload("res://scenes/main/reference_menu_art.gd")
# Native UI swatches from the user's Otterisk 96 palette.
const INK := Color("2f3b3d")
const MUTED_INK := Color("6c8091")
const GOLD := Color("e0ac6c")
const FOOTER_HOVER := Color("f5daad")
const JOURNEY_HOVER_INK := Color("b23f1f")
const JOURNEY_PAW_GAP := 12.0
# Equal gutters keep the caption centered while reserving a fixed paw column.
const JOURNEY_SIDE_GUTTER := 70.0
static var _fonts: Dictionary = {}
static var _icons: Dictionary = {}

static func font(kind := "text") -> Font:
	if not _fonts.has(kind):
		var face := FontVariation.new()
		face.base_font = PIXELS.FONT
		face.variation_embolden = 0.8 if kind == "title" else 0.5
		face.spacing_glyph = 4 if kind == "title" else 1
		_fonts[kind] = face
	return _fonts[kind]

static func _icon(name: String) -> Texture2D:
	if not _icons.has(name):
		_icons[name] = load("res://assets/ui/main_menu/icons/%s.svg" % name)
	return _icons[name]

static func _face(color: Color, step_pixels := 2) -> StyleBoxTexture:
	# Flat stepped corners, like the selected mockup; no bevel or rounded card.
	var edge := step_pixels * 8
	var pixels := Image.create(edge, edge, false, Image.FORMAT_RGBA8)
	pixels.fill(Color.TRANSPARENT)
	pixels.fill_rect(Rect2i(step_pixels * 2, 0, step_pixels * 4, edge), color)
	pixels.fill_rect(Rect2i(step_pixels, step_pixels, step_pixels * 6, step_pixels * 6), color)
	pixels.fill_rect(Rect2i(0, step_pixels * 2, edge, step_pixels * 4), color)
	var face := StyleBoxTexture.new()
	face.texture = ImageTexture.create_from_image(pixels)
	face.set_texture_margin_all(step_pixels * 3)
	face.content_margin_top = 4
	face.content_margin_bottom = 4
	face.content_margin_right = 12
	return face

static func button(node: Button, kind: String, icon_name := "", artwork := "") -> void:
	node.set_meta("pixel_ui", true)
	node.set_meta("camp_kind", kind)
	node.custom_minimum_size = Vector2.ZERO
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	node.clip_text = true
	node.add_theme_font_override("font", font(kind))
	node.add_theme_constant_override("outline_size", 0)
	node.add_theme_constant_override("h_separation", 16)
	if not icon_name.is_empty():
		node.icon = _icon(icon_name)
	node.set_meta("camp_native_icon", node.icon)
	if not artwork.is_empty():
		node.add_child(ART.new(artwork, node))
	node.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var journey_row := kind == "journey"
	var frameless_focus := journey_row or kind == "profile"
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var fill := Color.TRANSPARENT
		if not journey_row:
			if state == "hover": fill = FOOTER_HOVER if kind == "footer" else GOLD
			if state in ["pressed", "hover_pressed"]: fill = Color("ba9745")
		node.add_theme_stylebox_override(state, _face(fill))
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var color := INK
		if journey_row and state in ["hover", "hover_pressed"]:
			color = JOURNEY_HOVER_INK
		elif state == "disabled" and journey_row:
			color = Color("788f85")
		elif (state == "focus" and frameless_focus) or state == "disabled":
			color = MUTED_INK
		node.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, color)
		node.add_theme_color_override("icon_%s_color" % state, color)
	node.add_theme_color_override("font_outline_color", Color.TRANSPARENT)
	if frameless_focus:
		node.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		return
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.anti_aliasing = false
	focus.border_color = INK
	focus.set_border_width_all(2)
	focus.expand_margin_left = 4
	focus.expand_margin_right = 4
	focus.expand_margin_top = 3
	focus.expand_margin_bottom = 3
	node.add_theme_stylebox_override("focus", focus)

static func layout(node: Button, rect: Rect2, requested: int) -> void:
	var font_size := PIXELS.native_font_size(requested)
	var face := node.get_theme_font("font")
	var caption: String = node.text if node.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED else GameLocale.text(node.text)
	var icon_width: float = node.icon.get_width() + node.get_theme_constant("h_separation") if node.icon else 0
	var inset := 12.0
	var available := rect.size.x - icon_width - 24.0
	while font_size > PIXELS.FONT_GRID and face.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > available:
		font_size = PIXELS.smaller_font_size(font_size)
	if node.get_meta("camp_kind") != "profile":
		var text_width := minf(available, face.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		inset = maxf(12.0, floorf((rect.size.x - text_width - icon_width) * 0.5))
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		node.get_theme_stylebox(state).content_margin_left = inset
	node.add_theme_font_size_override("font_size", font_size)
	node.position = rect.position.round()
	node.size = rect.size.round()

static func reference_layout(node: Button, rect: Rect2, requested: int, art_scale: float) -> void:
	var artwork: TextureRect = node.get_node("ReferenceArtwork")
	var use_art := GameLocale.get_language() == "zh_CN"
	var journey_row: bool = node.get_meta("camp_kind") == "journey"
	node.icon = null if use_art else node.get_meta("camp_native_icon")
	layout(node, rect, requested)
	artwork.visible = use_art or journey_row
	# Retain the logical button caption for input/accessibility/localization.
	# The approved artwork contains Simplified Chinese lettering only.
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var color: Color = node.get_theme_color("icon_%s_color" % state)
		node.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, Color.TRANSPARENT if artwork.visible else color)
	if journey_row:
		artwork.place_journey_caption(art_scale, node.size * 0.5, use_art)
	else:
		artwork.place(art_scale, node.size * 0.5)
