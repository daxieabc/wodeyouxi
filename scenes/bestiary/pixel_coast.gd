extends Control
## Lakeside camp behind the guide, with a quieter field station behind specimens.
const STATION := preload("res://assets/environments/scenes/field_station.png")
var specimen := false
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not specimen:
		add_child(preload("res://scenes/ui/outdoor_backdrop.gd").new(true))
		return
	resized.connect(queue_redraw)
func _draw() -> void:
	if not specimen or size.x <= 0.0 or size.y <= 0.0: return
	var artwork := STATION
	var dimensions := artwork.get_size()
	var zoom := maxf(size.x / dimensions.x, size.y / dimensions.y)
	var crop := size / zoom
	var destination := Rect2(Vector2.ZERO, size)
	draw_texture_rect_region(artwork, destination, Rect2((dimensions - crop) * 0.5, crop))
	draw_rect(destination, Color("f3efdf", 0.62))
