extends Button
## The painted wood stays fixed. Hover and focus only light its inner surface.

var _surface := Rect2()
var _accent := Color.WHITE


func _init() -> void:
	set_meta("pixel_ui", true)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, empty)


func mount(hit: Rect2, surface: Rect2, accent: Color) -> void:
	position = hit.position
	size = hit.size
	_surface = Rect2(surface.position - hit.position, surface.size)
	_accent = accent


func _ready() -> void:
	for redraw_signal: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited, button_down, button_up]:
		redraw_signal.connect(queue_redraw)


func _draw() -> void:
	if disabled:
		return
	match get_draw_mode():
		BaseButton.DRAW_HOVER:
			draw_rect(_surface, Color(_accent, 0.11))
		BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED:
			draw_rect(_surface, Color(0.10, 0.07, 0.05, 0.22))
	if has_focus():
		draw_rect(_surface, Color(_accent, 0.75), false, 1.0)
