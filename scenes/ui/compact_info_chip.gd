extends PanelContainer
## Shared icon/value surface; one bounded explanation per hover target.
const STYLE = preload("res://scenes/arena/sidebar_style.gd")
var icon: TextureRect
var value_label: Label
var heading := ""
var detail := ""
var related_metrics: Array[Dictionary] = []
var _built := false
var _dense := false

func configure(texture: Texture2D, value: String, title: String, explanation := "", dimensions := Vector2(64, 30), icon_size := 20) -> void:
	_build()
	_dense = dimensions.y <= 22
	custom_minimum_size = dimensions
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	icon.texture = texture
	value_label.text = value
	value_label.visible = not value.is_empty()
	heading = title
	detail = explanation
	tooltip_text = title
	set_active(false)

func _build() -> void:
	if _built: return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 2)
	add_child(row)
	icon = TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	value_label = Label.new()
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.add_theme_font_size_override("font_size", 14)
	value_label.add_theme_color_override("font_color", Color("304d49"))
	row.add_child(value_label)

func set_active(active: bool, specialty := false) -> void:
	var surface := STYLE.style(Color("d9e9d8") if active else Color("e5e9da"), Color("5d9572") if active else Color("b6a07a") if specialty else Color("b3c3ae"), 3)
	surface.set_border_width_all(2 if active else 1)
	surface.content_margin_left = 2 if _dense else 5
	surface.content_margin_right = 2 if _dense else 5
	surface.content_margin_top = 1 if _dense else 3
	surface.content_margin_bottom = 1 if _dense else 3
	add_theme_stylebox_override("panel", surface)

func set_specialty_skill_active(active: bool) -> void:
	var surface := STYLE.style(Color("f4e3ad") if active else Color("dedfd7"), Color("b48b39") if active else Color("a2ada2"), 3)
	surface.set_border_width_all(2 if active else 1)
	surface.content_margin_left = 5
	surface.content_margin_right = 5
	surface.content_margin_top = 3
	surface.content_margin_bottom = 3
	add_theme_stylebox_override("panel", surface)
	icon.modulate = Color.WHITE if active else Color("87948680")
	set_meta("skill_active", active)

func _make_custom_tooltip(_text: String) -> Object:
	var card := hover_card(heading, detail, icon.texture)
	if not related_metrics.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		card.get_child(0).add_child(row)
		for entry: Dictionary in related_metrics:
			var metric := get_script().new() as PanelContainer
			metric.configure(entry.texture, entry.value, entry.title, "", Vector2(138,30), 20)
			row.add_child(metric)
	return card

static func hover_card(title: String, explanation: String, texture: Texture2D = null) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.theme = MapArt.paper_theme()
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := STYLE.style(Color("f1efdc"), Color("6e8c79"), 5)
	paper.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", paper)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	column.add_child(row)
	if texture:
		var image := TextureRect.new()
		image.custom_minimum_size = Vector2(24,24)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.texture = texture
		row.add_child(image)
	var label := Label.new()
	label.text = GameLocale.text(title)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 252 if texture else 282
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color("304d49"))
	row.add_child(label)
	if not explanation.is_empty():
		var body := Label.new()
		body.text = GameLocale.text(explanation)
		body.custom_minimum_size.x = 282
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_theme_font_size_override("font_size", 14)
		body.add_theme_color_override("font_color", Color("526b62"))
		column.add_child(body)
	return panel
