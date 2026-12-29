extends RefCounted
## Explicit styling for the shared native 16px font used throughout the game.
const PIXELS = preload("res://scenes/ui/pixel_style.gd")
const FONT = PIXELS.FONT

static func apply(control: Control, requested := 16) -> void:
	var pixels := PIXELS.native_font_size(requested)
	control.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if control is BaseButton: control.set_meta("pixel_ui", true)
	if control is RichTextLabel:
		for role in ["normal", "bold", "italics", "bold_italics", "mono"]:
			control.add_theme_font_override(role + "_font", FONT)
			control.add_theme_font_size_override(role + "_font_size", pixels)
	else:
		control.add_theme_font_override("font", FONT)
		control.add_theme_font_size_override("font_size", pixels)
