extends RefCounted
## The same emblems identify a path on its card, field guide and battle piece.
const COLORS := {
	"fire": Color("f16b32"), "lightning": Color("f9c631"), "earth": Color("b57d42"),
	"water": Color("3f9ee4"), "nature": Color("66b045"), "moon": Color("b985ed"),
	"poison": Color("accb37"), "shadow": Color("7e60bb"), "ice": Color("59ccd8"),
	"sun": Color("f4a246"), "wind": Color("48bda1"), "metal": Color("8ca4bf"),
}
# 11 x 11 ink stamps. The three values shade the interior from shadow to light.
const STAMPS := {
	"fire": ["     2","     21","    2321"," 2  2331"," 2123321 2"," 233332121"," 233233321"," 122323321"," 12233221","  112221","    111"],
	"lightning": ["     2332","    2332","   2332","  2332"," 233333331"," 11123321","    2321","   231","   21","  21","  1"],
	"earth": ["     3","    333","   32221","  32  221"," 32  3 211"," 2  333  1"," 12  2  21","  12   21","   12221","    111","     1"],
	"water": ["     2","     3","    332","   33322","  3322221"," 332222221"," 332222221"," 232222221","  2332221","   22111","    111"],
	"nature": ["        33","     33321","   3333211","  33223121"," 332232221"," 32232221"," 2222221"," 222111"," 21"," 1","1"],
	"moon": ["    333","  3332"," 3321"," 321    3","332    333","232     3","2321"," 2221    2","  2222221","   12211","    111"],
	"poison": ["    333","  3333322"," 332222221"," 322222221"," 32  2  21"," 12  1  21","  1221221","   11111","   21212","   1 1 1",""],
	"shadow": ["     1","    232","   23321","   22221","  22  221","  2 3  21"," 12 322 21"," 122   221","  1222221","   11111","     1"],
	"ice": ["     3"," 3   3   3","  3 232 3","   3 2 3","  2 232 2","33323332222","  2 232 2","   2 2 2","  2 121 2"," 2   1   2","     1"],
	"sun": ["     3","  3  2  3","   2   2","    333","   33222","32 32221 22","   22221","    111","   1   1","  2  1  2","     2"],
	"wind": ["      333","     32 32","        21"," 33333321"," 111111","33333333332","     11111","  322221","       21","    2  21","     111"],
	"metal": ["     3","    333","   33221","  3322221"," 332222221","33222222111"," 122222211","  1222211","   12211","    111","     1"],
	"evolve": ["     3","    333","   33333","  3322233"," 322212223","    212"," 33 212 33"," 232212232","  1221221","    212","     1"],
}
static var _textures := {}

const FRAME := Color("192535")
const INK := Color("223245")
const SURFACE := Color("57728a")
const TEXT := Color("fff0cf")
const MUTED := Color("d6e3e4")
const ACCENT := Color("ffba63")
static var _boxes := {}

# Six inset planes, kept at integral pixel widths by the nine-slice borders.
static func relief(fill: Color, rim := FRAME, depth := 4) -> StyleBoxTexture:
	var key := [fill, rim, depth]
	if _boxes.has(key): return _boxes[key]
	var art := Image.create(36, 36, false, Image.FORMAT_RGBA8)
	art.fill(Color.TRANSPARENT)
	var frame := Rect2i(0, 0, 36, 36)
	var face := Rect2i(0, 0, 36, 36-depth)
	const pixel := preload("res://scenes/ui/pixel_style.gd")
	pixel.fill_chamfer(art, frame, 6, rim)
	pixel.fill_chamfer(art, frame.grow(-2), 5, fill.darkened(.5))
	pixel.fill_chamfer(art, face.grow(-2), 4, fill.lightened(.6))
	pixel.fill_chamfer(art, face.grow(-3).grow_individual(0, -1, 0, 1), 3, fill.darkened(.22))
	pixel.fill_chamfer(art, face.grow(-4), 3, fill)
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(art)
	box.set_texture_margin_all(13)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4 + depth
	_boxes[key] = box
	return box

static func button(control: Button, base := SURFACE) -> void:
	control.set_meta("pixel_ui", true)
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	control.add_theme_font_override("font", preload("res://scenes/ui/pixel_style.gd").font())
	control.add_theme_font_size_override("font_size", 16)
	control.add_theme_stylebox_override("normal", relief(base))
	var dark := base.get_luminance() < .55
	control.add_theme_stylebox_override("hover", relief(base.darkened(.13) if dark else base.lightened(.25), FRAME))
	control.add_theme_stylebox_override("pressed", relief(ACCENT, FRAME, 2))
	control.add_theme_stylebox_override("hover_pressed", relief(ACCENT.lightened(.21), FRAME, 2))
	control.add_theme_stylebox_override("disabled", relief(Color("cec9c1"), Color("736f70"), 3))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		control.add_theme_color_override(state, TEXT if dark and not state.contains("pressed") else INK)
	control.add_theme_color_override("font_disabled_color", Color("646063"))
	control.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

static func flag(canvas: CanvasItem, at: Vector2, tint: Color) -> void:
	# Fishtail end, narrow woven stripe and a faceted brass crossbar.
	var edge := tint.darkened(.48)
	for row in 29:
		var inset := maxi(0, row - 21)
		for side in 2:
			var x := 0 if side == 0 else 24 + inset * 2
			var width := 24 - inset * 2
			var pos := at + Vector2(x, row * 2)
			canvas.draw_rect(Rect2(pos, Vector2(width, 2)), edge)
			if row < 28:
				canvas.draw_rect(Rect2(pos + Vector2(2, 0), Vector2(width - 4, 2)), tint if side == 0 else tint.darkened(.1))
				if inset == 0:
					canvas.draw_rect(Rect2(pos + Vector2(20 if side == 0 else 0, 0), Vector2(4, 2)), tint)
			if row < 27:
				canvas.draw_rect(Rect2(at + Vector2(4 if side == 0 else 42, row * 2), Vector2(2, 2)), tint.lightened(.5))
	canvas.draw_rect(Rect2(at + Vector2(-4,-3), Vector2(56, 7)), FRAME)
	canvas.draw_rect(Rect2(at + Vector2(-2,-2), Vector2(52, 4)), Color("c49250"))
	canvas.draw_rect(Rect2(at + Vector2(-2,-2), Vector2(52, 2)), TEXT)

static func color(element: String) -> Color:
	return COLORS.get(element, Color("ffbe43"))

static func stamp(element: String, pixels := 2) -> Texture2D:
	var key := "%s_%d" % [element, pixels]
	if _textures.has(key): return _textures[key]
	var paint := color(element)
	var palette := [FRAME, paint.darkened(.2), paint, paint.lightened(.57)]
	var data: Array = STAMPS.get(element, STAMPS.evolve)
	var icon := Image.create(13, 13, false, Image.FORMAT_RGBA8)
	icon.fill(Color.TRANSPARENT)
	for pass_index in 2:
		for y in data.size():
			var line: String = data[y]
			for x in line.length():
				var shade := line.substr(x, 1).to_int()
				if not shade: continue
				if pass_index:
					icon.set_pixel(x+1, y+1, palette[shade])
				else:
					icon.fill_rect(Rect2i(x, y+1, 3, 1), palette[0])
					icon.fill_rect(Rect2i(x+1, y, 1, 3), palette[0])
	icon.resize(13*pixels, 13*pixels, Image.INTERPOLATE_NEAREST)
	var result := ImageTexture.create_from_image(icon)
	_textures[key] = result
	return result
