extends Control
## The art supplies the material. Native marks display the committed result.
const Service := preload("res://custom_nodes/gambler_service.gd")
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const ART := preload("res://scenes/expedition_room/tavern_enamel_art.gd")
const SECTOR_COLORS := [
	Color("596660"), Color("c3a575"), Color("596660"), Color("b0ae86"),
	Color("596660"), Color("c3a575"), Color("596660"), Color("d6ad6f"),
]
var kind := "wheel"
var value := 1:
	set(next): value = next; queue_redraw()
var angle := 0.0:
	set(next): angle = next; queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _draw() -> void:
	match kind:
		"wheel": _draw_wheel()
		"die": _draw_die()
		_: draw_texture_rect(ART.prop("coin"), Rect2(Vector2.ZERO, size), false)

func _draw_wheel() -> void:
	var center := size * 0.5
	var radius := size.x * 0.379
	draw_set_transform(center, angle)
	draw_texture_rect(ART.prop("wheel"), Rect2(-center, size), false)
	draw_set_transform(Vector2.ZERO)
	for index in Service.WHEEL_MULTIPLIERS.size():
		var start := angle - PI / 2 - PI / 8 + index * TAU / 8
		var points := PackedVector2Array([center])
		for step in 13:
			points.append(center + Vector2.from_angle(start + step * TAU / 96) * radius)
		draw_colored_polygon(points, SECTOR_COLORS[index])
		draw_line(center, points[1], Color("624d3c"), 2)
		var at := center + Vector2.from_angle(start + PI / 8) * radius * 0.71
		var ink := Color("f7ead6") if index % 2 == 0 else Color("4a3b30")
		draw_string(PIXELS.font(), (at - Vector2(20, -7)).round(), "×%d" % Service.WHEEL_MULTIPLIERS[index], HORIZONTAL_ALIGNMENT_CENTER, 40, PIXELS.FONT_GRID, ink)
	draw_texture_rect(ART.prop("coin"), Rect2(center - Vector2(12, 12), Vector2(24, 24)), false)
	# The pointer stays fixed as the sectors rotate underneath it.
	draw_texture_rect(ART.prop("pointer"), Rect2(center.x - 12, 0, 24, 33), false)

func _draw_die() -> void:
	draw_texture_rect(ART.prop("die"), Rect2(Vector2.ZERO, size), false)
	var dots: Array[Vector2] = []
	if value % 2 == 1: dots.append(Vector2(0.5, 0.5))
	if value >= 2: dots.append_array([Vector2(0.25, 0.25), Vector2(0.75, 0.75)])
	if value >= 4: dots.append_array([Vector2(0.25, 0.75), Vector2(0.75, 0.25)])
	if value == 6: dots.append_array([Vector2(0.25, 0.5), Vector2(0.75, 0.5)])
	for dot in dots: draw_circle(dot * size, 5, Color("4e4039"), true, -1, false)

