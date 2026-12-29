extends Node2D
## Cultivation props sit on the bench stone, with their own price and progress tags.
const SMALL_SPROUT := preload("res://assets/ui/reserve_cultivation/sprout_small.png")
const GROWING_SPROUT := preload("res://assets/ui/reserve_cultivation/sprout_growing.png")
const MATURE_SPROUT := preload("res://assets/ui/reserve_cultivation/sprout_mature.png")
const WARM_NEST := preload("res://assets/ui/reserve_cultivation/warm_nest.png")
const GARDEN_CAPTION := Rect2(-16, 12, 32, 15)
const NEST_CAPTION := Rect2(-13, 13, 26, 14)

var nest := false
var progress := 0
var progress_limit := 5
var interactive := false
var _highlighted := false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func set_highlighted(highlighted: bool) -> void:
	if _highlighted == highlighted: return
	_highlighted = highlighted
	queue_redraw()

func _draw() -> void:
	var tint := Color.WHITE
	if interactive and _highlighted:
		tint = Color(1.12, 1.12, 1.12)
	elif not interactive:
		tint = Color("c2bdb0")
	if nest:
		_draw_nest(tint)
	else:
		_draw_sprout(tint)

func _draw_sprout(tint: Color) -> void:
	var plant := SMALL_SPROUT
	var mature := progress >= progress_limit
	if mature:
		plant = MATURE_SPROUT
	elif progress > 0:
		plant = GROWING_SPROUT
	# The source images have a shared clay-pot baseline and identical dimensions.
	draw_texture_rect(plant, Rect2(-17, -32, 34, 44), false, tint)
	var paper := Color("f7d18b") if mature else Color("e5c697")
	if interactive and _highlighted:
		paper = paper.lightened(0.23)
	_tag(GARDEN_CAPTION, paper, Color("775239"))
	var first := -float(6 * progress_limit - 1) * 0.5
	for index in progress_limit:
		var color := Color("eed08a") if mature else Color("c1df94")
		draw_rect(Rect2(first + index * 6, 28, 5, 3), Color("524b33"))
		if index < progress:
			draw_rect(Rect2(first + index * 6 + 1, 29, 3, 1), color)

func _draw_nest(tint: Color) -> void:
	draw_texture_rect(WARM_NEST, Rect2(-27, -16, 54, 30), false, tint)
	var paper := Color("eae2bf")
	if interactive and _highlighted:
		paper = paper.lightened(0.30)
	_tag(NEST_CAPTION, paper, Color("75664a"))
	for index in progress_limit:
		var center := Vector2((index - (progress_limit - 1) * 0.5) * 9.0, 29)
		draw_circle(center, 2.4, Color("5e5039"))
		draw_circle(center, 1.35, Color("f9da8b") if index < progress else Color("c4b99a"))

func _tag(bounds: Rect2, paper: Color, edge: Color) -> void:
	var shadow := Rect2(bounds.position + Vector2(0, 1), bounds.size)
	draw_colored_polygon(_cut_corners(shadow), Color(0.14, 0.13, 0.09, 0.32))
	draw_colored_polygon(_cut_corners(bounds), edge)
	draw_colored_polygon(_cut_corners(bounds.grow(-1)), paper)

func _cut_corners(bounds: Rect2) -> PackedVector2Array:
	var start := bounds.position
	var end := bounds.end
	return PackedVector2Array([
		Vector2(start.x + 3, start.y), Vector2(end.x - 3, start.y), Vector2(end.x, start.y + 3),
		Vector2(end.x, end.y - 3), Vector2(end.x - 3, end.y), Vector2(start.x + 3, end.y),
		Vector2(start.x, end.y - 3), Vector2(start.x, start.y + 3)
	])

