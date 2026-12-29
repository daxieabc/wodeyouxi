extends RefCounted
## Three chapter skins. Only visual surfaces: no layout, input or game state changes.

const CHAPTERS := ["forest", "desert", "graveyard"]
const REGIONS := [
	{"board": Rect2(25,56,852,637), "panel": Rect2(908,49,524,988), "card": Rect2(18,772,868,246)},
	{"board": Rect2(23,62,866,657), "panel": Rect2(922,64,498,958), "card": Rect2(36,796,840,223)},
	{"board": Rect2(34,53,854,631), "panel": Rect2(906,49,513,988), "card": Rect2(34,778,835,230)},
]
const PALETTES := [
	{"ink": Color("344337"), "muted": Color("657160"), "header": Color("53634f"), "paper": Color("d9dec9"), "edge": Color("81917a"), "accent": Color("886d3e"), "species": Color("3d6765"), "active": Color("b9c9a4"), "ally": Color("758b77"), "warning": Color("99513d")},
	{"ink": Color("504333"), "muted": Color("7b6a54"), "header": Color("79654d"), "paper": Color("e4d7ba"), "edge": Color("a18b68"), "accent": Color("8b633c"), "species": Color("546b67"), "active": Color("d2c49a"), "ally": Color("92947c"), "warning": Color("994d38")},
	{"ink": Color("364650"), "muted": Color("66747a"), "header": Color("53646b"), "paper": Color("d6dcda"), "edge": Color("819293"), "accent": Color("7b6a47"), "species": Color("486b72"), "active": Color("b2c7c1"), "ally": Color("718d92"), "warning": Color("94535b")},
]
# Light, matte chapter accents shared only by the left headers and help card.
const SIDEBAR_PALETTES := [
	{"fill": Color("c8bba3"), "edge": Color("918674"), "ink": Color("49483f"), "paper": Color("eee9db"), "key": Color("826440")},
	{"fill": Color("d6bd92"), "edge": Color("a88b65"), "ink": Color("5a4738"), "paper": Color("f0e5cf"), "key": Color("8b6138")},
	{"fill": Color("b9c6cf"), "edge": Color("8493a2"), "ink": Color("3f4a59"), "paper": Color("e6eaed"), "key": Color("65627c")},
]
static var _textures: Dictionary = {}
static var _heading_font: Font

static func sidebar_heading(label: Label, chapter: int) -> void:
	if not _heading_font:
		_heading_font = preload("res://scenes/ui/pixel_style.gd").font(450.0)
	label.add_theme_font_override("font", _heading_font)
	mark_label(label, sidebar_palette(chapter).ink.lightened(0.12))

static func sidebar_palette(chapter: int) -> Dictionary:
	return SIDEBAR_PALETTES[clampi(chapter,0,2)]

static func palette(chapter: int) -> Dictionary:
	return PALETTES[clampi(chapter,0,2)]

static func texture(chapter: int, piece: String) -> AtlasTexture:
	return preload("res://scenes/arena/pixel_battle_art.gd").texture(chapter,"card" if piece == "card" else "panel")

static func draw_frame(canvas: CanvasItem, image: Texture2D, rect: Rect2, border := 10.0, tint := Color.WHITE, source_border := 72.0) -> void:
	# Source and destination borders differ: preserve carved corners without
	# stretching them, using the unmodified generated atlas directly on the GPU.
	var source := image.get_size()
	var cut := minf(source_border, minf(source.x,source.y) * 0.24)
	var inset := minf(border, minf(rect.size.x,rect.size.y) * 0.25)
	var sx := [0.0,cut,source.x-cut,source.x]
	var sy := [0.0,cut,source.y-cut,source.y]
	var dx := [rect.position.x,rect.position.x+inset,rect.end.x-inset,rect.end.x]
	var dy := [rect.position.y,rect.position.y+inset,rect.end.y-inset,rect.end.y]
	for y in 3:
		for x in 3:
			canvas.draw_texture_rect_region(image, Rect2(dx[x],dy[y],dx[x+1]-dx[x],dy[y+1]-dy[y]), Rect2(sx[x],sy[y],sx[x+1]-sx[x],sy[y+1]-sy[y]), tint)

static func sidebar(canvas: Control, image: Texture2D, chapter: int, report := false) -> void:
	var p := sidebar_palette(chapter)
	var rect := Rect2(Vector2(-12,-4 if report else -8),canvas.size+Vector2(24,12 if report else 12))
	if canvas.get_meta("edge_drawer", false):
		rect = Rect2(Vector2.ZERO, canvas.size)
	preload("res://scenes/arena/pixel_battle_art.gd").draw(canvas,chapter,"panel",rect,18)
	# A hairline on the paper replaces the opaque title strip in the C reference.
	canvas.draw_line(Vector2(0,27),Vector2(canvas.size.x,27),Color(p.edge,0.36),1)

static func face(fill: Color, edge: Color, width := 1) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = edge
	result.set_border_width_all(width)
	result.set_corner_radius_all(3)
	result.corner_detail = 1
	result.anti_aliasing = false
	result.set_content_margin_all(0)
	return result

static func mark_label(label: Label, color: Color) -> void:
	label.add_theme_color_override("font_color",color)
	label.add_theme_constant_override("outline_size",0)
	label.add_theme_constant_override("shadow_offset_x",0)
	label.add_theme_constant_override("shadow_offset_y",0)

static func scrollbar(scroll: ScrollContainer, chapter: int) -> void:
	var bar := scroll.get_v_scroll_bar()
	var p := palette(chapter)
	bar.add_theme_stylebox_override("scroll",StyleBoxEmpty.new())
	for state in ["grabber","grabber_highlight","grabber_pressed"]:
		var thumb := face(p.edge.lightened(0.12) if state == "grabber_highlight" else p.edge, p.muted)
		thumb.set_content_margin_all(2)
		bar.add_theme_stylebox_override(state,thumb)

static func metric_color(chapter: int, metric: String) -> Color:
	var p := palette(chapter)
	return {"damage":p.accent,"healing":p.species,"taken":p.warning,"absorbed":p.ink}.get(metric,p.ink)
