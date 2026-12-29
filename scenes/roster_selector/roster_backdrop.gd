extends Control
## The camp clearing behind the recruitment sheets.

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var glade := preload("res://scenes/ui/outdoor_backdrop.gd").new()
	glade.show_behind_parent = true
	add_child(glade)
	resized.connect(queue_redraw)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("3d534a57"))
