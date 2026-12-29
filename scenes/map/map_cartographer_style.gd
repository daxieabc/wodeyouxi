extends RefCounted
## Shared quiet ink colors; the map, controls and legend change biome together.
const ATLAS := "res://assets/ui/map/atlas.png"
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const JOURNAL := preload("res://scenes/main/profile_journal_style.gd")
const PALE_WOOD := Color("dbcaac")
const PALETTES := [
	{"ink":Color("444c43"), "muted":Color("858b7e"), "paper":Color("e5e3d7"), "dark":Color("586257"), "accent":Color("96927c"), "shade":Color("72796b")},
	{"ink":Color("5b5147"), "muted":Color("968b7d"), "paper":Color("e8e0d4"), "dark":Color("726457"), "accent":Color("a3967f"), "shade":Color("94836d")},
	{"ink":Color("474f59"), "muted":Color("858d98"), "paper":Color("dfe2e2"), "dark":Color("5c6571"), "accent":Color("939ba4"), "shade":Color("757f8d")},
]
const HEADER_WOOD_COLORS := [Color("d8cfba"), Color("ddc9a8"), Color("cdd0cb")]
const REGIONS := [
	[Rect2(24, 56, 1488, 140), Rect2(24, 204, 1488, 144)],
	[Rect2(24, 376, 1488, 144), Rect2(24, 528, 1488, 136)],
	[Rect2(24, 696, 1488, 148), Rect2(24, 848, 1488, 140)],
]
static var _wood: ImageTexture

static func palette(chapter: int) -> Dictionary:
	return PALETTES[clampi(chapter, 0, 2)]

static func strip(chapter: int, footer := false) -> AtlasTexture:
	return PIXELS.atlas(ATLAS, REGIONS[clampi(chapter, 0, 2)][1 if footer else 0])

static func wood_texture() -> Texture2D:
	if _wood:
		return _wood
	const SIZE := Vector2i(80, 48)
	const END_WIDTH := 15
	var source := PIXELS.atlas("res://assets/ui/profiles/camp_archive_wood.png", JOURNAL.PALE_WOOD).get_image()
	source.convert(Image.FORMAT_RGBA8)
	var width := roundi(float(source.get_width()) * SIZE.y / source.get_height())
	source.resize(width, SIZE.y, Image.INTERPOLATE_LANCZOS)
	# Shorten the board through its middle so the painted corners keep their proportions.
	var face := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var middle := source.get_region(Rect2i(END_WIDTH, 0, width - END_WIDTH * 2, SIZE.y))
	middle.resize(SIZE.x - END_WIDTH * 2, SIZE.y, Image.INTERPOLATE_LANCZOS)
	face.blit_rect(source, Rect2i(0, 0, END_WIDTH, SIZE.y), Vector2i.ZERO)
	face.blit_rect(middle, Rect2i(Vector2i.ZERO, middle.get_size()), Vector2i(END_WIDTH, 0))
	face.blit_rect(source, Rect2i(width - END_WIDTH, 0, END_WIDTH, SIZE.y), Vector2i(SIZE.x - END_WIDTH, 0))
	_wood = ImageTexture.create_from_image(face)
	return _wood

static func wood_button(button: Button, chapter: int) -> void:
	var colors := palette(chapter)
	var base: Color = colors.paper.lerp(colors.accent, 0.38)
	var fills := {
		"normal": base, "hover": base.lightened(0.15), "pressed": base.darkened(0.12),
		"hover_pressed": base.darkened(0.06), "disabled": Color(base, 0.52),
	}
	for state: String in fills:
		button.add_theme_stylebox_override(state, _wood_face(fills[state]))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = colors.dark
	focus.set_border_width_all(1)
	focus.set_corner_radius_all(4)
	focus.corner_detail = 1
	focus.anti_aliasing = false
	button.add_theme_stylebox_override("focus", focus)
	_set_button_ink(button, colors)

static func header_button(button: Button, chapter: int) -> void:
	var colors := palette(chapter)
	var base: Color = HEADER_WOOD_COLORS[clampi(chapter, 0, HEADER_WOOD_COLORS.size() - 1)]
	var fills := {
		"normal": Color(base, 0.72), "hover": Color(base.lightened(0.12), 0.82),
		"pressed": Color(base.darkened(0.10), 0.82), "hover_pressed": Color(base.darkened(0.06), 0.82),
		"disabled": Color(base, 0.46),
	}
	for state: String in fills:
		button.add_theme_stylebox_override(state, _wood_face(fills[state], 2.0, 6.0))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = colors.ink
	focus.border_width_bottom = 1
	focus.expand_margin_left = -12.0
	focus.expand_margin_right = -12.0
	focus.expand_margin_bottom = -4.0
	focus.anti_aliasing = false
	button.add_theme_stylebox_override("focus", focus)
	_set_button_ink(button, colors)

static func _wood_face(fill: Color, vertical_inset := 0.0, side_padding := 10.0) -> StyleBoxTexture:
	var face := StyleBoxTexture.new()
	face.texture = wood_texture()
	face.set_texture_margin_all(12)
	face.set_content_margin_all(4)
	face.content_margin_left = side_padding
	face.content_margin_right = side_padding
	face.expand_margin_top = -vertical_inset
	face.expand_margin_bottom = -vertical_inset
	face.modulate_color = fill / PALE_WOOD
	return face

static func _set_button_ink(button: Button, colors: Dictionary) -> void:
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, colors.ink)
	button.add_theme_color_override("font_disabled_color", colors.muted)
