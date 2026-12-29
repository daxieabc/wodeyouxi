extends Button
## Bounded, readable native tooltip for cards containing multiple lines.
var tooltip_font: Font
var tooltip_font_size := 16

func _make_custom_tooltip(for_text: String) -> Object:
	var paper := PanelContainer.new()
	paper.theme = MapArt.paper_theme()
	var style := preload("res://scenes/arena/sidebar_style.gd").style(Color("f5f1df"), Color("688a7b"), 8)
	style.set_content_margin_all(16)
	paper.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = for_text
	label.custom_minimum_size.x = 344
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("304d49"))
	if tooltip_font:
		label.add_theme_font_override("font", tooltip_font)
	label.add_theme_font_size_override("font_size", tooltip_font_size)
	label.add_theme_constant_override("line_spacing", 5)
	paper.add_child(label)
	return paper
