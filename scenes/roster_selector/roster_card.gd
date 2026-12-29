extends Button
## Bounded tooltip on the same paper as the recruitment cards.
const STYLE = preload("res://scenes/roster_selector/roster_style.gd")
var _read_details := Callable()
var _details := ""

func set_card_tooltip(summary: String, read_details := Callable()) -> void:
	tooltip_text = summary
	_read_details = read_details
	_details = ""

func _get_tooltip(_at_position: Vector2) -> String:
	if not _read_details.is_valid(): return tooltip_text
	if _details.is_empty(): _details = _read_details.call()
	return _details

func _make_custom_tooltip(for_text: String) -> Object:
	var paper := PanelContainer.new()
	paper.theme = STYLE.theme()
	var box := STYLE.surface().duplicate()
	box.set_content_margin_all(16)
	paper.add_theme_stylebox_override("panel", box)
	var label := Label.new()
	label.text = for_text
	label.custom_minimum_size.x = 344
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", STYLE.INK)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_constant_override("line_spacing", 4)
	paper.add_child(label)
	return paper
