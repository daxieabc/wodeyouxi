extends RefCounted
## Sandstone, terracotta and enamel surfaces for the desert battlefield.

const DARK := Color("624333")
const CLAY := Color("986044")
const CLAY_LIGHT := Color("bc855d")
const SHADE := Color("9b6e4d")
const STONE := Color("c59a69")
const FACE := Color("dfba86")
const LIGHT := Color("f1d39e")
const BRASS := Color("deb06a")
const TEAL := Color("598b85")
const TEAL_SHADOW := Color("426d69")
const LINEN := Color("f4e1bc")
const PAW := preload("res://assets/ui/battle_indicators/paw_filled.svg")

const SIDEBAR := {
	"paper": Color("f1dfbc"), "header": Color("f7e8ca"), "badge": Color("f7e9cd"),
	"ink": Color("50392a"), "muted": Color("755941"), "edge": Color("b59069"),
	"track": Color("e4cba3"), "accent": Color("507c75"),
}
const SHOP := {
	"ink": Color("50392a"), "detail": Color("69503d"), "price": Color("7a4e2f"),
	"rule": Color("c4a37d"), "highlight": Color("ebd7b5"), "accent": Color("587f76"),
	"button": Color("78503c"), "xp": Color("526f64"),
}
const MERCHANT_PAPERS := [
	Color("e9d4b1"), Color("d6dcb8"), Color("c6dcd9"), Color("e3ced8"), Color("f0d094"),
]
const PEDESTAL_FACES := [
	[Vector2(2, 17), Vector2(11, 7), Vector2(21, 5), Vector2(40, 5), Vector2(49, 7),
		Vector2(55, 13), Vector2(57, 22), Vector2(57, 35), Vector2(53, 40), Vector2(46, 44),
		Vector2(20, 45), Vector2(16, 43), Vector2(10, 43), Vector2(4, 36), Vector2(2, 28)],
	[Vector2(3, 16), Vector2(10, 8), Vector2(21, 5), Vector2(41, 5), Vector2(50, 7),
		Vector2(55, 12), Vector2(57, 17), Vector2(56, 29), Vector2(58, 33), Vector2(53, 40),
		Vector2(48, 43), Vector2(32, 45), Vector2(17, 45), Vector2(9, 42), Vector2(3, 36)],
	[Vector2(3, 18), Vector2(9, 10), Vector2(16, 6), Vector2(29, 5), Vector2(45, 6),
		Vector2(45, 8), Vector2(52, 9), Vector2(57, 15), Vector2(57, 33), Vector2(54, 39),
		Vector2(47, 44), Vector2(26, 45), Vector2(19, 43), Vector2(12, 43), Vector2(6, 39), Vector2(2, 33)],
]
const PEDESTAL_LAYERS := [
	[11, Color("88664c")], [8, Color("a97e57")], [4, Color("c39a70")],
]
const PEDESTAL_GRAINS := [
	Vector3i(15, 14, 3), Vector3i(35, 11, 4), Vector3i(13, 23, 4), Vector3i(28, 17, 2),
	Vector3i(47, 24, 3), Vector3i(16, 35, 3), Vector3i(30, 30, 3), Vector3i(39, 39, 3),
]
static var _navigation: Texture2D


static func draw_panel(canvas: Control, header_y: float) -> void:
	var area := Rect2(Vector2.ZERO, canvas.size).grow(-1.0)
	var raised := Rect2(area.position + Vector2.UP, area.size)
	_cut(canvas, area, 8, Color(DARK, 0.82))
	_cut(canvas, raised.grow(-2), 6, SHADE)
	_cut(canvas, raised.grow(-4), 5, LIGHT)
	_cut(canvas, area.grow(-7), 3, SIDEBAR.paper)
	var sheet := Rect2(9, 9, area.size.x - 16, header_y - 9)
	_cut(canvas, sheet, 3, SIDEBAR.header)
	canvas.draw_line(Vector2(10, header_y), Vector2(area.end.x - 9, header_y), SIDEBAR.edge, 1)
	for x: float in [9.0, area.end.x - 10.0]:
		canvas.draw_rect(Rect2(x, area.end.y - 14, 3, 6), Color("c5a177"))
	canvas.draw_line(Vector2(11, area.end.y - 6), Vector2(area.end.x - 10, area.end.y - 6), SIDEBAR.edge, 1)


static func draw_sidebar(canvas: Control, header_y: float) -> void:
	draw_panel(canvas, header_y)
	var corner := Vector2(canvas.size.x - 24, 20)
	_cut(canvas, Rect2(corner - Vector2(8, 6), Vector2(16, 18)), 4, SHADE)
	_cut(canvas, Rect2(corner - Vector2(6, 6), Vector2(12, 15)), 3, TEAL_SHADOW)
	_cut(canvas, Rect2(corner - Vector2(3, 3), Vector2(6, 8)), 2, BRASS)
	canvas.draw_rect(Rect2(corner.x - 1, corner.y - 1, 2, 2), LIGHT)


static func draw_pedestal(canvas: CanvasItem, bounds: Rect2, index: int) -> void:
	canvas.draw_set_transform(bounds.position, 0.0, bounds.size / 60.0)
	var variant := posmod(index, PEDESTAL_FACES.size())
	var face := PackedVector2Array(PEDESTAL_FACES[variant])
	for layer: Array in PEDESTAL_LAYERS:
		var ledge := face.duplicate()
		for vertex in ledge.size():
			ledge[vertex].y += float(layer[0])
		canvas.draw_colored_polygon(ledge, layer[1])
	canvas.draw_colored_polygon(face, Color("d8b186"))
	_line(canvas, [Vector2(12, 49), Vector2(22, 50), Vector2(35, 50), Vector2(43, 48)], Color("bf936a"))
	_draw_pedestal_grain(canvas, variant)
	match variant:
		0:
			_vein(canvas, [Vector2(49, 11), Vector2(45, 14), Vector2(44, 17), Vector2(39, 20)])
		1:
			_vein(canvas, [Vector2(7, 28), Vector2(12, 29), Vector2(15, 31), Vector2(21, 33)])
		2:
			_vein(canvas, [Vector2(46, 41), Vector2(44, 38), Vector2(41, 37), Vector2(37, 34)])
	canvas.draw_set_transform(Vector2.ZERO)


static func _draw_pedestal_grain(canvas: CanvasItem, variant: int) -> void:
	var shift := Vector2(variant * 2 - 2, variant - 1)
	_polygon(canvas, [Vector2(11, 15), Vector2(15, 12), Vector2(23, 12), Vector2(29, 9), Vector2(36, 9),
		Vector2(34, 12), Vector2(24, 14), Vector2(19, 16)], Color("e1bc94"))
	_polygon(canvas, [Vector2(31, 42), Vector2(38, 39), Vector2(43, 39), Vector2(49, 36),
		Vector2(50, 39), Vector2(44, 41), Vector2(38, 43)], Color("cea379"))
	_line(canvas, [Vector2(13, 9), Vector2(20, 7), Vector2(29, 7), Vector2(35, 7)], Color("eccba2"))
	for index in PEDESTAL_GRAINS.size():
		var grain: Vector3i = PEDESTAL_GRAINS[index]
		var at := Vector2(grain.x, grain.y) + shift
		var color := Color("c59870") if index % 3 == variant else Color("e1bc94")
		canvas.draw_rect(Rect2(at, Vector2(grain.z, 1)), color)


static func draw_banner(canvas: Control) -> void:
	canvas.draw_set_transform(Vector2.ZERO, 0, canvas.size / Vector2(170, 72))
	for x: float in [14.0, 136.0]:
		_cut(canvas, Rect2(x - 4, 56, 28, 11), 4, Color(DARK, 0.5))
		_cut(canvas, Rect2(x + 1, 16, 15, 49), 3, SHADE)
		_cut(canvas, Rect2(x + 2, 13, 13, 47), 2, FACE)
		canvas.draw_rect(Rect2(x + 3, 16, 3, 41), LIGHT)
		_cut(canvas, Rect2(x - 1, 12, 19, 8), 2, STONE)
		canvas.draw_line(Vector2(x + 2, 13), Vector2(x + 14, 13), LIGHT, 1)
		_cut(canvas, Rect2(x - 3, 57, 24, 8), 2, STONE)
	_polygon(canvas, [Vector2(27, 18), Vector2(49, 21), Vector2(117, 21), Vector2(141, 17),
		Vector2(137, 49), Vector2(114, 56), Vector2(56, 56), Vector2(30, 50)], DARK)
	_polygon(canvas, [Vector2(28, 19), Vector2(53, 23), Vector2(116, 23), Vector2(140, 19),
		Vector2(136, 47), Vector2(113, 54), Vector2(56, 54), Vector2(31, 48)], LINEN)
	_polygon(canvas, [Vector2(31, 46), Vector2(56, 50), Vector2(113, 50), Vector2(137, 44),
		Vector2(136, 47), Vector2(113, 54), Vector2(56, 54), Vector2(31, 48)], Color("d8b282"))
	for x: float in [34.0, 130.0]:
		canvas.draw_rect(Rect2(x, 24, 4, 19), CLAY_LIGHT)
		canvas.draw_rect(Rect2(x + 4, 26, 2, 16), TEAL)
	canvas.draw_set_transform(Vector2.ZERO)


static func draw_balance_base(canvas: CanvasItem) -> void:
	_cut(canvas, Rect2(24, 56, 49, 13), 5, DARK)
	_cut(canvas, Rect2(27, 55, 43, 11), 4, STONE)
	_cut(canvas, Rect2(34, 50, 29, 10), 3, FACE)
	_cut(canvas, Rect2(41, 34, 15, 23), 4, SHADE)
	_cut(canvas, Rect2(43, 34, 11, 19), 3, BRASS)
	canvas.draw_rect(Rect2(33, 59, 31, 1), LIGHT)
	canvas.draw_rect(Rect2(46, 61, 5, 2), TEAL)


static func draw_morale_slab(canvas: CanvasItem) -> void:
	_cut(canvas, Rect2(1, 9, 130, 49), 14, DARK)
	_cut(canvas, Rect2(2, 7, 128, 47), 13, SHADE)
	_cut(canvas, Rect2(3, 5, 126, 44), 12, STONE)
	_cut(canvas, Rect2(5, 4, 121, 40), 10, FACE)
	_line(canvas, [Vector2(11, 19), Vector2(19, 8), Vector2(38, 7), Vector2(98, 7)], LIGHT)
	canvas.draw_rect(Rect2(25, 50, 84, 2), CLAY_LIGHT)
	canvas.draw_rect(Rect2(59, 50, 14, 2), TEAL_SHADOW)


static func draw_profile(canvas: Control) -> void:
	var bounds := Rect2(Vector2(2, 6), canvas.size - Vector2(4, 11))
	_cut(canvas, bounds, 12, Color(SHADE, 0.92))
	_cut(canvas, Rect2(bounds.position + Vector2.UP, bounds.size).grow(-2), 10, Color(LINEN, 0.92))
	canvas.draw_line(Vector2(65, 8), Vector2(bounds.end.x - 13, 8), Color(LIGHT, 0.9), 1)
	var weave := Color("ad795258")
	var start := bounds.end.x - 63
	for index in 4:
		var at := Vector2(start + index * 11, bounds.end.y - 7)
		_line(canvas, [at + Vector2(-3, 0), at + Vector2(0, -3), at + Vector2(3, 0), at + Vector2(0, 3), at + Vector2(-3, 0)], weave)
	canvas.draw_line(Vector2(65, bounds.end.y - 4), Vector2(start - 8, bounds.end.y - 4), weave, 1)


static func navigation_texture() -> Texture2D:
	if _navigation:
		return _navigation
	var image := Image.create(68, 37, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	_pixel_cut(image, Rect2i(0, 0, 68, 36), 5, DARK)
	_pixel_cut(image, Rect2i(1, 0, 66, 33), 4, SHADE)
	_pixel_cut(image, Rect2i(2, 0, 64, 31), 4, Color("8d563c"))
	image.fill_rect(Rect2i(6, 1, 56, 1), CLAY_LIGHT)
	image.fill_rect(Rect2i(7, 29, 54, 1), Color("714a38"))
	_pixel_cut(image, Rect2i(59, 4, 5, 7), 1, TEAL_SHADOW)
	image.fill_rect(Rect2i(60, 5, 3, 2), Color("a6bba4"))
	_navigation = ImageTexture.create_from_image(image)
	return _navigation


static func draw_start_action(button: Button) -> void:
	var tone := Color.WHITE
	match button.get_draw_mode():
		BaseButton.DRAW_DISABLED: tone = Color("cfbea9")
		BaseButton.DRAW_HOVER: tone = Color(1.07, 1.07, 1.05)
		BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED: tone = Color("e2c7a7")
	var bounds := Rect2(Vector2(1, 4), button.size - Vector2(2, 8))
	_cut(button, bounds, 10, Color(DARK, 0.91))
	_cut(button, Rect2(bounds.position + Vector2(0, -2), bounds.size).grow(-1), 9, STONE * tone)
	var face := Rect2(bounds.position + Vector2(3, 0), bounds.size - Vector2(6, 7))
	_cut(button, face, 8, LINEN * tone)
	button.draw_line(face.position + Vector2(9, 1), Vector2(face.end.x - 10, face.position.y + 1), LIGHT * tone, 1)
	var seal := Rect2(face.end.x - 34, face.position.y + 4, 25, 22)
	_cut(button, seal, 5, CLAY * tone)
	button.draw_texture_rect(PAW, Rect2(seal.get_center() - Vector2(7, 7), Vector2(14, 14)), false)


static func _vein(canvas: CanvasItem, points: Array[Vector2]) -> void:
	var edge := PackedVector2Array(points)
	var lighter := edge.duplicate()
	for index in lighter.size():
		lighter[index].y += 1
	canvas.draw_polyline(lighter, Color("e8c398"), 1)
	canvas.draw_polyline(edge, Color("af835c"), 1)


static func _polygon(canvas: CanvasItem, points: Array[Vector2], color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array(points), color)


static func _line(canvas: CanvasItem, points: Array[Vector2], color: Color) -> void:
	canvas.draw_polyline(PackedVector2Array(points), color, 1)


static func _cut(canvas: CanvasItem, rect: Rect2, inset: float, color: Color) -> void:
	var a := rect.position
	var b := rect.end
	_polygon(canvas, [a + Vector2(inset, 0), Vector2(b.x - inset, a.y), Vector2(b.x, a.y + inset),
		b - Vector2(0, inset), b - Vector2(inset, 0), Vector2(a.x + inset, b.y),
		Vector2(a.x, b.y - inset), a + Vector2(0, inset)], color)


static func _pixel_cut(image: Image, rect: Rect2i, cut: int, color: Color) -> void:
	for y in rect.size.y:
		var inset := maxi(0, cut - mini(y, rect.size.y - 1 - y))
		image.fill_rect(Rect2i(rect.position + Vector2i(inset, y), Vector2i(rect.size.x - inset * 2, 1)), color)
