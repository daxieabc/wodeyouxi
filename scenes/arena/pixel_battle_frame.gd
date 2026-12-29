extends Control
## Decoration only; pointer input continues to the original HUD controls.
const ART := preload("res://scenes/arena/pixel_battle_art.gd")
var chapter_index := 0
var part := "panel"
var edge := 16.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)

func apply_chapter(chapter: int) -> void:
	chapter_index = clampi(chapter,0,2)
	queue_redraw()

func _draw() -> void:
	ART.draw(self,chapter_index,part,Rect2(Vector2.ZERO,size),edge)
