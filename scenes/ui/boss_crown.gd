extends RefCounted

static func paint(on: CanvasItem, at: Vector2) -> void:
	var ink := Color("603623")
	var gold := Color("f5b740")
	var light := Color("fff0a4")
	for x in [0, 5, 10]:
		var y := 0 if x == 5 else 2
		on.draw_rect(Rect2(at + Vector2(x, y), Vector2(3, 5)), ink)
		on.draw_rect(Rect2(at + Vector2(x + 1, y + 1), Vector2(1, 4)), light)
	on.draw_rect(Rect2(at + Vector2(1, 5), Vector2(11, 5)), ink)
	on.draw_rect(Rect2(at + Vector2(2, 5), Vector2(9, 2)), gold)
	on.draw_rect(Rect2(at + Vector2(2, 8), Vector2(9, 1)), light)
	on.draw_rect(Rect2(at + Vector2(6, 5), Vector2(1, 2)), Color("bc4430"))
