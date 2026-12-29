extends RefCounted
## Navigation and portrait frames for the shared battle header.

const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const STONE_STYLE := preload("res://scenes/arena/battle_stone_style.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const INK := Color("f2e8cc")
const DISABLED_INK := Color("c8bea5")
const BARK := Color("443427")
const WOOD_SIDE := Color("634a36")
const WOOD_FACE := Color("806043")
const WOOD_GRAIN := Color("916b4b")
const WOOD_LIGHT := Color("b5905f")
const LEAF_SHADE := Color("61723b")
const LEAF_LIGHT := Color("aabd68")
const STATE_TINTS := {
	"normal": Color.WHITE,
	"hover": Color(1.18, 1.18, 1.12),
	"pressed": Color(0.86, 0.87, 0.84),
	"hover_pressed": Color(0.86, 0.87, 0.84),
	"disabled": Color(0.77, 0.80, 0.77),
}
const MAP_PIXELS := [
	"   ##      ##",
	" ##  ##  ## #",
	"#   #  ##   #",
	"#   #   #   #",
	"#   #   #   #",
	"#   #   #   #",
	"#   #   #   #",
	"#  ##   #  ##",
	"###  ## # #  ",
	"       ###   ",
]

static var _wood: Texture2D
static var _map: Texture2D
static var _portrait_frames: Dictionary[int, StyleBoxTexture] = {}


static func button(control: Button, symbol := "", chapter := 0) -> void:
	control.icon = null
	if not symbol.is_empty():
		control.icon = _map_icon() if symbol == "map" else PIXELS.icon(symbol, Color.WHITE, 1)
	control.add_theme_constant_override("h_separation", 5)
	var plate: Texture2D
	match chapter:
		1: plate = DESERT.navigation_texture()
		2: plate = GRAVEYARD.navigation_texture()
		_: plate = _wood_texture()
	for state: String in STATE_TINTS:
		var skin := StyleBoxTexture.new()
		skin.texture = plate
		skin.modulate_color = STATE_TINTS[state]
		skin.set_texture_margin(SIDE_LEFT, 18)
		skin.set_texture_margin(SIDE_RIGHT, 20)
		skin.set_texture_margin(SIDE_TOP, 8)
		skin.set_texture_margin(SIDE_BOTTOM, 9)
		skin.content_margin_left = 8
		skin.content_margin_right = 8
		skin.content_margin_top = 2
		skin.content_margin_bottom = 6
		control.add_theme_stylebox_override(state, skin)
	var focus := STONE_STYLE.face(Color.TRANSPARENT, Color("ead7a1"))
	focus.set_corner_radius_all(5)
	control.add_theme_stylebox_override("focus", focus)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var ink := DISABLED_INK if state == "disabled" else INK
		control.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, ink)
		control.add_theme_color_override("icon_%s_color" % state, ink)


static func clear(control: Button) -> void:
	control.icon = null
	control.alignment = HORIZONTAL_ALIGNMENT_CENTER
	control.remove_theme_constant_override("h_separation")
	control.remove_theme_stylebox_override("hover_pressed")
	control.remove_theme_color_override("font_hover_pressed_color")
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		control.remove_theme_color_override("icon_%s_color" % state)


static func portrait_frame(chapter := 0) -> StyleBoxTexture:
	if _portrait_frames.has(chapter):
		return _portrait_frames[chapter]
	var shades := [
		[BARK, WOOD_SIDE, WOOD_FACE, Color("a3ac77"), LEAF_SHADE, WOOD_LIGHT],
		[DESERT.DARK, DESERT.SHADE, DESERT.FACE, DESERT.LIGHT, DESERT.TEAL_SHADOW, DESERT.LIGHT],
		[GRAVEYARD.DARK, GRAVEYARD.SHADE, GRAVEYARD.STONE, GRAVEYARD.LIGHT, GRAVEYARD.PATINA, GRAVEYARD.BRASS],
	]
	var palette: Array = shades[chapter]
	var image := Image.create(56, 56, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for inset in 5:
		PIXELS.fill_chamfer(image, Rect2i(0, 0, 56, 56).grow(-inset), 12 - inset, palette[inset])
	image.fill_rect(Rect2i(14, 2, 27, 1), palette[5])
	var frame := StyleBoxTexture.new()
	frame.texture = ImageTexture.create_from_image(image)
	_portrait_frames[chapter] = frame
	return frame


static func _wood_texture() -> Texture2D:
	if _wood:
		return _wood
	var image := Image.create(68, 37, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	_plank(image, Rect2i(0, 0, 68, 37), 5, BARK)
	_plank(image, Rect2i(1, 1, 66, 34), 4, WOOD_SIDE)
	_plank(image, Rect2i(2, 1, 64, 31), 4, WOOD_FACE)
	image.fill_rect(Rect2i(7, 2, 54, 1), WOOD_LIGHT)
	image.fill_rect(Rect2i(5, 6, 11, 1), WOOD_GRAIN)
	image.fill_rect(Rect2i(9, 7, 8, 1), WOOD_GRAIN)
	image.fill_rect(Rect2i(49, 28, 13, 1), WOOD_GRAIN)
	image.fill_rect(Rect2i(46, 29, 8, 1), WOOD_GRAIN)
	image.fill_rect(Rect2i(55, 4, 9, 3), LEAF_SHADE)
	image.fill_rect(Rect2i(58, 3, 4, 2), LEAF_LIGHT)
	image.fill_rect(Rect2i(62, 6, 4, 4), LEAF_SHADE)
	image.fill_rect(Rect2i(63, 7, 2, 2), LEAF_LIGHT)
	_wood = ImageTexture.create_from_image(image)
	return _wood


static func _plank(image: Image, bounds: Rect2i, cut: int, color: Color) -> void:
	image.fill_rect(Rect2i(bounds.position + Vector2i(cut, 0), bounds.size - Vector2i(cut * 2, 0)), color)
	image.fill_rect(Rect2i(bounds.position + Vector2i(0, cut), bounds.size - Vector2i(0, cut * 2)), color)
	image.fill_rect(bounds.grow(-floori(cut * 0.5)), color)


static func _map_icon() -> Texture2D:
	if _map:
		return _map
	var image := Image.create(13, MAP_PIXELS.size(), false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y in MAP_PIXELS.size():
		for x in image.get_width():
			if MAP_PIXELS[y][x] == "#":
				image.set_pixel(x, y, Color.WHITE)
	_map = ImageTexture.create_from_image(image)
	return _map
