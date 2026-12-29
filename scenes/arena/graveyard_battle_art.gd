extends RefCounted
## Moonlit slate, aged bronze, and pale paper for the third battlefield.

const DARK := Color("26323c")
const SHADE := Color("4b5968")
const STONE := Color("748391")
const FACE := Color("a0aeb4")
const LIGHT := Color("c4cfcf")
const INK := Color("293740")
const BRONZE := Color("927552")
const BRASS := Color("c3a474")
const PATINA := Color("527976")
const MOSS := Color("6c8068")
const PAW := preload("res://assets/ui/battle_indicators/paw_filled.svg")
const SIDEBAR := {
	"paper": Color("d2dbd7"), "header": Color("dfe5df"), "badge": Color("e5eae2"),
	"ink": INK, "muted": Color("52616b"), "edge": Color("849392"),
	"track": Color("adbdb9"), "accent": Color("507b74"),
}
const SHOP := {
	"ink": INK, "detail": Color("40535a"), "price": Color("684d2c"),
	"rule": Color("97a7a7"), "highlight": Color("e6e9df"), "accent": PATINA,
	"button": Color("505f6d"), "xp": Color("436763"),
}
const MERCHANT_PAPERS := [
	Color("cdd5d4"), Color("b6cbb9"), Color("b4c9da"), Color("cbbdd6"), Color("e5cb99"),
]
const FRAME_JOINTS := [
	[0.0, 0.17, 0.39, 0.58, 0.82, 1.0],
	[0.0, 0.29, 0.52, 0.77, 1.0],
	[0.0, 0.21, 0.42, 0.64, 0.81, 1.0],
	[0.0, 0.23, 0.48, 0.74, 1.0],
]
const FRAME_FACES := [Color("88929c"), Color("737d89"), Color("7c858e"), Color("828c97")]
const FRAME_CRACKS := [[0.29, 0.71], [0.61], [0.33, 0.91], [0.33]]
const PEDESTAL_FACES := [
	[Vector2(3, 14), Vector2(11, 7), Vector2(48, 7), Vector2(56, 14),
		Vector2(57, 37), Vector2(54, 42), Vector2(47, 46), Vector2(9, 46),
		Vector2(3, 40)],
	[Vector2(3, 16), Vector2(12, 7), Vector2(44, 6), Vector2(53, 10),
		Vector2(57, 17), Vector2(57, 39), Vector2(50, 46), Vector2(22, 46),
		Vector2(20, 44), Vector2(9, 44), Vector2(3, 38)],
	[Vector2(3, 13), Vector2(10, 7), Vector2(45, 7), Vector2(47, 9),
		Vector2(52, 9), Vector2(57, 14), Vector2(57, 38), Vector2(51, 45),
		Vector2(13, 46), Vector2(4, 40)],
]
const CHIPS := [Vector2(42, 8), Vector2(11, 31), Vector2(48, 33)]
static var _navigation: Texture2D


static func draw_board_frame(canvas: CanvasItem, board: Rect2, rim: float) -> void:
	var outer := board.grow(rim)
	_cut(canvas, outer, 5, DARK)
	# The origin of each edge follows the outer perimeter clockwise.
	var edges := [
		Vector2(board.position.x, outer.position.y),
		Vector2(outer.end.x, board.position.y),
		Vector2(board.end.x, outer.end.y),
		Vector2(outer.position.x, board.end.y),
	]
	for side in 4:
		canvas.draw_set_transform(edges[side], side * PI * 0.5)
		var length := board.size.x if side % 2 == 0 else board.size.y
		_draw_frame_edge(canvas, length, rim, side)
	canvas.draw_set_transform(Vector2.ZERO)
	for at: Vector2 in [outer.position, Vector2(board.end.x, outer.position.y),
			board.end, Vector2(outer.position.x, board.end.y)]:
		var cap := Rect2(at, Vector2.ONE * rim).grow(-1)
		_cut(canvas, cap, 2.5, SHADE)
		_cut(canvas, Rect2(cap.position, cap.size - Vector2(1, 2)), 2.5, STONE)
		canvas.draw_rect(Rect2(cap.position + Vector2(3, 1), Vector2(5, 1)), STONE.lightened(0.25))
		canvas.draw_rect(Rect2(cap.position + Vector2(1, 2), Vector2(2, 3)), STONE.lightened(0.16))


static func _draw_frame_edge(canvas: CanvasItem, length: float, rim: float, side: int) -> void:
	var joints: Array = FRAME_JOINTS[side]
	var face: Color = FRAME_FACES[side]
	for index in joints.size() - 1:
		var left := roundf(length * joints[index])
		var right := roundf(length * joints[index + 1])
		var variant := (index + side) % 3
		var top := 2.0 if variant == 2 else 1.0
		var tone := face.darkened(0.06) if variant == 1 else face
		var width := right - left - 1
		_cut(canvas, Rect2(left + 1, top, width, rim - top), 2, SHADE)
		_cut(canvas, Rect2(left + 1, top, width, rim - top - 3), 2, tone)
		canvas.draw_rect(Rect2(left + 4, top, floorf(width * 0.6), 1), tone.lightened(0.21))
		canvas.draw_rect(Rect2(left + 4, rim - 3, width - 8, 1), Color("616d79"))
		if variant == 0:
			var nick := left + floorf(width * 0.73)
			canvas.draw_rect(Rect2(nick, top + 3, 4, 1), tone.darkened(0.12))
			canvas.draw_rect(Rect2(nick + 3, top + 4, 2, 1), tone.darkened(0.12))
	for fraction: float in FRAME_CRACKS[side]:
		var x := roundf(length * fraction)
		var crack := PackedVector2Array([
			Vector2(x - 5, 2), Vector2(x - 2, 4), Vector2(x - 2, 6),
			Vector2(x + 1, 7), Vector2(x + 2, rim - 3)])
		canvas.draw_polyline(crack, Color("4d5764"), 1.0)
		canvas.draw_line(Vector2(x - 1, 6), Vector2(x + 3, 5), Color("606c77"), 1.0)


static func draw_panel(canvas: Control, header_y: float, sidebar := false) -> void:
	var bounds := Rect2(Vector2(1, 1), canvas.size - Vector2(2, 2))
	_cut(canvas, bounds, 9, Color(DARK, 0.92))
	_cut(canvas, bounds.grow(-2.0), 8, SHADE)
	_cut(canvas, Rect2(bounds.position + Vector2.UP, bounds.size).grow(-4.0), 6, STONE)
	_cut(canvas, bounds.grow(-6.0), 5, SIDEBAR.paper)
	var title := Rect2(8, 7, canvas.size.x - 16, header_y - 7)
	_cut(canvas, title, 3, SIDEBAR.header)
	canvas.draw_rect(Rect2(12, 3, canvas.size.x - 24, 1), LIGHT)
	canvas.draw_rect(Rect2(10, header_y - 1, canvas.size.x - 20, 1), SIDEBAR.edge)
	canvas.draw_rect(Rect2(12, canvas.size.y - 5, canvas.size.x - 24, 1), Color(LIGHT, 0.7))
	if sidebar:
		var at := Vector2(canvas.size.x - 31, 20)
		_cut(canvas, Rect2(at, Vector2(17, 17)), 5, SHADE)
		_cut(canvas, Rect2(at + Vector2(2, 2), Vector2(13, 13)), 4, PATINA)
		var center := at + Vector2(8, 8)
		canvas.draw_colored_polygon(PackedVector2Array([
			center + Vector2(0, -4), center + Vector2(4, 0),
			center + Vector2(0, 4), center + Vector2(-4, 0)]), BRASS)


static func draw_pedestal(canvas: CanvasItem, bounds: Rect2, index: int) -> void:
	canvas.draw_set_transform(bounds.position, 0.0, bounds.size / 60.0)
	var variant := posmod(index, PEDESTAL_FACES.size())
	var shape := PackedVector2Array(PEDESTAL_FACES[variant])
	canvas.draw_colored_polygon(_shift(shape, 9.0), Color(DARK, 0.84))
	canvas.draw_colored_polygon(_shift(shape, 6.0), SHADE)
	canvas.draw_colored_polygon(_shift(shape, 3.0), STONE)
	canvas.draw_colored_polygon(shape, FACE if variant != 1 else Color("96a6ad"))
	canvas.draw_polyline(shape.slice(0, 4), LIGHT, 1.0)
	canvas.draw_line(Vector2(13, 49), Vector2(47, 49), Color("657786"))
	var at: Vector2 = CHIPS[variant]
	canvas.draw_polyline(PackedVector2Array([at, at + Vector2(-3, 5), at + Vector2(-8, 8)]),
		Color(STONE, 0.78), 1.0)
	canvas.draw_rect(Rect2(at + Vector2(-7, 8), Vector2(5, 1)), Color(LIGHT, 0.75))
	if variant == 1:
		canvas.draw_rect(Rect2(5, 37, 5, 3), Color(MOSS, 0.85))
		canvas.draw_rect(Rect2(7, 40, 8, 2), Color(MOSS, 0.85))
	canvas.draw_set_transform(Vector2.ZERO)


static func draw_banner(canvas: Control) -> void:
	canvas.draw_set_transform(Vector2.ZERO, 0.0, canvas.size / Vector2(170, 72))
	for x in [17.0, 135.0]:
		_cut(canvas, Rect2(x - 8, 52, 35, 12), 4, DARK)
		_cut(canvas, Rect2(x - 5, 53, 29, 8), 3, STONE)
		_cut(canvas, Rect2(x, 9, 18, 50), 5, SHADE)
		_cut(canvas, Rect2(x, 9, 15, 45), 4, STONE)
		canvas.draw_rect(Rect2(x + 4, 11, 9, 1), LIGHT)
		canvas.draw_rect(Rect2(x + 2, 16, 2, 34), Color(LIGHT, 0.64))
	var tablet := Rect2(30, 16, 110, 39)
	_cut(canvas, tablet.grow(2), 8, DARK)
	_cut(canvas, tablet, 6, STONE)
	_cut(canvas, tablet.grow(-3), 4, SIDEBAR.header)
	canvas.draw_rect(Rect2(39, 19, 92, 1), Color("f1f2e5"))
	canvas.draw_rect(Rect2(40, 50, 90, 1), Color("97aaa7"))
	for x in [29.0, 135.0]:
		_cut(canvas, Rect2(x - 1, 26, 8, 16), 2, BRONZE)
		canvas.draw_rect(Rect2(x + 1, 27, 3, 3), BRASS)
	canvas.draw_set_transform(Vector2.ZERO)


static func draw_balance_base(canvas: CanvasItem) -> void:
	_cut(canvas, Rect2(23, 57, 51, 12), 5, DARK)
	_cut(canvas, Rect2(26, 55, 45, 10), 4, SHADE)
	_cut(canvas, Rect2(31, 52, 35, 9), 3, STONE)
	_cut(canvas, Rect2(40, 34, 17, 25), 4, SHADE)
	_cut(canvas, Rect2(41, 34, 13, 22), 3, STONE)
	canvas.draw_rect(Rect2(43, 40, 2, 13), FACE)
	canvas.draw_rect(Rect2(34, 57, 28, 1), LIGHT)


static func draw_morale_slab(canvas: CanvasItem) -> void:
	_cut(canvas, Rect2(1, 9, 130, 47), 13, DARK)
	_cut(canvas, Rect2(3, 7, 126, 46), 12, SHADE)
	_cut(canvas, Rect2(5, 4, 122, 45), 11, STONE)
	_cut(canvas, Rect2(7, 4, 118, 43), 9, FACE)
	canvas.draw_rect(Rect2(17, 6, 99, 1), LIGHT)
	canvas.draw_rect(Rect2(20, 49, 92, 1), STONE)
	canvas.draw_rect(Rect2(63, 49, 6, 2), BRASS)


static func draw_profile(canvas: Control) -> void:
	var bounds := Rect2(Vector2(2, 6), canvas.size - Vector2(4, 11))
	_cut(canvas, bounds, 10, Color(DARK, 0.83))
	_cut(canvas, bounds.grow(-2), 8, Color(SHADE, 0.88))
	_cut(canvas, bounds.grow(-4), 6, Color(FACE, 0.67))
	canvas.draw_rect(Rect2(64, 9, bounds.end.x - 73, 1), Color(LIGHT, 0.76))
	canvas.draw_rect(Rect2(65, bounds.end.y - 5, bounds.end.x - 77, 1), Color(DARK, 0.4))
	canvas.draw_rect(Rect2(bounds.end.x - 16, bounds.end.y - 8, 4, 3), BRASS)


static func draw_start_action(button: Button) -> void:
	var enabled_color := SIDEBAR.header as Color
	match button.get_draw_mode():
		BaseButton.DRAW_DISABLED: enabled_color = FACE
		BaseButton.DRAW_HOVER: enabled_color = enabled_color.lightened(0.22)
		BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED: enabled_color = enabled_color.darkened(0.12)
	var bounds := Rect2(Vector2(1, 4), button.size - Vector2(2, 8))
	_cut(button, bounds, 10, DARK)
	_cut(button, Rect2(bounds.position + Vector2.UP, bounds.size).grow(-2), 8, STONE)
	var top_face := Rect2(bounds.position + Vector2(4, 1), bounds.size - Vector2(8, 8))
	_cut(button, top_face, 7, enabled_color)
	button.draw_rect(Rect2(top_face.position + Vector2(9, 2), Vector2(top_face.size.x - 18, 1)), LIGHT)
	var seal := Rect2(top_face.end.x - 33, top_face.position.y + 4, 24, 22)
	_cut(button, seal, 5, SHADE)
	_cut(button, seal.grow(-1), 4, PATINA if not button.disabled else STONE)
	button.draw_texture_rect(PAW, Rect2(seal.get_center() - Vector2(7, 7), Vector2(14, 14)), false,
		Color.WHITE if not button.disabled else LIGHT)


static func navigation_texture() -> Texture2D:
	if _navigation:
		return _navigation
	var image := Image.create(68, 37, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	_pixel_cut(image, Rect2i(0, 0, 68, 36), 6, DARK)
	_pixel_cut(image, Rect2i(1, 0, 66, 33), 5, STONE)
	_pixel_cut(image, Rect2i(2, 1, 64, 30), 5, SHADE)
	image.fill_rect(Rect2i(8, 2, 52, 1), LIGHT)
	image.fill_rect(Rect2i(10, 29, 48, 1), DARK)
	image.fill_rect(Rect2i(6, 8, 2, 2), BRASS)
	image.fill_rect(Rect2i(60, 8, 2, 2), BRASS)
	_navigation = ImageTexture.create_from_image(image)
	return _navigation


static func _shift(shape: PackedVector2Array, y: float) -> PackedVector2Array:
	var shifted := shape.duplicate()
	for index in shifted.size():
		shifted[index].y += y
	return shifted


static func _cut(canvas: CanvasItem, rect: Rect2, cut: float, color: Color) -> void:
	var nw := rect.position
	var se := rect.end
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(nw.x + cut, nw.y), Vector2(se.x - cut, nw.y), Vector2(se.x, nw.y + cut),
		Vector2(se.x, se.y - cut), Vector2(se.x - cut, se.y), Vector2(nw.x + cut, se.y),
		Vector2(nw.x, se.y - cut), Vector2(nw.x, nw.y + cut)]), color)


static func _pixel_cut(image: Image, rect: Rect2i, cut: int, color: Color) -> void:
	for row in rect.size.y:
		var inset := maxi(0, cut - mini(row, rect.size.y - row - 1))
		image.fill_rect(Rect2i(rect.position + Vector2i(inset, row), Vector2i(rect.size.x - inset * 2, 1)), color)
