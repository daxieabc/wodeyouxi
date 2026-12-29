extends RefCounted
## Coordinates follow the painted signs, shelves and railing on the forest shop canvases.

const LAYOUT := preload("res://scenes/ui/screen_layout.gd")
const FIT := preload("res://scenes/ui/localized_layout.gd")
const TYPE := preload("res://scenes/ui/pixel_typography.gd")
const INK := Color("f3dfb9")
const HINT := Color("d7bd92")
const GOLD := Color("d9ad67")
const WOOD := Color("48382e")
const TEAL := Color("405c59")
const EDGE := Color("947458")
const PARCHMENT := Color("ecdfc6")
const PARCHMENT_INK := Color("45352c")
const SURROUND := Color("302820")
const BACK := Rect2(32, 660, 196, 42)
const EXIT := Rect2(1016, 660, 232, 42)
const TITLES := {
	"blacksmith": Rect2(75, 55, 333, 66),
	"apothecary": Rect2(80, 25, 361, 65),
	"gambler": Rect2(100, 25, 303, 55),
}
const WALLETS := {
	"blacksmith": Rect2(930, 64, 278, 47),
	"apothecary": Rect2(940, 34, 290, 47),
	"gambler": Rect2(928, 31, 292, 47),
}
const STOCK_SIZE := Vector2(228, 202)
const MERCHANT_TABS := Rect2(523, 77, 337, 42)
const FORGE := Rect2(496, 169, 725, 474)
const STOCK_COPY_EDITS := {
	"，每战一次": "",
	"同名不叠加。": "",
	"反伤不触发反伤。": "",
	"每第": "每",
	"本次普攻伤害的魔法伤害": "普攻伤害（魔法）",
	"受普攻命中时反弹": "受普攻时反弹",
	"远程攻击反弹": "远程反弹",
	"生命首次低于": "生命低于",
	"并免疫控制": "并免控",
	"Once per battle, all allies": "All allies",
	"Once per battle, falling": "Falling",
	"Once per battle, first equipping": "First equipping",
	" Duplicate effects do not stack.": "",
	" Reflected damage cannot reflect again.": "",
}

static var _body: FontVariation

static func fit(background_art: TextureRect, canvas: Control, view_size: Vector2) -> void:
	if view_size.x <= 0.0 or view_size.y <= 0.0: return
	var factor := minf(view_size.x / LAYOUT.DESIGN.x, view_size.y / LAYOUT.DESIGN.y)
	var footprint := LAYOUT.DESIGN * factor
	var origin := (view_size - footprint) * 0.5
	background_art.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	background_art.stretch_mode = TextureRect.STRETCH_SCALE
	background_art.position = origin
	background_art.size = footprint
	canvas.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	canvas.size = LAYOUT.DESIGN
	canvas.scale = Vector2.ONE * factor
	canvas.position = origin

static func stock_slot(slot: int) -> Rect2:
	return Rect2(Vector2(512 + (slot % 3) * 232, 164 if slot < 3 else 374), STOCK_SIZE)

static func stock_summary(description: String) -> String:
	# Keep the authored effect and values, with detailed rules in the item tooltip.
	var summary := GameLocale.text(description)
	for phrase: String in STOCK_COPY_EDITS:
		summary = summary.replace(phrase, STOCK_COPY_EDITS[phrase])
	return summary

static func body_font() -> Font:
	if _body == null:
		_body = FontVariation.new()
		_body.base_font = preload(TYPE.PROPORTIONAL_FONT_PATH)
	return _body

static func caption(parent: Control, text: String, rect: Rect2, pixels: int, color := INK, minimum_pixels := 12) -> Label:
	var label := Label.new()
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.clip_text = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	if pixels == 20 or pixels == 30:
		label.add_theme_font_override("font", body_font())
	elif pixels == 12 or pixels == 24:
		label.add_theme_font_override("font", TYPE.NATIVE_COMPACT_FONT)
	parent.add_child(label)
	FIT.bind(label, rect.size, pixels, minimum_pixels)
	return label

static func surface(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.border_width_bottom = 3
	style.set_corner_radius_all(3)
	style.anti_aliasing = false
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 3
	style.content_margin_bottom = 4
	return style

static func panel(parent: Control, rect: Rect2, fill: Color, edge := EDGE) -> Panel:
	var node := Panel.new()
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", surface(fill, edge))
	parent.add_child(node)
	return node

static func style_button(button: BaseButton, primary := false) -> void:
	button.set_meta("custom_hover_motion", true)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var base := GOLD if primary else TEAL
	var ink := PARCHMENT_INK if primary else INK
	button.add_theme_stylebox_override("normal", surface(base, EDGE))
	button.add_theme_stylebox_override("hover", surface(base.lightened(0.12), GOLD))
	button.add_theme_stylebox_override("pressed", surface(base.darkened(0.13), GOLD))
	button.add_theme_stylebox_override("hover_pressed", surface(base.lightened(0.05), GOLD))
	button.add_theme_stylebox_override("disabled", surface(Color("584b3b"), Color("77624d")))
	var focus := surface(Color.TRANSPARENT, GOLD.lightened(0.16))
	focus.draw_center = false
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, ink)
	button.add_theme_color_override("font_disabled_color", Color("c2ac87"))
	if button is Button:
		button.add_theme_font_override("font", body_font())
		button.add_theme_font_size_override("font_size", 20)

static func button(parent: Control, node_name: String, text: String, rect: Rect2, action: Callable, primary := false) -> Button:
	var control := Button.new()
	control.name = node_name
	control.text = text
	control.position = rect.position
	control.size = rect.size
	style_button(control, primary)
	control.pressed.connect(action)
	parent.add_child(control)
	FIT.bind(control, rect.size, 20)
	return control
