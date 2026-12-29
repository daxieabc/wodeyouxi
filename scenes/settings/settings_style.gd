extends RefCounted
## Thin paper surfaces and compact controls for the camp settings sheet.
const TYPE = preload("res://scenes/ui/readable_pixel_font.gd")
const TYPOGRAPHY := preload("res://scenes/ui/pixel_typography.gd")
const PIXELS = preload("res://scenes/ui/pixel_style.gd")
const CAMP := preload("res://scenes/collection/observation_style.gd")
const SHEET_ART := preload("res://assets/ui/settings/settings_sheet.png")
const INK := CAMP.INK
const MUTED := CAMP.MUTED
const PAPER := Color("f0e8d4")
const EDGE := Color("ada084")
const GOLD := Color("e6b778")
const SAGE := Color("687f64")

static func sheet(padding := Vector2.ZERO) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = SHEET_ART
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	return box

static func panel(fill := PAPER, edge := EDGE, padding := 16) -> StyleBoxTexture:
	var box := PIXELS.surface(fill, edge).duplicate() as StyleBoxTexture
	box.set_content_margin_all(padding)
	return box

static func theme() -> Theme:
	var result := Theme.new()
	result.default_font = TYPE.FONT
	result.default_font_size = PIXELS.FONT_GRID
	for type in ["Panel", "PanelContainer", "PopupMenu", "TooltipPanel", "AcceptDialog"]:
		result.set_stylebox("panel", type, panel())
	for type in ["Label", "Button", "OptionButton", "TooltipLabel", "PopupMenu"]:
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			result.set_color(state, type, INK)
		result.set_color("font_disabled_color", type, MUTED)
		result.set_constant("outline_size", type, 0)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var fill := Color("efe5ce")
		match state:
			"hover":
				fill = Color("f7efdd")
			"pressed", "hover_pressed":
				fill = Color("ddd2b9")
			"disabled":
				fill = Color("ded8c6")
			"focus":
				fill = Color.TRANSPARENT
		result.set_stylebox(state, "Button", panel(fill, SAGE if state == "focus" else EDGE, 8))
	result.set_stylebox("scroll", "VScrollBar", panel(Color("d4cab1"), Color("c3b895"), 5))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		result.set_stylebox(state, "VScrollBar", panel(SAGE if state == "grabber" else GOLD, EDGE, 5))
	var separator := StyleBoxLine.new()
	separator.color = Color("aaa48a99")
	separator.thickness = 1
	separator.grow_begin = -8
	separator.grow_end = -8
	result.set_stylebox("separator", "HSeparator", separator)
	var vertical := separator.duplicate() as StyleBoxLine
	vertical.vertical = true
	vertical.grow_begin = 0
	vertical.grow_end = 0
	result.set_stylebox("separator", "VSeparator", vertical)
	return result

static func wood_button(button: Button, primary := false) -> void:
	CAMP.button(button, primary)
	TYPE.apply(button, 32)

static func tab(button: Button) -> void:
	wood_button(button)
	for state in ["pressed", "hover_pressed"]:
		var tint := Color("ffdfbd") if state == "hover_pressed" else Color("ffd4ab")
		var face := CAMP.surface("gold", tint)
		face.content_margin_left = 36
		face.content_margin_right = 36
		button.add_theme_stylebox_override(state, face)
		button.add_theme_color_override("font_" + state + "_color", Color("38291e"))
	var focus := button.get_theme_stylebox("focus") as StyleBoxFlat
	focus.border_color = Color("765336")

	for right: bool in [false, true]:
		var leaf := TextureRect.new()
		leaf.texture = PIXELS.icon("leaf", Color("805029"), 2)
		leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		leaf.flip_h = right
		leaf.visible = button.button_pressed
		button.add_child(leaf)
		leaf.set_anchors_preset(Control.PRESET_CENTER_RIGHT if right else Control.PRESET_CENTER_LEFT)
		leaf.offset_left = -32.0 if right else 10.0
		leaf.offset_right = leaf.offset_left + leaf.texture.get_width()
		leaf.offset_top = -11.0
		leaf.offset_bottom = 11.0
		button.toggled.connect(leaf.set_visible)

static func help_text(label: Label) -> void:
	var font := FontVariation.new()
	font.base_font = preload(TYPOGRAPHY.PROPORTIONAL_FONT_PATH)
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", TYPOGRAPHY.PROPORTIONAL_BODY_SIZE)

static func toggle(button: CheckButton) -> void:
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(state, empty)
	button.add_theme_stylebox_override("focus", panel(Color.TRANSPARENT, SAGE, 0))
	button.add_theme_icon_override("unchecked", _switch_icon(Color("ada390"), 4))
	button.add_theme_icon_override("checked", _switch_icon(SAGE, 36))
	button.add_theme_icon_override("unchecked_disabled", _switch_icon(Color("bab4a7"), 4))
	button.add_theme_icon_override("checked_disabled", _switch_icon(Color("909684"), 36))

static func _switch_icon(fill: Color, thumb_x: int) -> ImageTexture:
	var image := Image.create(60, 26, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	var edge := fill.darkened(0.24)
	for rect: Rect2i in [Rect2i(6, 1, 48, 24), Rect2i(2, 5, 56, 16), Rect2i(0, 9, 60, 8)]:
		image.fill_rect(rect, edge)
	for rect: Rect2i in [Rect2i(6, 2, 48, 22), Rect2i(3, 6, 54, 14), Rect2i(1, 10, 58, 6)]:
		image.fill_rect(rect, fill)
	var thumb := Color("f5ebd5")
	image.fill_rect(Rect2i(thumb_x + 3, 4, 14, 18), thumb)
	image.fill_rect(Rect2i(thumb_x, 7, 20, 12), thumb)
	return ImageTexture.create_from_image(image)

static func slider(slider_node: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color("cfc5ad")
	track.border_color = Color("9e957d")
	track.set_border_width_all(1)
	track.set_corner_radius_all(2)
	track.set_content_margin_all(3)
	track.anti_aliasing = false
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = SAGE
	fill.border_color = Color("536a50")
	slider_node.add_theme_stylebox_override("slider", track)
	slider_node.add_theme_stylebox_override("grabber_area", fill)
	slider_node.add_theme_stylebox_override("grabber_area_highlight", fill)

	var image := Image.create(18, 22, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(2, 0, 14, 22), Color("7f6949"))
	image.fill_rect(Rect2i(0, 2, 18, 18), Color("7f6949"))
	image.fill_rect(Rect2i(2, 2, 14, 18), GOLD)
	image.fill_rect(Rect2i(4, 4, 2, 13), Color("f0d3a4"))
	image.fill_rect(Rect2i(12, 6, 2, 12), Color("ba8e5e"))
	var grip := ImageTexture.create_from_image(image)
	for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider_node.add_theme_icon_override(state, grip)
	var tick := Image.create(1, 6, false, Image.FORMAT_RGBA8)
	tick.fill(Color("958c73"))
	slider_node.add_theme_icon_override("tick", ImageTexture.create_from_image(tick))

static func restyle_dialog(node: Node) -> void:
	if node is Control: node.theme = theme()
	if node is Label or node is RichTextLabel or node is BaseButton:
		TYPE.apply(node, 32 if node is Label and node.get_theme_font_size("font_size") >= 24 else 16)
	if node is PanelContainer: node.add_theme_stylebox_override("panel", panel())
	for child in node.get_children(): restyle_dialog(child)
