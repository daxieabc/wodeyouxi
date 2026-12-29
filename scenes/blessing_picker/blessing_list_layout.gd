extends RefCounted
## The guide and the blessing list share the same authored layout in each chapter.

const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const TYPOGRAPHY := preload("res://scenes/ui/pixel_typography.gd")
const FIT := preload("res://scenes/ui/localized_layout.gd")
const ICONS := preload("res://scenes/ui/blessing_icons.gd")
const PAINT := preload("res://scenes/ui/waypoint_art.gd")
const CHAPTER_LABELS := ["第一幕 · 森林", "第二幕 · 沙漠", "第三幕 · 墓地"]
const THEMES := [
	{
		"panel": Color(1.05, 1.10, 1.22), "row": Color("f5f6f0"), "active": Color("cddcd7"),
		"ink": Color("263b3d"), "accent": Color("546f68"), "heading": Color("e1e8cf"),
		"button": Color(0.98, 1.05, 1.12),
	},
	{
		"panel": Color(1.12, 1.02, 0.90), "row": Color("f0e4ce"), "active": Color("dfc79f"),
		"ink": Color("45382e"), "accent": Color("89684b"), "heading": Color("f5dcaf"),
		"button": Color(1.12, 1.01, 0.84),
	},
	{
		"panel": Color(0.91, 1.00, 1.17), "row": Color("e3e8ed"), "active": Color("c0cddb"),
		"ink": Color("2c3544"), "accent": Color("596f85"), "heading": Color("dadfe9"),
		"button": Color(0.86, 0.98, 1.16),
	},
]
const LIGHT_TEXT := Color("fff5d9")


static func build(host: Control) -> void:
	var chapter: int = host.chapter_index
	var guide: Dictionary = host.GUIDES[chapter]
	var colors: Dictionary = THEMES[chapter]
	var root := Control.new()
	root.name = "ChoicePanel"
	host.choice_panel = root
	host.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop := TextureRect.new()
	backdrop.name = "ExpeditionBackdrop"
	backdrop.material = preload("res://scenes/expedition_room/storybook_still.tres")
	backdrop.texture = preload("res://scenes/ui/transition_assets.gd").take(guide.background) as Texture2D
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_guide(host, root, chapter, guide, colors)
	var list := _painted_panel(root, "BlessingList", Rect2(556, 40, 680, 640), colors.panel, 0.89)
	_label(list, "Invitation", "本幕祝福", Rect2(32, 22, 616, 40), 32, colors.ink)
	_rule(list, Rect2(32, 70, 616, 1), colors.accent)
	for index in range(host.offers.size()):
		_card(host, list, host.offers[index], index, colors)
	_rule(list, Rect2(32, 530, 616, 1), colors.accent)
	_label(list, "RunSummary", "领队%d级  ·  人口上限%d  ·  %d金币" % [PlayerStats.level, PlayerStats.get_population_limit(), PlayerStats.gold], Rect2(33, 550, 350, 58), 18, colors.ink, true).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_confirm_button(host, list, colors)
	if not host.cards.is_empty():
		host.cards.values()[0].call_deferred("grab_focus")


static func _guide(host: Control, root: Control, chapter: int, guide: Dictionary, colors: Dictionary) -> void:
	var heading := Control.new()
	heading.name = "ChapterHeading"
	heading.position = Vector2(54, 36)
	heading.size = Vector2(472, 101)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(heading)
	var act := _label(heading, "Chapter", CHAPTER_LABELS[chapter], Rect2(0, 0, 472, 34), 24, colors.heading)
	act.add_theme_font_override("font", TYPOGRAPHY.NATIVE_COMPACT_FONT)
	var title := _label(heading, "Title", guide.title, Rect2(0, 35, 472, 61), 48, LIGHT_TEXT)
	for item in [act, title]:
		item.add_theme_color_override("font_outline_color", Color("2d3331"))
		item.add_theme_constant_override("outline_size", 2)

	var dialogue := _painted_panel(root, "GuideDialogue", Rect2(48, 570, 482, 110), colors.panel, 0.87)
	host.guide_name = _label(dialogue, "GuideName", guide.name, Rect2(24, 12, 434, 29), 24, colors.ink)
	host.guide_name.add_theme_font_override("font", TYPOGRAPHY.NATIVE_COMPACT_FONT)
	_rule(dialogue, Rect2(24, 43, 434, 1), colors.accent)
	host.dialogue_label = _label(dialogue, "Dialogue", guide.greeting, Rect2(24, 48, 434, 55), 16, colors.ink, true)


static func _card(host: Control, list: Panel, definition: Dictionary, index: int, colors: Dictionary) -> void:
	var card := Button.new()
	card.name = "Blessing_" + definition.id
	card.position = Vector2(26, 85 + index * 145)
	card.size = Vector2(628, 135)
	card.set_meta("pixel_ui", true)
	card.toggle_mode = true
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.accessibility_name = GameLocale.text(definition.name)
	card.accessibility_description = GameLocale.text(definition.description)
	var tint: Color = colors.row
	var highlight: Color = colors.accent
	var active: Color = colors.active
	card.add_theme_stylebox_override("normal", PAINT.frame(Color(tint, 0.39), Color(highlight, 0.27)))
	card.add_theme_stylebox_override("hover", PAINT.frame(Color(tint, 0.76), Color(highlight, 0.54)))
	card.add_theme_stylebox_override("pressed", PAINT.frame(Color(active, 0.93), highlight, 2))
	card.add_theme_stylebox_override("hover_pressed", PAINT.frame(active.lightened(0.05), highlight, 2))
	card.add_theme_stylebox_override("focus", PAINT.frame(Color.TRANSPARENT, Color(highlight, 0.76)))
	card.pressed.connect(host.select_blessing.bind(definition.id))
	list.add_child(card)
	host.cards[definition.id] = card

	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.position = Vector2(14, 23)
	portrait.size = Vector2(88, 88)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.texture = ICONS.for_definition(definition)
	portrait.material = preload("res://assets/shaders/expedition_icon.tres")
	card.add_child(portrait)

	_label(card, "Title", definition.name, Rect2(114, 9, 348, 38), 32, colors.ink)
	var lane := _label(card, "Plan", host.Service.LANE_NAMES[definition.category], Rect2(464, 12, 108, 32), 18, colors.accent)
	lane.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label(card, "Description", definition.description, Rect2(114, 51, 493, 77), 16, colors.ink, true)

	var mark := _panel(card, "SelectedMark", Rect2(587, 15, 24, 24), PAINT.frame(highlight, highlight.darkened(0.12)))
	mark.hide()
	mark.draw.connect(func():
		mark.draw_polyline(PackedVector2Array([Vector2(6, 12), Vector2(10, 16), Vector2(18, 7)]), LIGHT_TEXT, 2.0)
	)


static func _confirm_button(host: Control, list: Panel, colors: Dictionary) -> void:
	var button_size := Vector2(252, 55)
	var confirm := Button.new()
	host.confirm_button = confirm
	confirm.name = "ConfirmBlessing"
	confirm.text = "收下祝福"
	confirm.position = Vector2(395, 552)
	confirm.size = button_size
	confirm.clip_text = true
	confirm.set_meta("pixel_ui", true)
	confirm.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	PAINT.style_button(confirm, colors.button, colors.ink, colors.accent)
	confirm.pressed.connect(host._confirm)
	confirm.disabled = true
	list.add_child(confirm)
	FIT.bind(confirm, button_size, 24, 16)


static func _label(parent: Control, node_name: String, caption: String, bounds: Rect2, pixels: int, ink: Color, wrap := false) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = caption
	label.position = bounds.position
	label.size = bounds.size
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", PIXELS.font_at(pixels))
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", ink)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.add_theme_constant_override("line_spacing", 2)
	else:
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	FIT.bind(label, bounds.size, pixels, 16)
	return label


static func _panel(parent: Control, node_name: String, bounds: Rect2, surface: StyleBox) -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	panel.position = bounds.position
	panel.size = bounds.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", surface)
	parent.add_child(panel)
	return panel


static func _painted_panel(parent: Control, node_name: String, bounds: Rect2, tint: Color, opacity: float) -> Panel:
	var panel := _panel(parent, node_name, bounds, StyleBoxEmpty.new())
	PAINT.panel_art(panel, Rect2(Vector2.ZERO, bounds.size), tint, opacity)
	return panel


static func _rule(parent: Control, bounds: Rect2, ink: Color) -> void:
	var rule := ColorRect.new()
	rule.position = bounds.position
	rule.size = bounds.size
	rule.color = Color(ink, 0.22)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)
