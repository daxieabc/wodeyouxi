extends Button

const Art := preload("res://scenes/expedition_room/tavern_enamel_art.gd")
var art_key := "button"
var plaque_rect := Rect2()
var accent := Color("d9c28f")
var plaque: TextureRect
var content: Control

func _ready() -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if plaque_rect.size == Vector2.ZERO: plaque_rect = Rect2(Vector2.ZERO, size)
	plaque = TextureRect.new()
	plaque.name = "EnamelArt"
	plaque.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plaque.texture = Art.texture(art_key)
	plaque.position = plaque_rect.position
	plaque.size = plaque_rect.size
	plaque.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plaque)
	content = Control.new()
	content.name = "Caption"
	content.position = plaque_rect.position
	content.size = plaque_rect.size
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	for signal_name in ["mouse_entered", "mouse_exited", "focus_entered", "focus_exited", "button_down", "button_up"]:
		connect(signal_name, _update_state)

func _update_state() -> void:
	var active := is_hovered() or has_focus()
	var offset := Vector2(0, 2 if is_pressed() else -3 if active else 0)
	plaque.position = plaque_rect.position + offset
	content.position = plaque.position
	plaque.modulate = Color("a9a096") if disabled else Color("d8cebf") if is_pressed() else Color(1.06,1.05,1.02) if active else Color.WHITE
	queue_redraw()

func _draw() -> void:
	if disabled or not is_instance_valid(plaque) or not (is_hovered() or has_focus()): return
	var center := Vector2(plaque_rect.get_center().x, plaque.position.y - 7)
	# A clear pixel pointer marks the entry, without outlining the character.
	draw_colored_polygon(PackedVector2Array([center+Vector2(-9,-9),center+Vector2(9,-9),center+Vector2(0,0)]), Color("514b42"))
	draw_colored_polygon(PackedVector2Array([center+Vector2(-6,-8),center+Vector2(6,-8),center+Vector2(0,-2)]), accent)
