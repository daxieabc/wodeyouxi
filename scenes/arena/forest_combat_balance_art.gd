extends RefCounted
## Compact pixel-art beam and stone base for each battlefield.

const FOOTPRINT := Vector2(96, 70)
const PAW := preload("res://assets/ui/battle_indicators/paw_filled.svg")
const CREST := preload("res://assets/ui/battle_indicators/enemy_crest.svg")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const LINEN := Color("ede0c4")
const BORDER := Color("4a4e40")
const DARK_STONE := Color("555d55")
const STONE := Color("798279")
const LIGHT_STONE := Color("a7ada0")
const MATERIALS := [
	[Color("503f2b"), Color("b48e5a"), DARK_STONE, Color("637054"), Color("a26743")],
	[DESERT.DARK, DESERT.BRASS, DESERT.CLAY, DESERT.TEAL_SHADOW, DESERT.CLAY],
	[GRAVEYARD.DARK, GRAVEYARD.BRASS, GRAVEYARD.SHADE, GRAVEYARD.PATINA, GRAVEYARD.BRONZE],
]


static func draw(canvas: CanvasItem, tier: float, chapter := 0) -> void:
	match chapter:
		1: DESERT.draw_balance_base(canvas)
		2: GRAVEYARD.draw_balance_base(canvas)
		_: _draw_stone_base(canvas)
	var palette: Array = MATERIALS[chapter]

	# The paw represents allies at the left end of the beam.
	var tilt := roundf((2.0 - tier) * 6.0)
	var left_y := 40.0 - tilt
	var right_y := 40.0 + tilt
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(13, left_y), Vector2(82, right_y), Vector2(84, right_y + 2),
		Vector2(83, right_y + 5), Vector2(12, left_y + 5), Vector2(11, left_y + 2)]),
		palette[0])
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(14, left_y), Vector2(82, right_y), Vector2(82, right_y + 2),
		Vector2(13, left_y + 2)]), palette[1])
	canvas.draw_rect(Rect2(46, 39, 5, 5), palette[2])
	canvas.draw_rect(Rect2(47, 39, 2, 2), Color("ddb16b"))
	_draw_weight(canvas, Vector2(9, left_y - 22), PAW, palette[3])
	_draw_weight(canvas, Vector2(64, right_y - 22), CREST, palette[4])


static func _draw_stone_base(canvas: CanvasItem) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(28, 65), Vector2(32, 60), Vector2(40, 59), Vector2(45, 56),
		Vector2(58, 57), Vector2(66, 62), Vector2(68, 67), Vector2(34, 69)]), Color("303923"))
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(32, 62), Vector2(36, 54), Vector2(43, 53), Vector2(45, 34),
		Vector2(52, 34), Vector2(55, 52), Vector2(60, 55), Vector2(64, 62),
		Vector2(59, 66), Vector2(37, 66)]), DARK_STONE)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(34, 60), Vector2(39, 54), Vector2(46, 53), Vector2(53, 53),
		Vector2(59, 56), Vector2(60, 60), Vector2(51, 63), Vector2(40, 63)]), STONE)
	canvas.draw_rect(Rect2(46, 41, 3, 13), LIGHT_STONE)
	canvas.draw_rect(Rect2(36, 59, 8, 3), Color("7d884a"))
	canvas.draw_rect(Rect2(40, 57, 5, 2), Color("8f9a53"))


static func _draw_weight(canvas: CanvasItem, at: Vector2, icon: Texture2D, face: Color) -> void:
	_draw_cut_rect(canvas, Rect2(at, Vector2(24, 24)), BORDER, 4)
	_draw_cut_rect(canvas, Rect2(at, Vector2(24, 21)), face, 3)
	_draw_cut_rect(canvas, Rect2(at + Vector2(2, 1), Vector2(20, 17)), LINEN, 3)
	canvas.draw_texture_rect(icon, Rect2(at + Vector2(5, 2), Vector2(14, 14)), false)


static func _draw_cut_rect(canvas: CanvasItem, bounds: Rect2, color: Color, cut: float) -> void:
	var left := bounds.position.x
	var top := bounds.position.y
	var right := bounds.end.x
	var bottom := bounds.end.y
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(left + cut, top), Vector2(right - cut, top), Vector2(right, top + cut),
		Vector2(right, bottom - cut), Vector2(right - cut, bottom), Vector2(left + cut, bottom),
		Vector2(left, bottom - cut), Vector2(left, top + cut)]), color)
