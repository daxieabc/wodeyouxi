extends "res://scenes/ui/morale_display.gd"
## The battle header shows a single connected track for the live morale value.
const PIXEL_STYLE := preload("res://scenes/ui/pixel_style.gd")
const FOREST_STONE := preload("res://scenes/arena/forest_stone_art.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const LOSS_CENTER := Color("796347")
const STONE_SIZE := Vector2(132, 59)
const STONE_MARKS := [
	[FOREST_STONE.LIGHT, Color("424b42"), Color("637064"), Color("2a3028")],
	[DESERT.LIGHT, DESERT.DARK, Color("946c50"), DESERT.DARK],
	[GRAVEYARD.LIGHT, GRAVEYARD.DARK, Color("596971"), GRAVEYARD.INK],
]

var chapter_index := 0:
	set(index):
		chapter_index = index
		queue_redraw()
var _initialized := false
var _loss_tween: Tween
var _loss_end := 0
var _loss_fade := 0.0
var battle_room: Room

func bind_room(room: Room) -> void:
	battle_room = room
	set_value(PlayerStats.hp)

func set_value(amount: int) -> void:
	var previous := value
	super.set_value(amount)
	var effective := RULES.combat_value(value, battle_room)
	if effective > value:
		var bonus := roundi(RULES.bonus_ratio(effective) * 100)
		tooltip_text = GameLocale.format("首次重打按%d格士气计算属性", [effective])
		if bonus > 0:
			tooltip_text += "\n" + GameLocale.format("全队属性 +%d%%", [bonus])
	if not _initialized:
		_initialized = true
		return
	if value == previous:
		return
	if _loss_tween and _loss_tween.is_valid():
		_loss_tween.kill()
	_loss_fade = 0.0
	if value < previous and not GameSettings.values.get("reduce_motion", false):
		_loss_end = previous
		_set_loss_fade(1.0)
		_loss_tween = create_tween().set_ignore_time_scale(true)
		_loss_tween.tween_method(_set_loss_fade, 1.0, 0.0, 0.28)

func _set_loss_fade(fade: float) -> void:
	_loss_fade = fade
	queue_redraw()

func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var pixels := PIXEL_STYLE.FONT_GRID
	var font := PIXEL_STYLE.font_at(pixels)
	var label := GameLocale.text(caption)
	var count := "%d/%d" % [value, CAP]
	draw_set_transform(Vector2.ZERO, 0.0, size / STONE_SIZE)
	match chapter_index:
		1: DESERT.draw_morale_slab(self)
		2: GRAVEYARD.draw_morale_slab(self)
		_: _draw_stone_slab()
	var palette: Array = STONE_MARKS[chapter_index]
	_draw_carved_cells(palette)

	var text_at := Vector2(23, 25)
	var text_width := STONE_SIZE.x - text_at.x * 2.0
	var ink: Color = palette[3]
	draw_string(font, text_at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, ink)
	draw_string(font, text_at, count, HORIZONTAL_ALIGNMENT_RIGHT, text_width, pixels,
		Color("5a2f26") if value <= 1 else ink)
	draw_set_transform(Vector2.ZERO)

func _draw_stone_slab() -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(4, 37), Vector2(12, 18), Vector2(29, 9), Vector2(92, 10), Vector2(117, 14),
		Vector2(130, 33), Vector2(131, 45), Vector2(121, 54), Vector2(101, 57), Vector2(82, 56),
		Vector2(55, 58), Vector2(34, 56), Vector2(23, 58), Vector2(10, 52), Vector2(2, 44)]),
		FOREST_STONE.SHADOW)
	draw_colored_polygon(PackedVector2Array([
		Vector2(2, 35), Vector2(11, 20), Vector2(27, 11), Vector2(106, 10), Vector2(119, 17),
		Vector2(129, 34), Vector2(128, 45), Vector2(118, 52), Vector2(99, 55), Vector2(82, 53),
		Vector2(64, 57), Vector2(44, 53), Vector2(23, 56), Vector2(8, 49)]), FOREST_STONE.SIDE)
	draw_colored_polygon(PackedVector2Array([
		Vector2(4, 32), Vector2(12, 22), Vector2(17, 12), Vector2(30, 5), Vector2(47, 7),
		Vector2(60, 3), Vector2(78, 4), Vector2(92, 8), Vector2(105, 6), Vector2(117, 12),
		Vector2(125, 23), Vector2(129, 34), Vector2(123, 42), Vector2(112, 48), Vector2(97, 45),
		Vector2(81, 48), Vector2(63, 46), Vector2(46, 49), Vector2(31, 46), Vector2(19, 48),
		Vector2(7, 42)]), FOREST_STONE.FACE)
	# Broken edges and broad facets carry the shape at its actual HUD size.
	draw_colored_polygon(PackedVector2Array([
		Vector2(12, 22), Vector2(17, 12), Vector2(30, 5), Vector2(47, 7), Vector2(60, 3),
		Vector2(78, 4), Vector2(88, 8), Vector2(66, 8), Vector2(54, 10), Vector2(34, 9),
		Vector2(22, 14), Vector2(18, 23), Vector2(11, 29)]), FOREST_STONE.LIGHT)
	draw_colored_polygon(PackedVector2Array([
		Vector2(105, 6), Vector2(117, 12), Vector2(125, 23), Vector2(129, 34), Vector2(123, 42),
		Vector2(112, 48), Vector2(114, 41), Vector2(122, 31), Vector2(117, 21), Vector2(114, 15)]),
		FOREST_STONE.FACET)
	draw_colored_polygon(PackedVector2Array([
		Vector2(46, 49), Vector2(63, 46), Vector2(81, 48), Vector2(97, 45),
		Vector2(99, 55), Vector2(82, 53), Vector2(64, 57)]), Color("505a51"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(8, 39), Vector2(13, 40), Vector2(13, 44), Vector2(21, 47), Vector2(19, 52),
		Vector2(13, 49), Vector2(9, 49), Vector2(5, 44)]), FOREST_STONE.MOSS)
	draw_polyline(PackedVector2Array([
		Vector2(106, 47), Vector2(110, 49), Vector2(111, 52), Vector2(115, 52)]), Color("485349"), 1.0)

func _draw_carved_cells(palette: Array) -> void:
	# The near bevel catches light while the back of the shared channel stays in shade.
	draw_colored_polygon(PackedVector2Array([
		Vector2(16, 27), Vector2(116, 27), Vector2(120, 30), Vector2(122, 42), Vector2(119, 45),
		Vector2(16, 46), Vector2(11, 43), Vector2(12, 34)]), palette[0])
	draw_colored_polygon(PackedVector2Array([
		Vector2(17, 29), Vector2(114, 29), Vector2(118, 31), Vector2(120, 42),
		Vector2(116, 43), Vector2(16, 44), Vector2(13, 42), Vector2(14, 34)]), palette[1])
	for index in CAP:
		var start := float(index) / CAP
		var end := float(index + 1) / CAP
		var far_left := roundf(lerpf(17.0, 115.0, start)) + 1.0
		var far_right := roundf(lerpf(17.0, 115.0, end))
		var near_left := roundf(lerpf(14.0, 118.0, start)) + 1.0
		var near_right := roundf(lerpf(14.0, 118.0, end))
		var tint := _cell_tint(index, palette[2])
		draw_colored_polygon(PackedVector2Array([
			Vector2(far_left, 33), Vector2(far_right, 33),
			Vector2(near_right, 42), Vector2(near_left, 42)]), tint)
		draw_rect(Rect2(far_left, 33, far_right - far_left, 1), tint.darkened(0.22))

func _cell_tint(index: int, empty: Color) -> Color:
	if index < value:
		return LOW if value <= 1 else NORMAL
	if index < _loss_end:
		return empty.lerp(LOSS_CENTER, _loss_fade)
	return empty
