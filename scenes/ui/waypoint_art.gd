extends RefCounted

const TYPOGRAPHY := preload("res://scenes/ui/pixel_typography.gd")
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const PANELS := preload("res://assets/ui/waypoint/panels.png")
const CONTROLS_PATH := "res://assets/ui/waypoint/controls.png"
const CONTROLS := preload(CONTROLS_PATH)
const PANEL := Rect2(46, 99, 1446, 587)
const BUTTON := Rect2(65, 177, 1179, 258)
const CAMPFIRE := Rect2(158, 693, 369, 431)
const TRAINING_TARGET := Rect2(770, 675, 388, 473)


static func panel_art(parent: Control, bounds: Rect2, tint: Color, opacity: float) -> void:
	var art := NinePatchRect.new()
	art.name = "PaintedSurface"
	art.texture = PANELS
	art.region_rect = PANEL
	art.position = bounds.position
	# Keep the painted corners small on both a shallow caption and a tall list.
	art.size = bounds.size * 3.0
	art.scale = Vector2.ONE / 3.0
	art.patch_margin_left = 66
	art.patch_margin_right = 66
	art.patch_margin_top = 72
	art.patch_margin_bottom = 72
	art.self_modulate = Color(tint, opacity)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)


static func activity_icon(training: bool) -> AtlasTexture:
	return PIXELS.atlas(CONTROLS_PATH, TRAINING_TARGET if training else CAMPFIRE)


static func frame(fill: Color, edge: Color, border := 1) -> StyleBoxFlat:
	var surface := StyleBoxFlat.new()
	surface.bg_color = fill
	surface.border_color = edge
	surface.set_border_width_all(border)
	surface.set_corner_radius_all(5)
	surface.corner_detail = 1
	surface.anti_aliasing = false
	surface.draw_center = fill.a > 0.0
	return surface


static func style_button(button: Button, tint: Color, ink: Color, focus: Color) -> void:
	button.clip_text = true
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.set_meta("custom_hover_motion", true)
	button.add_theme_font_override("font", TYPOGRAPHY.NATIVE_COMPACT_FONT)
	button.add_theme_font_size_override("font_size", 24)
	var states := {"normal": 1.0, "hover": 1.09, "pressed": 0.89, "hover_pressed": 0.91, "disabled": 0.77}
	for state: String in states:
		var face := StyleBoxTexture.new()
		face.texture = CONTROLS
		face.region_rect = BUTTON
		var light: float = states[state]
		face.modulate_color = tint * Color(light, light, light, 0.79 if state == "disabled" else 1.0)
		face.content_margin_left = 18
		face.content_margin_right = 18
		face.content_margin_top = 4
		face.content_margin_bottom = 6
		button.add_theme_stylebox_override(state, face)
	button.add_theme_stylebox_override("focus", frame(Color.TRANSPARENT, focus, 2))
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color, ink)
	button.add_theme_color_override("font_disabled_color", ink.lightened(0.12))
