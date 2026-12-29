extends Line2D
## A two-tone pigment stroke on the calculator's accepted projectile path.

var pigment := Color("af7b79")


func prepare(color: Color) -> void:
	pigment = color.lerp(Color("9d746d"), .28)
	default_color = Color.TRANSPARENT
	width = 2.0
	antialiased = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func set_path(a: Vector2, b: Vector2) -> void:
	points = PackedVector2Array([a.round(), b.round()])
	queue_redraw()


func _draw() -> void:
	if points.size() != 2 or points[0].distance_squared_to(points[1]) < 1.0:
		return
	var a := points[0]
	var b := points[1]
	var under := pigment.lerp(Color("554744"), .56)
	draw_line(a + Vector2(0, 1), b + Vector2(0, 1), under, 4.0)
	draw_line(a, b, pigment, 2.0)
	var steps := clampi(floori(a.distance_to(b) / 11.0), 1, 28)
	for i in steps:
		var at := a.lerp(b, (i + .5) / steps).round()
		draw_rect(Rect2(at - Vector2(1, 1), Vector2(3, 1)), pigment.lightened(.22))
