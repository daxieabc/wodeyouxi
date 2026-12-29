extends Button
## A single production event choice. Only the host commits the transaction.
const Paper = preload("res://scenes/ui/pixel_style.gd")
const Guide = preload("res://scenes/bestiary/field_guide_style.gd")
const ORDERS := preload("res://custom_nodes/adventure_event_runtime.gd").ORDERS
const FIELD_FLAG := preload("res://assets/ui/map_icons/trail_current.svg")
const INK := Color("343d43")
const MUTED := Color("535e5e")
const REWARD := Color("406653")
const COST := Color("894a36")

var option: Dictionary
var chapter := 0
var accent := Color("9baea7")
var portrait: Texture2D
var _content: MarginContainer
var _badges: Array[PanelContainer] = []
var _layout_pending := false

func _choice_icon(kind: String) -> Texture2D:
	if portrait: return portrait
	if kind == "training": return MapArt.landmark(Room.Type.TREASURE, chapter)
	if kind == "battle":
		var action := str(option.get("id", "")).get_slice(":", 0)
		if action in ORDERS: return FIELD_FLAG
		if action == "treasure": return MapArt.landmark(Room.Type.ELITE, chapter)
		return MapArt.landmark(Room.Type.MONSTER, chapter)
	return Paper.icon(kind, accent.darkened(0.35), 4)

func _ready() -> void:
	set_meta("pixel_ui", true)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	text = ""
	disabled = not bool(option.get("enabled", true))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
	custom_minimum_size.y = 112
	_style()
	_content = MarginContainer.new()
	_content.name = "Content"
	add_child(_content)
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]: _content.add_theme_constant_override("margin_" + side, 16)
	for side in ["top", "bottom"]: _content.add_theme_constant_override("margin_" + side, 14)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	_content.add_child(column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 10)
	column.add_child(heading)
	var presentation: Dictionary = option.get("presentation", {})
	var icon := TextureRect.new()
	icon.name = "OptionIcon"
	var kind := str(presentation.get("icon_kind", "event"))
	icon.texture = _choice_icon(kind)
	icon.material = preload("res://assets/shaders/expedition_icon.tres")
	icon.custom_minimum_size = Vector2(42, 42) if portrait else (Vector2(40, 32) if kind in ["training", "battle"] else Vector2(30, 30))
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(icon)
	var title := _label("OptionTitle", str(option.get("label", "")), 19, INK)
	title.add_theme_font_override("font", Paper.font(650))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(title)
	var arrow := _label("ActionIndicator", "→" if not disabled else "", 24, accent.darkened(0.35))
	arrow.custom_minimum_size.x = 16
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.add_child(arrow)
	var benefits := HFlowContainer.new()
	benefits.name = "OptionBenefits"
	benefits.add_theme_constant_override("h_separation", 6)
	benefits.add_theme_constant_override("v_separation", 5)
	column.add_child(benefits)
	for benefit: Dictionary in presentation.get("badges", []):
		var badge := PanelContainer.new()
		badge.name = "Cost" if benefit.get("kind") == "cost" else "Reward"
		var color := COST if benefit.get("kind") == "cost" else REWARD
		var box := StyleBoxFlat.new()
		box.bg_color = color.lightened(0.88)
		box.set_corner_radius_all(0)
		box.anti_aliasing = false
		box.content_margin_left = 9
		box.content_margin_right = 9
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		badge.add_theme_stylebox_override("panel", box)
		var label := _label("BenefitText", str(benefit.get("text", "")), 14, color)
		badge.add_child(label)
		benefits.add_child(badge)
		_badges.append(badge)
	benefits.visible = not _badges.is_empty()
	var description := _label("OptionDescription", str(presentation.get("description", option.get("detail", ""))), 14, MUTED)
	description.visible = not description.text.is_empty()
	column.add_child(description)
	var reason := _label("UnavailableReason", str(option.get("reason", "")), 14, COST)
	reason.visible = disabled and not reason.text.is_empty()
	column.add_child(reason)
	_ignore_mouse(_content)
	resized.connect(_queue_layout)
	_content.minimum_size_changed.connect(_queue_layout)
	_queue_layout()

func _label(node_name: String, value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("line_spacing", 2)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

func _queue_layout() -> void:
	if _layout_pending: return
	_layout_pending = true
	_measure.call_deferred()

func _measure() -> void:
	_layout_pending = false
	if not is_instance_valid(_content) or size.x < 50: return
	for badge in _badges:
		var label: Label = badge.get_child(0)
		var width := label.get_theme_font("font").get_string_size(GameLocale.text(label.text), HORIZONTAL_ALIGNMENT_LEFT, -1, preload("res://scenes/ui/pixel_style.gd").native_font_size(14)).x + 20
		badge.custom_minimum_size.x = minf(width, size.x - 32)
	var height := maxf(112, ceilf(_content.get_combined_minimum_size().y))
	if not is_equal_approx(custom_minimum_size.y, height): custom_minimum_size.y = height

func _ignore_mouse(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child is Control: _ignore_mouse(child)

func _style() -> void:
	var pigments := {"normal": Color.WHITE, "hover": Color("fff0d8"), "pressed": Color("edd5a7"),
		"hover_pressed": Color("f3dcaf"), "disabled": Color("dbdbce")}
	for state: String in pigments:
		var box := Guide.attribute_card().duplicate() as StyleBoxTexture
		box.modulate_color = pigments[state]
		add_theme_stylebox_override(state, box)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("866b46")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(4)
	add_theme_stylebox_override("focus", focus)
