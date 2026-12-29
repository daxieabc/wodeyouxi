extends RefCounted
## Flax paper and matte wood for the forest recruitment clearing.
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const JOURNAL := preload("res://scenes/main/profile_journal_style.gd")
const PAPER := preload("res://assets/ui/expedition_ticket/journey_note.png")
const NOTE := preload("res://assets/ui/collection/field_note.png")
const INK := Color("354237")
const MUTED := Color("56634e")
const LIGHT_INK := Color("fff7df")
const WOOD_TINT := {"gold": Color("f6cc94"), "green": Color("727f61")}

static func heading_font() -> Font:
	return PIXELS.font()

static func surface(key := "paper", tint := Color.WHITE) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	match key:
		"paper":
			style.texture = PAPER
		"note":
			style.texture = NOTE
			style.region_rect = Rect2(0, 185, 2172, 353)
		_:
			style.texture = PIXELS.atlas("res://assets/ui/profiles/camp_archive_wood.png", JOURNAL.PALE_WOOD)
			tint *= WOOD_TINT.get(key, Color.WHITE)
	style.modulate_color = tint
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style

static func panel(parent: Node, id: String, rect: Rect2, key := "paper") -> Panel:
	var result := Panel.new()
	result.name = id
	result.position = rect.position
	result.size = rect.size
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_stylebox_override("panel", surface(key))
	parent.add_child(result)
	return result

static func button(target: Button, primary := false) -> void:
	target.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var key := "gold" if primary or state in ["pressed", "hover_pressed"] else "neutral"
		var tint := Color("dadacf") if state == "disabled" else Color(1.06, 1.04, 1.01) if state == "hover" else Color.WHITE
		target.add_theme_stylebox_override(state, surface(key, tint))
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color.TRANSPARENT
	focus.border_color = Color("516b52")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(4)
	focus.anti_aliasing = false
	target.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		target.add_theme_color_override(state, INK)
	target.add_theme_color_override("font_disabled_color", Color("5c6456"))
	target.add_theme_font_override("font", PIXELS.font())

static func dropdown(target: OptionButton) -> void:
	button(target)
	var open_face := surface("neutral", Color("eee6cc"))
	target.add_theme_stylebox_override("pressed", open_face)
	target.add_theme_stylebox_override("hover_pressed", open_face)
	target.add_theme_icon_override("arrow", PIXELS.icon("down", MUTED, 1))
	target.add_theme_constant_override("arrow_margin", 14)

	var list_theme := Theme.new()
	list_theme.default_font = PIXELS.font()
	list_theme.default_font_size = PIXELS.FONT_GRID
	var paper := surface()
	paper.content_margin_left = 14
	paper.content_margin_right = 14
	paper.content_margin_top = 9
	paper.content_margin_bottom = 9
	list_theme.set_stylebox("panel", "PopupMenu", paper)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color("d8e0c7")
	hover.set_corner_radius_all(2)
	hover.anti_aliasing = false
	list_theme.set_stylebox("hover", "PopupMenu", hover)
	list_theme.set_color("font_color", "PopupMenu", INK)
	list_theme.set_color("font_hover_color", "PopupMenu", INK)
	list_theme.set_color("font_disabled_color", "PopupMenu", MUTED)
	list_theme.set_constant("v_separation", "PopupMenu", 7)

	var paw := PIXELS.icon("paw", MUTED, 1)
	var blank := Image.create(paw.get_width(), paw.get_height(), false, Image.FORMAT_RGBA8)
	blank.fill(Color.TRANSPARENT)
	list_theme.set_icon("radio_checked", "PopupMenu", paw)
	list_theme.set_icon("radio_unchecked", "PopupMenu", ImageTexture.create_from_image(blank))
	target.get_popup().theme = list_theme

static func divider(parent: Node, x: float, height: float) -> void:
	var line := ColorRect.new()
	line.position = Vector2(x,22)
	line.size = Vector2(1,height-44)
	line.color = Color("b4a88d")
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
