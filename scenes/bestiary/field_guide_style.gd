extends RefCounted
## Thin paper and ink colors for the forest field guide.
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const SHEET_ART := preload("res://assets/ui/settings/settings_sheet.png")
const INK := Color("403b33")
const MUTED := Color("635d51")
const PAPER := Color("f3ead8")
const CARD := Color("fffaf0b8")
const EDGE := Color("a0a989")
const SAGE := Color("617658")
const SAGE_PAPER := Color("e7ebd4d9")
const MINT := Color("d5dfc9d9")
const CLAY := Color("a9684d")
const SLATE := Color("5c7885")
const OCHRE := Color("906b3e")
const SLATE_PAPER := Color("e0e8ead9")
const ORANGE := Color("f5c18b")
const ORANGE_EDGE := Color("b78356")
static var _faces: Dictionary = {}
static var _attribute_card: StyleBoxTexture

static func pixel_font() -> Font:
	return PIXELS.font()

static func font_at(font_size: int) -> Font:
	return PIXELS.font_at(font_size)

static func theme() -> Theme:
	# The expedition results share the original flat UI materials.
	var result := MapArt.paper_theme()
	result.default_font = MapArt.map_font()
	result.default_font_size = 16
	var ink := Color("244e58")
	for type in ["PopupMenu", "TooltipPanel"]:
		result.set_stylebox("panel", type, surface(Color("f7f1df"), Color("4c8086")))
	result.set_stylebox("hover", "PopupMenu", surface(Color("f0bc8c"), Color("b67c55")))
	result.set_color("font_color", "PopupMenu", ink)
	result.set_color("font_hover_color", "PopupMenu", ink)
	result.set_color("font_disabled_color", "PopupMenu", Color("547c7d"))
	result.set_color("font_color", "TooltipLabel", ink)
	result.set_icon("arrow", "OptionButton", icon("down", ink, 1))
	return result

static func notebook_theme() -> Theme:
	var result := MapArt.paper_theme()
	for type in ["PopupMenu", "TooltipPanel"]:
		result.set_stylebox("panel", type, face(PAPER, EDGE))
	result.set_stylebox("hover", "PopupMenu", face(Color("e1e9eb"), SLATE))
	result.set_color("font_color", "PopupMenu", INK)
	result.set_color("font_hover_color", "PopupMenu", INK)
	result.set_color("font_disabled_color", "PopupMenu", MUTED)
	result.set_color("font_color", "TooltipLabel", INK)
	result.set_constant("v_separation", "PopupMenu", 6)
	result.set_icon("arrow", "OptionButton", icon("down", SLATE, 1))
	result.set_icon("radio_checked", "PopupMenu", icon("paw", CLAY, 1))
	var blank := Image.create(11, 11, false, Image.FORMAT_RGBA8)
	blank.fill(Color.TRANSPARENT)
	result.set_icon("radio_unchecked", "PopupMenu", ImageTexture.create_from_image(blank))
	return result

static func sheet(bleed := Vector2.ZERO) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = SHEET_ART
	box.expand_margin_left = bleed.x
	box.expand_margin_right = bleed.x
	box.expand_margin_top = bleed.y
	box.expand_margin_bottom = bleed.y
	return box

static func surface(fill: Color, edge: Color, radius := 8) -> StyleBoxTexture:
	return PIXELS.surface(fill, edge, radius)

static func attribute_card() -> StyleBoxTexture:
	if _attribute_card: return _attribute_card
	var bounds := Rect2i(0, 0, 24, 24)
	var paper := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	paper.fill(Color.TRANSPARENT)
	var edge := Color("ad987a")
	var crease := Color("c4a67f")
	PIXELS.fill_chamfer(paper, bounds, 3, edge)
	PIXELS.fill_chamfer(paper, bounds.grow(-1), 2, Color("f2ead7"))
	for row in 7:
		var corner_x := 17 + row
		if corner_x < 23:
			paper.fill_rect(Rect2i(corner_x + 1, row, 23 - corner_x, 1), Color.TRANSPARENT)
		paper.set_pixel(corner_x, row, edge)
		if row > 0:
			paper.fill_rect(Rect2i(17, row, row, 1), Color("e4cba5"))
			paper.set_pixel(17, row, crease)
	paper.fill_rect(Rect2i(17, 7, 6, 1), crease)

	var image := Image.create(28, 29, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	PIXELS.fill_chamfer(image, Rect2i(0, 3, 28, 26), 5, Color("6f563a16"))
	PIXELS.fill_chamfer(image, Rect2i(1, 3, 26, 25), 4, Color("6f563a2a"))
	image.blend_rect(paper, bounds, Vector2i(2, 1))

	_attribute_card = StyleBoxTexture.new()
	_attribute_card.texture = ImageTexture.create_from_image(image)
	# Keep the paper corners at their authored size and draw the shadow outside the card.
	_attribute_card.set_texture_margin(SIDE_LEFT, 10)
	_attribute_card.set_texture_margin(SIDE_RIGHT, 10)
	_attribute_card.set_texture_margin(SIDE_TOP, 9)
	_attribute_card.set_texture_margin(SIDE_BOTTOM, 12)
	_attribute_card.expand_margin_left = 2
	_attribute_card.expand_margin_right = 2
	_attribute_card.expand_margin_top = 1
	_attribute_card.expand_margin_bottom = 4
	_attribute_card.content_margin_left = 10
	_attribute_card.content_margin_right = 10
	_attribute_card.content_margin_top = 4
	_attribute_card.content_margin_bottom = 4
	return _attribute_card

static func face(fill: Color, edge: Color) -> StyleBoxFlat:
	var key := "%s/%s" % [fill, edge]
	if not _faces.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = fill
		box.border_color = edge
		box.set_border_width_all(1)
		box.set_corner_radius_all(6)
		box.corner_detail = 4
		box.anti_aliasing = false
		if fill.a > 0.0:
			box.shadow_color = Color("50492d25")
			box.shadow_size = 1
			box.shadow_offset = Vector2(0, 1)
		box.content_margin_left = 10
		box.content_margin_right = 10
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		_faces[key] = box
	return _faces[key]

static func button(node: Button, card := false) -> void:
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var active := Color(ORANGE, 0.88) if card else ORANGE
	node.add_theme_stylebox_override("normal", face(CARD if card else PAPER, EDGE))
	node.add_theme_stylebox_override("hover", face(SAGE_PAPER if card else Color("fff7e7"), SAGE))
	node.add_theme_stylebox_override("pressed", face(active, ORANGE_EDGE))
	node.add_theme_stylebox_override("hover_pressed", face(active.lightened(.08), ORANGE_EDGE))
	node.add_theme_stylebox_override("disabled", face(Color("e5e6d5"), EDGE))
	node.add_theme_stylebox_override("focus", face(Color.TRANSPARENT, INK))
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		node.add_theme_color_override(state, INK)
	node.add_theme_color_override("font_disabled_color", MUTED)

static func header_button(node: Button) -> void:
	var tints := {
		"normal": Color.WHITE,
		"hover": Color(1.04, 1.04, 1.04),
		"pressed": Color("ffdca9"),
		"hover_pressed": Color("ffe0b4"),
	}
	for state: String in tints:
		var paper := sheet()
		paper.modulate_color = tints[state]
		var base := node.get_theme_stylebox(state)
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			paper.set_content_margin(side, base.get_content_margin(side))
		node.add_theme_stylebox_override(state, paper)

static func scrollbar(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 10
	var track := StyleBoxFlat.new()
	track.bg_color = SLATE_PAPER
	track.set_corner_radius_all(3)
	track.anti_aliasing = false
	track.content_margin_left = 5
	track.content_margin_right = 5
	bar.add_theme_stylebox_override("scroll", track)
	var grip_colors := {"grabber": SLATE, "grabber_highlight": SLATE.darkened(0.12), "grabber_pressed": SLATE.darkened(0.24)}
	for state: String in grip_colors:
		var grip := StyleBoxFlat.new()
		grip.bg_color = grip_colors[state]
		grip.set_corner_radius_all(3)
		grip.anti_aliasing = false
		grip.content_margin_left = 5
		grip.content_margin_right = 5
		bar.add_theme_stylebox_override(state, grip)

static func rule(parent: Control, at: Vector2, dimensions: Vector2, color: Color) -> void:
	var line := ColorRect.new()
	line.position = at
	line.size = dimensions
	line.color = color
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

static func icon(kind: String, color := INK, pixel_size := 2) -> Texture2D:
	return PIXELS.icon(kind, color, pixel_size)

