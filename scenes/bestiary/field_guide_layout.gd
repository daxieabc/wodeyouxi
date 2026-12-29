extends RefCounted
## Field guide with a three-column index and a separate specimen page.
const S := preload("res://scenes/bestiary/field_guide_style.gd")
const COAST := preload("res://scenes/bestiary/pixel_coast.gd")
const LOC := preload("res://scenes/ui/localized_layout.gd")
const SPRIG := preload("res://assets/ui/bestiary/field_guide_sprig.png")
const ATTRIBUTE_ICONS := [
	preload("res://assets/ui/bestiary/stat_health.png"),
	preload("res://assets/ui/bestiary/stat_attack.png"),
	preload("res://assets/ui/bestiary/stat_attack_speed.png"),
]

static func picture(parent: Control, texture: Texture2D, at: Vector2, dimensions: Vector2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.position = at
	image.size = dimensions
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image

static func leaf(parent: Control, rect: Rect2, anchor: Control.LayoutPreset) -> TextureRect:
	var ornament := picture(parent, SPRIG, Vector2.ZERO, rect.size)
	ornament.set_anchors_preset(anchor)
	ornament.offset_left = rect.position.x
	ornament.offset_top = rect.position.y
	ornament.offset_right = rect.end.x
	ornament.offset_bottom = rect.end.y
	return ornament

static func build(v) -> void:
	var backdrop := COAST.new()
	backdrop.name = "PixelCoast"
	v.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	var title_paper: Panel = v._panel(v, Vector2(24, 13), Vector2(278, 64), S.PAPER)
	title_paper.add_theme_stylebox_override("panel", S.sheet())
	picture(v, S.icon("paw", S.CLAY, 4), Vector2(34, 23), Vector2(42, 42)).name = "MastheadPaw"
	var masthead: Label = v._label(v, "远征图鉴", Vector2(87, 21), Vector2(205, 48), 40, S.INK)
	masthead.name = "Masthead"
	masthead.add_theme_color_override("font_outline_color", S.INK)
	masthead.add_theme_constant_override("outline_size", 0)
	var tab_x := (1280.0 - 166.0 - 188.0 - 120.0 - 16.0) * 0.5
	for key: String in v.ENCYCLOPEDIA.SECTIONS:
		var section: Dictionary = v.ENCYCLOPEDIA.SECTIONS[key]
		var width := 188.0 if key == "enemies" else 166.0 if key == "animals" else 120.0
		var tab: Button = v._button(v, section.tab, section.title, Vector2(tab_x, 40), Vector2(width, 46), v.set_category.bind(key))
		var icon_color: Color = {"animals": S.SAGE, "enemies": S.SLATE, "equipment": S.OCHRE}[key]
		tab.icon = S.icon({"animals":"leaf", "enemies":"enemy", "equipment":"relic"}[key], icon_color)
		tab.add_theme_constant_override("h_separation", 8)
		tab.toggle_mode = true
		S.header_button(tab)
		v.category_buttons[key] = tab
		tab_x += width + 8
	v.animal_button = v.category_buttons.animals
	v.enemy_button = v.category_buttons.enemies
	var back: Button = v._button(v, "CloseButton", "返回", Vector2(1124, 28), Vector2(128, 46), v._close)
	back.icon = S.icon("back")
	S.header_button(back)
	var index_panel: Panel = v._panel(v, Vector2(24, 104), Vector2(438, 580), S.PAPER)
	index_panel.name = "IndexPanel"
	index_panel.add_theme_stylebox_override("panel", S.sheet(Vector2(8, 17)))
	leaf(index_panel, Rect2(-67, -45, 59, 35), Control.PRESET_BOTTOM_RIGHT)
	v.search_field = LineEdit.new()
	v.search_field.name = "SearchField"
	v.search_field.position = Vector2(42, 122)
	v.search_field.size = Vector2(400, 42)
	v.search_field.clear_button_enabled = true
	v.search_field.add_theme_font_size_override("font_size", 16)
	v.search_field.add_theme_color_override("font_color", S.INK)
	v.search_field.add_theme_color_override("font_placeholder_color", S.MUTED)
	v.search_field.add_theme_color_override("caret_color", S.ORANGE_EDGE)
	v.search_field.add_theme_color_override("clear_button_color", S.INK)
	v.search_field.add_theme_color_override("clear_button_color_pressed", S.ORANGE_EDGE)
	v.search_field.add_theme_color_override("selection_color", S.ORANGE)
	v.search_field.add_theme_stylebox_override("normal", S.face(S.CARD, S.EDGE))
	v.search_field.add_theme_stylebox_override("focus", S.face(S.CARD, S.SLATE))
	v.search_field.text_changed.connect(v.set_search)
	v.add_child(v.search_field)
	v.count_label = v._label(v, "", Vector2(44, 174), Vector2(396, 22), 16, S.MUTED)
	v.evolution_progress = v._label(v, "", Vector2(44, 650), Vector2(300, 22), 16, S.OCHRE)
	v.evolution_progress.name = "EvolutionProgress"
	v.cost_picker = OptionButton.new()
	v.cost_picker.name = "CostFilter"
	v.cost_picker.add_theme_font_size_override("font_size", 16)
	v.cost_picker.item_selected.connect(v.set_cost_filter)
	S.button(v.cost_picker)
	v.cost_picker.add_theme_stylebox_override("normal", S.face(S.SAGE_PAPER, S.EDGE))
	v.add_child(v.cost_picker)
	v.scope_picker = OptionButton.new()
	v.scope_picker.name = "RelicScopeFilter"
	v.scope_picker.add_theme_font_size_override("font_size", 16)
	for caption in ["全部装备", "单体效果", "全队效果"]: v.scope_picker.add_item(caption)
	v.scope_picker.item_selected.connect(v.set_scope_filter)
	S.button(v.scope_picker)
	v.scope_picker.add_theme_stylebox_override("normal", S.face(S.SAGE_PAPER, S.EDGE))
	v.add_child(v.scope_picker)
	v._update_category_controls()
	v.list_scroll = ScrollContainer.new()
	v.list_scroll.name = "EntryScroll"
	v.list_scroll.position = Vector2(42, 246)
	v.list_scroll.size = Vector2(400, 384)
	v.list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	S.scrollbar(v.list_scroll)
	v.add_child(v.list_scroll)
	v.grid = GridContainer.new()
	v.grid.columns = 3
	v.grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.grid.add_theme_constant_override("h_separation", 8)
	v.grid.add_theme_constant_override("v_separation", 8)
	v.list_scroll.add_child(v.grid)
	build_details(v)
	v.resized.connect(reflow.bind(v))
	reflow(v)

static func fit_rect(control: Control, rect: Rect2) -> void:
	# Text fitting must use the new bounds too; otherwise its deferred pass
	# restores the original fixed width after a viewport/category change.
	var fitting := control.get_node_or_null("LocalizedLayout")
	if fitting:
		fitting.bounds = rect.size
		control.set_meta("localized_text_bounds", rect.size)
	control.position = rect.position
	control.size = rect.size

static func reflow(v) -> void:
	if not is_instance_valid(v.list_scroll) or not v.has_node("DetailPanel"):
		return
	var viewport_size: Vector2 = v.size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var margin := 24.0
	var gap := 18.0
	var top := 104.0
	var panel_height := maxf(580.0, viewport_size.y - top - margin)
	var available_width := viewport_size.x - margin * 2.0 - gap
	var index_width := floorf(available_width * 0.36)
	var detail_x := margin + index_width + gap
	fit_rect(v.get_node("IndexPanel"), Rect2(margin, top, index_width, panel_height))
	fit_rect(v.get_node("DetailPanel"), Rect2(detail_x, top, viewport_size.x - margin - detail_x, panel_height))
	var inner_x := margin + 18.0
	var inner_width := index_width - 36.0
	fit_rect(v.search_field, Rect2(inner_x, 122, inner_width, 42))
	fit_rect(v.count_label, Rect2(inner_x, 174, inner_width, 22))
	var equipment: bool = v.category == "equipment"
	var filter_width := floorf((inner_width - 8.0) * 0.5) if equipment else inner_width
	fit_rect(v.cost_picker, Rect2(inner_x, 204, filter_width, 30))
	fit_rect(v.scope_picker, Rect2(inner_x + filter_width + 8.0, 204, filter_width, 30))
	var panel_bottom := top + panel_height
	fit_rect(v.evolution_progress, Rect2(inner_x, panel_bottom - 35, inner_width - 56, 24))
	fit_rect(v.list_scroll, Rect2(inner_x, 246, inner_width, panel_bottom - 246.0 - 44.0))
	# More width shows more entries instead of stretching three small portraits.
	v.grid.columns = maxi(3, floori((inner_width - 12.0 + 8.0) / 132.0))
	var tab_x := (viewport_size.x - 490.0) * 0.5
	for key: String in v.ENCYCLOPEDIA.SECTIONS:
		var width := 188.0 if key == "enemies" else 166.0 if key == "animals" else 120.0
		fit_rect(v.category_buttons[key], Rect2(tab_x, 40, width, 46))
		tab_x += width + 8.0
	fit_rect(v.get_node("CloseButton"), Rect2(viewport_size.x - 156.0, 28, 128, 46))

static func build_details(v) -> void:
	var panel: Panel = v._panel(v, Vector2(480, 104), Vector2(776, 580), S.PAPER)
	panel.name = "DetailPanel"
	panel.add_theme_stylebox_override("panel", S.sheet(Vector2(8, 17)))
	var empty := VBoxContainer.new()
	empty.name = "EmptyPage"
	panel.add_child(empty)
	empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	empty.alignment = BoxContainer.ALIGNMENT_CENTER
	empty.add_theme_constant_override("separation", 14)
	v.empty_label = v._label(empty, "没有找到符合条件的条目", Vector2.ZERO, Vector2(480, 42), 16, S.MUTED)
	v.empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.empty_label.custom_minimum_size.y = 42
	var clear_caption := "清除筛选" if GameLocale.get_language() == "zh_CN" else "清空"
	var reset: Button = v._button(empty, "ClearFilters", clear_caption, Vector2.ZERO, Vector2(212, 44), v.clear_filters)
	reset.custom_minimum_size = Vector2(212, 44)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var header_leaf := leaf(panel, Rect2(-411, 0, 115, 40), Control.PRESET_TOP_RIGHT)
	header_leaf.self_modulate.a = 0.63
	var margins := MarginContainer.new()
	margins.name = "Details"
	panel.add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]: margins.add_theme_constant_override("margin_" + side, 18)
	for side in ["top", "bottom"]: margins.add_theme_constant_override("margin_" + side, 14)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margins.add_child(column)
	var heading := HBoxContainer.new()
	heading.custom_minimum_size.y = 40
	heading.add_theme_constant_override("separation", 8)
	column.add_child(heading)
	var badge := TextureRect.new()
	badge.texture = S.icon("paw", S.CLAY, 3)
	badge.custom_minimum_size = Vector2(40, 40)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(badge)
	v.detail_title = v._flow_label(heading, "", 30, S.INK)
	v.detail_title.name = "DetailTitle"
	v.detail_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.detail_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.detail_title.add_theme_color_override("font_outline_color", S.INK)
	v.detail_title.add_theme_constant_override("outline_size", 0)
	for index in 3:
		var button: Button = v._button(heading, "Tier%d" % (index + 1), "%d星" % (index + 1), Vector2.ZERO, Vector2.ZERO, v.set_tier.bind(index + 1))
		button.custom_minimum_size = Vector2(68, 36)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.toggle_mode = true
		v.tier_buttons.append(button)
	v.tags_label = v._flow_label(column, "", 16, S.MUTED)
	v.tags_label.custom_minimum_size.y = 32
	var stage: Panel = v._panel(column, Vector2.ZERO, Vector2.ZERO, S.PAPER)
	stage.name = "SpecimenStage"
	stage.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	stage.custom_minimum_size.y = 208
	stage.clip_contents = true
	v.unit_preview_row = HBoxContainer.new()
	v.unit_preview_row.add_theme_constant_override("separation", 8)
	stage.add_child(v.unit_preview_row)
	v.unit_preview_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for index in 3:
		var slot := Panel.new()
		slot.add_theme_stylebox_override("panel", S.face(S.MINT if index == 1 else S.CARD, S.EDGE))
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.size_flags_stretch_ratio = 2.2 if index == 1 else 1.0
		v.unit_preview_row.add_child(slot)
		if index == 1:
			var scenery := COAST.new()
			scenery.specimen = true
			slot.add_child(scenery)
			scenery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			scenery.offset_left = 6
			scenery.offset_right = -6
			scenery.offset_top = 6
			scenery.offset_bottom = -30
		var sprite = v.PREVIEW_SPRITE.new()
		sprite.set_meta("hero_preview", index == 1)
		slot.add_child(sprite)
		slot.resized.connect(v._center_preview.bind(sprite, slot))
		v.previews.append(sprite)
		var caption: Label = v._label(slot, ["正面", "右侧", "背面"][index], Vector2.ZERO, Vector2.ZERO, 14, S.INK)
		caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		caption.offset_top = -26
		caption.offset_bottom = -4
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.direction_labels.append(caption)
		if index == 1:
			for step in [-1, 1]:
				var turn: Button = v._button(slot, "TurnLeft" if step < 0 else "TurnRight", "<" if step < 0 else ">", Vector2.ZERO, Vector2.ZERO, v.rotate_preview.bind(step))
				turn.add_theme_font_size_override("font_size", 16)
				# A 28px navigation strip must not inherit the 38px tab minimum.
				for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
					var face := turn.get_theme_stylebox(state).duplicate() as StyleBox
					face.content_margin_top = 2
					face.content_margin_bottom = 2
					turn.add_theme_stylebox_override(state, face)
				turn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT if step < 0 else Control.PRESET_BOTTOM_RIGHT)
				turn.offset_left = 8 if step < 0 else -42
				turn.offset_right = 42 if step < 0 else -8
				turn.offset_top = -30
				turn.offset_bottom = -2
				turn.tooltip_text = "向左转" if step < 0 else "向右转"
				v.rotation_buttons.append(turn)
	# Preserve preview array contracts (front, rotating, rear), but showcase the hero first.
	v.unit_preview_row.move_child(v.previews[1].get_parent(), 0)
	v.unknown_detail = v._panel(stage, Vector2.ZERO, Vector2.ZERO, Color(S.MINT, 1.0))
	v.unknown_detail.name = "UnknownEnemyPreview"
	v.unknown_detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var question: Label = v._label(v.unknown_detail, "?", Vector2.ZERO, Vector2.ZERO, 60, S.MUTED)
	question.name = "UnknownMark"
	question.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var locked_portrait := preload("res://scenes/bestiary/unknown_portrait.gd").new()
	locked_portrait.name = "LockedAnimalPortrait"
	v.unknown_detail.add_child(locked_portrait)
	locked_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	locked_portrait.hide()
	v.unknown_detail.hide()
	v.equipment_preview = TextureRect.new()
	v.equipment_preview.name = "EquipmentPreview"
	v.equipment_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	v.equipment_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	v.equipment_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	v.equipment_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(v.equipment_preview)
	v.equipment_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.equipment_preview.offset_top = 16
	v.equipment_preview.offset_bottom = -16
	v.equipment_preview.hide()
	v.motion_controls = HBoxContainer.new()
	v.motion_controls.name = "MotionControls"
	v.motion_controls.add_theme_constant_override("separation", 8)
	column.add_child(v.motion_controls)
	for action: String in ["idle", "walk", "attack"]:
		var caption: String = {"idle": "待机", "walk": "移动", "attack": "攻击"}[action]
		var button: Button = v._button(v.motion_controls, "Preview" + action.capitalize(), caption, Vector2.ZERO, Vector2.ZERO, v.set_preview_action.bind(StringName(action)))
		button.custom_minimum_size = Vector2(96, 38)
		button.toggle_mode = true
		v.action_buttons[StringName(action)] = button
	for branch in 2:
		var option: Button = v._button(v.motion_controls, "Evolution%d" % branch, "", Vector2.ZERO, Vector2.ZERO, v.preview_evolution.bind(branch))
		option.custom_minimum_size = Vector2(144, 38)
		option.toggle_mode = true
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.clip_text = true
		option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		option.add_theme_font_size_override("font_size", 16)
		option.add_theme_constant_override("h_separation", 5)
		option.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		option.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		v.evolution_buttons.append(option)
	build_attributes(v, column)
	v.detail_scroll = ScrollContainer.new()
	v.detail_scroll.name = "DetailScroll"
	v.detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.detail_scroll.follow_focus = true
	S.scrollbar(v.detail_scroll)
	var ability_panel := PanelContainer.new()
	ability_panel.name = "AbilityPanel"
	ability_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ability_box := S.face(S.CARD, S.EDGE).duplicate() as StyleBoxFlat
	ability_box.content_margin_left = 12
	ability_box.content_margin_right = 12
	ability_box.content_margin_top = 8
	ability_box.content_margin_bottom = 8
	ability_panel.add_theme_stylebox_override("panel", ability_box)
	column.add_child(ability_panel)
	ability_panel.add_child(v.detail_scroll)
	var content := VBoxContainer.new()
	content.name = "DetailContent"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	v.detail_scroll.add_child(content)
	v.art_note = v._flow_label(content, "", 16, S.MUTED)
	v.art_note.minimum_size_changed.connect(func(): v.art_note.visible = not v.art_note.text.is_empty())
	v.stats_label = v._flow_label(content, "", 16, S.INK)
	v.stats_label.name = "Attributes"
	v.stats_label.add_theme_constant_override("line_spacing", 6)
	v.detail_text = RichTextLabel.new()
	v.detail_text.name = "Details"
	v.detail_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.detail_text.bbcode_enabled = true
	v.detail_text.fit_content = true
	v.detail_text.scroll_active = false
	v.detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.detail_text.add_theme_color_override("default_color", S.INK)
	for face in ["normal", "bold", "italics", "bold_italics", "mono"]:
		var font_size := 20 if face == "bold" else 16
		v.detail_text.add_theme_font_override(face + "_font", S.font_at(font_size))
		v.detail_text.add_theme_font_size_override(face + "_font_size", font_size)
	v.detail_text.add_theme_constant_override("line_separation", 6)
	v.detail_text.add_theme_constant_override("paragraph_separation", 6)
	content.add_child(v.detail_text)

static func build_attributes(v, column: VBoxContainer) -> void:
	v.attribute_grid = GridContainer.new()
	v.attribute_grid.name = "AttributeGrid"
	v.attribute_grid.columns = 1
	v.attribute_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.attribute_grid.add_theme_constant_override("v_separation", 6)
	column.add_child(v.attribute_grid)
	var primary := HBoxContainer.new()
	primary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	primary.add_theme_constant_override("separation", 8)
	v.attribute_grid.add_child(primary)
	var secondary := HBoxContainer.new()
	secondary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	secondary.add_theme_constant_override("separation", 8)
	v.attribute_grid.add_child(secondary)
	var names := ["生命", "攻击", "攻速", "护甲", "魔抗", "射程", "法强", "法力"]
	var card_style := S.attribute_card()
	for index in 8:
		var major := index < 3
		var cell := PanelContainer.new()
		cell.custom_minimum_size.x = 228 if major else 140
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel", card_style)
		(primary if major else secondary).add_child(cell)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8 if major else 4)
		cell.add_child(line)
		if major:
			var icon := TextureRect.new()
			icon.texture = ATTRIBUTE_ICONS[index]
			icon.custom_minimum_size = Vector2(36, 36)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_child(icon)
		var labels := VBoxContainer.new()
		labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		labels.add_theme_constant_override("separation", 0 if major else 4)
		line.add_child(labels)
		var key: Label = v._flow_label(labels, names[index], 16, S.MUTED)
		key.autowrap_mode = TextServer.AUTOWRAP_OFF
		key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		LOC.bind(key, Vector2(158 if major else 120, 20), 16)
		var value: Label = v._flow_label(labels, "—", 30 if major else 20, S.INK)
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		value.mouse_filter = Control.MOUSE_FILTER_PASS
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if major else HORIZONTAL_ALIGNMENT_CENTER
		if not major: key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		LOC.bind(value, Vector2(158 if major else 120, 32 if major else 22), 30 if major else 20)
		v.attribute_values.append(value)
