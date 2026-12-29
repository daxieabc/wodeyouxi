extends Control
## Small pixel marks stay inside the portrait, leaving the price and count clear.
var tracked := false
var upgrade := false
var role := ""

func _init() -> void:
	name = "OfferMarks"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(4, 4)
	size = Vector2(50, 16)

func present(bookmarked: bool, can_upgrade: bool, recommended_role := "") -> void:
	if tracked == bookmarked and upgrade == can_upgrade and role == recommended_role: return
	tracked = bookmarked
	upgrade = can_upgrade
	role = recommended_role
	queue_redraw()

func _draw() -> void:
	if tracked:
		for i in 2:
			var ink := Color("35405d") if i == 0 else Color("6488bf")
			draw_rect(Rect2(i, i, 12 - 2 * i, 12 - 2 * i), ink)
			for y in 4:
				var w := 5 - y - i
				draw_rect(Rect2(i, 11 + y - i, w, 1), ink)
				draw_rect(Rect2(12 - i - w, 11 + y - i, w, 1), ink)
		draw_rect(Rect2(2, 5, 8, 2), Color("fff6cf"))
		draw_rect(Rect2(5, 2, 2, 8), Color("fff6cf"))
	elif not role.is_empty():
		# Explicit player bookmarks take precedence over the suggested pair.
		var core := role == "领队核心"
		var edge := Color("78431c") if core else Color("36586d")
		var fill := Color("ffcd74") if core else Color("d2e5f0")
		draw_rect(Rect2(0, 0, 15, 15), edge)
		draw_rect(Rect2(1, 1, 13, 13), fill)
		var glyph := preload("res://scenes/ui/pixel_style.gd").icon("paw" if core else "leaf", edge, 1)
		draw_texture(glyph, Vector2(2, 2))
	if upgrade:
		# A gold star, distinct in shape as well as hue from a blue bookmark.
		var rows := ["      1      ","     121     ","     121     ","    12221    ","1111222221111","1222222222221"," 12222222221 ","  122222221  ","  122222221  "," 12222122221 "," 12211 11221 "," 111     111 "]
		for y in rows.size():
			for x in rows[y].length():
				var shade: String = rows[y][x]
				if shade != " ": draw_rect(Rect2(37 + x, y, 1, 1), Color("754423") if shade == "1" else Color("ffdc63"))
