extends Control
## Real card faces are UI, so numbers stay crisp and hidden cards disclose nothing.
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const ART := preload("res://scenes/expedition_room/tavern_enamel_art.gd")
var rank := 1
var face_down := false
var suit_index := 0
var reward_multiplier := -1
var back_light := Color.WHITE

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()

func _draw() -> void:
	var bounds := Rect2(Vector2.ZERO, size - Vector2(4, 5))
	if face_down:
		draw_texture_rect(ART.prop("card_back"), bounds, false, back_light)
		return
	draw_texture_rect(ART.prop("card_face"), bounds, false)
	var ink := Color("aa5749") if suit_index % 2 == 0 else Color("27483f")
	var caption := "A" if rank == 1 else "J" if rank == 11 else "Q" if rank == 12 else "K" if rank == 13 else str(rank)
	var font_size := PIXELS.FONT_GRID
	var font := PIXELS.font_at(font_size)
	if reward_multiplier >= 0:
		draw_string(font,Vector2(10,roundf(size.y*0.55)),"×%d" % reward_multiplier,HORIZONTAL_ALIGNMENT_CENTER,size.x-24,PIXELS.native_font_size(32),ink)
		return
	draw_string(font, Vector2(9, 26), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
	draw_string(font, Vector2(size.x - 32, size.y - 18), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
	var center := Vector2(size.x / 2 - 2, size.y / 2)
	# Native suit shapes with sharp pixel edges.
	draw_colored_polygon(PackedVector2Array([center + Vector2(0,-15),center + Vector2(12,0),center + Vector2(0,15),center + Vector2(-12,0)]), ink)

