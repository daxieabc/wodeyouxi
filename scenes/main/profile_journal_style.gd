extends RefCounted
## Paper surfaces and painted wood for the adventure archive.
const PIXELS = preload("res://scenes/ui/pixel_style.gd")
const INK := Color("3d4437")
const MUTED := Color("777963")
const PAPER := Color("e2ddcd")
const EDGE := Color("82816b")
const OCHRE := Color("b9a278")
const ARCHIVE_MUTED := Color("626a56")
const SIGN_REGIONS := {
	"neutral": Rect2(36, 692, 458, 118),
	"primary": Rect2(538, 692, 458, 118),
	"delete": Rect2(1042, 692, 459, 118),
}
const PALE_WOOD := Rect2(219, 47, 1464, 208)
const ARCHIVE_SIGN_REGIONS := {
	"neutral": PALE_WOOD,
	"primary": PALE_WOOD,
	"delete": Rect2(219, 582, 1464, 208),
	"return": PALE_WOOD,
}
const ARCHIVE_SIGN_TEXT := {
	"neutral": INK,
	"primary": Color("fff7e3"),
	"delete": Color("43241d"),
	"return": Color("302538"),
}
const ARCHIVE_SIGN_TINTS := {
	"primary": Color(0.34, 0.54, 0.78),
	"return": Color(0.74, 0.75, 1.0),
}

static func paper(fill := PAPER, edge := EDGE) -> StyleBoxTexture:
	return PIXELS.surface(fill, edge)

static func badge_style(fill: Color, edge: Color) -> StyleBoxTexture:
	var box := paper(fill, edge).duplicate() as StyleBoxTexture
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	return box

static func theme() -> Theme:
	var result := MapArt.paper_theme()
	result.default_font = MapArt.map_font()
	result.default_font_size = 16
	for type in ["Panel", "PanelContainer", "AcceptDialog", "Window", "TooltipPanel"]:
		result.set_stylebox("panel", type, paper())
	for type in ["Button", "Label", "LineEdit", "TooltipLabel"]:
		result.set_color("font_color", type, INK)
	result.set_stylebox("normal", "Button", paper())
	result.set_stylebox("hover", "Button", paper(Color("e9e4d5"), EDGE))
	result.set_stylebox("pressed", "Button", paper(OCHRE, EDGE))
	result.set_stylebox("hover_pressed", "Button", paper(OCHRE, EDGE))
	result.set_stylebox("disabled", "Button", paper(Color("c7c7b8"), EDGE))
	result.set_stylebox("focus", "Button", paper(Color.TRANSPARENT, INK))
	result.set_color("font_disabled_color", "Button", MUTED)
	result.set_color("font_placeholder_color", "LineEdit", MUTED)
	return result

static func button(node: Button, kind := "neutral") -> void:
	_action_text(node, 20, Color("eee8d8") if kind == "neutral" else INK, Color("a7aa99"))
	var texture := PIXELS.atlas("res://assets/ui/profiles/matte_plaques.png", SIGN_REGIONS[kind])
	_sign_faces(node, texture, Vector2(20, 6))
	node.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

static func archive_button(node: Button, kind: String) -> void:
	_action_text(node, 32, ARCHIVE_SIGN_TEXT[kind], ARCHIVE_MUTED)
	var texture := PIXELS.atlas("res://assets/ui/profiles/camp_archive_wood.png", ARCHIVE_SIGN_REGIONS[kind])
	_sign_faces(node, texture, Vector2(12, 5), ARCHIVE_SIGN_TINTS.get(kind, Color.WHITE))
	node.add_theme_stylebox_override("disabled", paper(Color("d9d4c4"), Color("a19884")))
	node.add_theme_stylebox_override("focus", paper(Color.TRANSPARENT, Color("3c4b36")))

static func _sign_faces(node: Button, texture: Texture2D, padding: Vector2, tint := Color.WHITE) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box := StyleBoxTexture.new()
		box.texture = texture
		box.content_margin_left = padding.x
		box.content_margin_right = padding.x
		box.content_margin_top = padding.y
		box.content_margin_bottom = padding.y
		box.modulate_color = tint
		if state == "hover": box.modulate_color *= Color(1.04, 1.04, 1.02)
		elif state in ["pressed", "hover_pressed"]: box.modulate_color *= Color(.86, .87, .82)
		elif state == "disabled": box.modulate_color *= Color(.62, .65, .59)
		node.add_theme_stylebox_override(state, box)

static func _action_text(node: Button, font_size: int, ink: Color, disabled: Color) -> void:
	node.set_meta("pixel_ui", true)
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.add_theme_font_override("font", PIXELS.font_at(font_size))
	node.add_theme_font_size_override("font_size", font_size)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		node.add_theme_color_override(state, ink)
	node.add_theme_color_override("font_disabled_color", disabled)

static func coin(parent: Control, at: Vector2, scale := 2) -> void:
	var stamp := PIXELS.icon("coin", Color("988660"), scale)
	artwork(parent, "CoinIcon", stamp, at, stamp.get_size())

static func artwork(parent: Control, node_name: String, texture: Texture2D, at: Vector2, bounds: Vector2) -> TextureRect:
	var art := TextureRect.new()
	art.name = node_name
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.texture = texture
	art.position = at
	art.size = bounds
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)
	return art

static func index_button(card: Button) -> void:
	card.set_meta("pixel_ui", true)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("normal", paper(Color("f1e8d4bf"), Color("b6a98c")))
	card.add_theme_stylebox_override("hover", paper(Color("faf1dc"), Color("8f9675")))
	var selected := paper(Color("e2e7cc"), Color("64754b"))
	card.add_theme_stylebox_override("pressed", selected)
	card.add_theme_stylebox_override("hover_pressed", selected)
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

static func archive_scrollbar(list: ScrollContainer) -> void:
	var bar := list.get_v_scroll_bar()
	bar.custom_minimum_size.x = 8
	var track := StyleBoxFlat.new()
	track.bg_color = Color("b5a98d42")
	track.set_corner_radius_all(2)
	track.corner_detail = 1
	track.anti_aliasing = false
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("scroll_focus", track)
	var grips := {
		"grabber": Color("887b64"),
		"grabber_highlight": Color("786a53"),
		"grabber_pressed": Color("6a5c47"),
	}
	for state in grips:
		var grip := track.duplicate() as StyleBoxFlat
		grip.bg_color = grips[state]
		bar.add_theme_stylebox_override(state, grip)
