extends RefCounted
## The camp activities keep their controls over the ground across all three acts.

const HOME := preload("res://scenes/expedition_room/camp_home_layout.gd")
const TYPOGRAPHY := preload("res://scenes/ui/pixel_typography.gd")
const RESPONSIVE := preload("res://scenes/expedition_room/service_responsive_layout.gd")
const PAINT := preload("res://scenes/ui/waypoint_art.gd")
const PORTRAIT := preload("res://scenes/expedition_room/camp_animal_portrait.gd")
const FORMATION_SELECTOR := preload("res://scenes/expedition_room/camp_formation_selector.gd")
const TRAINING := preload("res://custom_nodes/camp_training_rules.gd")
const CANVAS := Vector2(1280, 720)
const FORMATION := Rect2(54, 351, 494, 286)
const PALETTES := [
	{
		"ground": Color("27312c"), "wash": Color("4d594e"), "wallet": Color("4d6057"),
		"ink": Color("f7efda"), "muted": Color("dcdac8"), "edge": Color("a5ae9570"),
		"cell": Color("a1ac95"), "selected": Color("879372"), "accent": Color("f0d4a4"),
		"gold": Color("dcbd86"), "empty": Color("889489"),
		"button": Color(0.99, 1.06, 1.02), "button_ink": Color("283932"),
	},
	{
		"ground": Color("362d28"), "wash": Color("634f42"), "wallet": Color("625144"),
		"ink": Color("fff0dc"), "muted": Color("ead7bb"), "edge": Color("d0b09573"),
		"cell": Color("bba688"), "selected": Color("a68562"), "accent": Color("f3cd99"),
		"gold": Color("dfb67b"), "empty": Color("9a8470"),
		"button": Color(1.10, 0.99, 0.84), "button_ink": Color("433226"),
	},
	{
		"ground": Color("293444"), "wash": Color("505b71"), "wallet": Color("485365"),
		"ink": Color("f4eef0"), "muted": Color("d9dde7"), "edge": Color("9caac879"),
		"cell": Color("a1abc0"), "selected": Color("6e829c"), "accent": Color("ead1ad"),
		"gold": Color("d7ba90"), "empty": Color("7d8596"),
		"button": Color(0.87, 0.98, 1.15), "button_ink": Color("283646"),
	},
]

var palette: Dictionary
var _chapter: int
var _body: FontVariation


func _init(chapter: int) -> void:
	_chapter = chapter
	palette = PALETTES[chapter]
	_body = FontVariation.new()
	_body.base_font = preload(TYPOGRAPHY.PROPORTIONAL_FONT_PATH)


func build_header(camp: Control, header: Control) -> void:
	var chapter := _text(camp, header, "Chapter", HOME.CHAPTERS[_chapter], Rect2(52, 32, 440, 38), 24, palette.ink)
	camp._title = camp._label(header, "CampTitle", "", Rect2(50, 70, 530, 65), 48, palette.ink)
	for label: Label in [chapter, camp._title]:
		label.add_theme_color_override("font_outline_color", palette.ground)
		label.add_theme_constant_override("outline_size", 2)
	camp.gold_label = HOME.build_wallet(header, _body, palette)


func build_rest(camp: Control) -> void:
	var page := _stage(camp.rest_panel, 236, 0.69)
	_painted_panel(page, "RestSummary", Rect2(42, 530, 930, 119), 0.76)
	_rule(page, Rect2(502, 553, 1, 79), palette.edge)
	camp._heal_label = _text(camp, page, "HealingAmount", "", Rect2(60, 541, 420, 62), 30, palette.ink)
	_text(camp, page, "RestHint", "每处营地只能行动一次", Rect2(62, 607, 420, 34), 20, palette.muted)
	camp._morale_preview = _text(camp, page, "MoralePreview", "", Rect2(547, 553, 405, 65), 30, palette.accent)
	camp._morale_preview.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	camp.rest_button = camp._button(page, "RestButton", "休息", Rect2(1007, 558, 218, 57), camp._rest)
	style_principal_button(camp.rest_button)


func build_training(camp: Control) -> void:
	var page := _stage(camp.training_panel, 423, 0.78)
	_painted_panel(page, "FormationWash", Rect2(38, 340, 530, 301), 0.88)
	var formation := FORMATION_SELECTOR.new()
	formation.name = "FormationSelector"
	formation.palette = palette
	formation.position = FORMATION.position
	formation.size = FORMATION.size
	formation.selected.connect(camp._select_entry)
	page.add_child(formation)
	camp.formation_selector = formation
	var board := _painted_panel(page, "TrainingBoard", Rect2(575, 343, 342, 300), 0.90)
	camp.animal_portrait = PORTRAIT.new()
	camp.animal_portrait.name = "TrainingAnimal"
	camp.animal_portrait.position = Vector2(15, 12)
	camp.animal_portrait.size = Vector2(47, 47)
	board.add_child(camp.animal_portrait)
	camp.selected_name = _text(camp, board, "SelectedName", "", Rect2(71, 12, 177, 32), 24, palette.ink)
	camp._target_label = _text(camp, board, "TargetSummary", "", Rect2(71, 45, 249, 25), 16, palette.muted)
	camp._animal_caption = _text(camp, board, "AnimalCaption", "", Rect2(248, 18, 78, 21), 16, palette.accent, true)
	var attribute_label := _text(camp, board, "AttributeBasis", "常驻属性", Rect2(16, 78, 122, 23), 16, palette.muted)
	attribute_label.mouse_filter = Control.MOUSE_FILTER_PASS
	attribute_label.tooltip_text = camp.ATTRIBUTE_BASIS_TOOLTIP
	_text(camp, board, "BeforeHeading", "当前", Rect2(139, 78, 61, 23), 16, palette.muted, true)
	_text(camp, board, "AfterHeading", "训练后", Rect2(201, 78, 61, 23), 16, palette.muted, true)
	_text(camp, board, "DeltaHeading", "提升", Rect2(263, 78, 61, 23), 16, palette.muted, true)
	var y := 103
	for key: String in camp.ATTRIBUTE_LABELS:
		var highlight := _rule(board, Rect2(12, y, 318, 23), Color(palette.cell, 0.28))
		highlight.hide()
		_rule(board, Rect2(16, y + 23, 308, 1), Color(palette.edge, 0.25))
		_text(camp, board, "StatName_" + key, camp.ATTRIBUTE_LABELS[key], Rect2(16, y, 122, 23), 20, palette.ink)
		var before := _number(camp, board, "Before_" + key, Rect2(139, y, 61, 23), palette.ink)
		var after := _number(camp, board, "After_" + key, Rect2(201, y, 61, 23), palette.ink)
		var delta := _number(camp, board, "Delta_" + key, Rect2(263, y, 61, 23), palette.accent)
		camp.stat_rows[key] = {"before": before, "after": after, "delta": delta, "highlight": highlight}
		y += 24
	camp._target_hint = _text(camp, board, "TargetHint", "", Rect2(16, 251, 308, 42), 16, palette.muted)
	camp._target_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var choices := _painted_panel(page, "TrainingOptions", Rect2(932, 334, 312, 301), 0.90)
	for index in TRAINING.KINDS.size():
		var kind: String = TRAINING.KINDS[index]
		var definition: Dictionary = TRAINING.DEFINITIONS[kind]
		var button: Button = camp._button(choices, kind.capitalize() + "Training", "", Rect2(14, 23 + index * 43, 279, 38), camp._select_kind.bind(kind))
		button.set_meta("custom_hover_motion", true)
		button.toggle_mode = true
		button.accessibility_name = definition.title
		camp._label(button, "TrainingName", definition.title, Rect2(9, 0, 97, 38), 16, palette.ink)
		camp._label(button, "TrainingGain", "", Rect2(103, 0, 168, 38), 16, palette.muted)
		camp.training_buttons[kind] = button
		choice_style(button, false)
	camp.confirm_button = camp._button(page, "ConfirmTraining", "确认训练", Rect2(1007, 637, 218, 49), camp._confirm_training)
	style_principal_button(camp.confirm_button)


static func fit(camp: Control) -> void:
	var offset := Vector2(floorf((camp.size.x - CANVAS.x) / 2.0), camp.size.y - CANVAS.y)
	var training: bool = camp.current_view == "training"
	var back := Rect2(52, 650, 216, 49) if training else Rect2(1008, 640, 216, 49)
	var status := Rect2(286, 650, 678, 49) if training else Rect2(52, 652, 898, 49)
	RESPONSIVE.place(camp.back_button, Rect2(back.position + offset, back.size))
	RESPONSIVE.place(camp._status_panel, Rect2(status.position + offset, status.size))
	RESPONSIVE.place(camp.status_label, Rect2(14, 4, status.size.x - 28, status.size.y - 8))


func style_principal_button(button: Button) -> void:
	PAINT.style_button(button, palette.button, palette.button_ink, palette.accent)


func choice_style(button: Button, selected: bool) -> void:
	var face := PAINT.frame(Color(palette.selected, 0.72) if selected else Color(palette.cell, 0.18), palette.accent if selected else palette.edge)
	button.add_theme_stylebox_override("normal", face)
	button.add_theme_stylebox_override("pressed", face)
	var hover := PAINT.frame(Color(palette.selected, 0.60), palette.accent)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("hover_pressed", hover)
	button.add_theme_stylebox_override("focus", PAINT.frame(Color.TRANSPARENT, palette.accent, 2))
	button.add_theme_stylebox_override("disabled", PAINT.frame(Color(palette.cell, 0.13), Color(palette.edge, 0.22)))


func _stage(parent: Control, shade_height: int, opacity: float) -> Control:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(palette.ground, 0.0), palette.ground])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 4
	texture.height = shade_height
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	shade.name = "GroundShade"
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.texture = texture
	shade.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shade.self_modulate.a = opacity
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	shade.offset_top = -shade_height

	var page := Control.new()
	page.name = "ActivityStage"
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(page)
	page.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	page.offset_left = -CANVAS.x / 2.0
	page.offset_top = -CANVAS.y
	page.offset_right = CANVAS.x / 2.0
	page.offset_bottom = 0
	return page


func _painted_panel(parent: Control, node_name: String, bounds: Rect2, opacity: float) -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	panel.position = bounds.position
	panel.size = bounds.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	parent.add_child(panel)
	PAINT.panel_art(panel, Rect2(Vector2.ZERO, bounds.size), palette.wash, opacity)
	return panel


func _text(camp: Control, parent: Control, node_name: String, source: String, bounds: Rect2, pixels: int, color: Color, centered := false) -> Label:
	var label: Label = camp._label(parent, node_name, source, bounds, pixels, color, centered)
	if pixels == 20 or pixels == 30:
		label.add_theme_font_override("font", _body)
	elif pixels == 24:
		label.add_theme_font_override("font", TYPOGRAPHY.NATIVE_COMPACT_FONT)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label


func _number(camp: Control, parent: Control, node_name: String, bounds: Rect2, color: Color) -> Label:
	var label := _text(camp, parent, node_name, "—", bounds, 20, color, true)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return label


static func _rule(parent: Control, bounds: Rect2, tint: Color) -> ColorRect:
	var rule := ColorRect.new()
	rule.position = bounds.position
	rule.size = bounds.size
	rule.color = tint
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)
	return rule
