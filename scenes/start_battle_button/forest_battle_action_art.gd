extends RefCounted
## The approved paw-stone plate with Godot's native button feedback.

const STONE := preload("res://assets/ui/battle_stone/forest_start_battle_paw.png")
## Trim the transparent canvas to the same region shown in the approved preview.
const STONE_REGION := Rect2(99, 168, 1971, 382)
const CAPTION_LEFT := 0.06
const CAPTION_RIGHT := 0.76
const INK := Color("2f3b3d")


static func draw(button: Button) -> void:
	var tint := Color.WHITE
	match button.get_draw_mode():
		BaseButton.DRAW_DISABLED:
			tint = Color(0.80, 0.83, 0.81)
		BaseButton.DRAW_HOVER:
			tint = Color(1.11, 1.10, 1.07)
		BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED:
			tint = Color(0.88, 0.89, 0.87)
	var scale_factor := minf(button.size.x / STONE_REGION.size.x, button.size.y / STONE_REGION.size.y)
	var art_size := STONE_REGION.size * scale_factor
	var bounds := Rect2((button.size - art_size) * 0.5, art_size)
	button.draw_texture_rect_region(STONE, bounds, STONE_REGION, tint)
