extends RefCounted
## One pool with five price bands and a matching companion list.
const STYLE = preload("res://scenes/roster_selector/roster_style.gd")
const RULES = preload("res://scenes/roster_selector/roster_rules.gd")
const PROGRESSION = preload("res://custom_nodes/hero_progression.gd")

static func panel(parent: Control, node_name: String, at: Vector2, dimensions: Vector2,
		fill := STYLE.PAPER, edge := STYLE.EDGE) -> Panel:
	var node := Panel.new()
	node.name = node_name
	node.position = at
	node.size = dimensions
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", STYLE.surface(fill, edge))
	parent.add_child(node)
	return node

static func portrait(parent: Control, id: String, at: Vector2, dimensions: Vector2) -> TextureRect:
	var node := TextureRect.new()
	node.name = "Portrait"
	node.position = at
	node.size = dimensions
	node.texture = UnitStats.PORTRAITS.get_preview(id, false)
	node.material = preload("res://assets/shaders/expedition_icon.tres")
	if not node.texture: node.texture = UnitStats.get_template(id).get_portrait(1)
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

static func _bar(parent: Control, bounds: Rect2, tint: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.position = bounds.position
	rect.size = bounds.size
	rect.color = tint
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect

static func build(view: Control) -> void:
	view.add_child(preload("res://scenes/roster_selector/roster_backdrop.gd").new())
	var title := STYLE.CAMP.panel(view, "TitlePaper", Rect2(20, 12, 1240, 78), "note")
	_bar(title, Rect2(316, 11, 2, 52), Color(STYLE.EDGE, 0.65))
	_bar(title, Rect2(928, 11, 2, 52), Color(STYLE.EDGE, 0.65))
	view._label("组建招募池", Vector2(56, 19), Vector2(264, 38), 32, STYLE.INK).name = "RosterTitle"
	view._label("", Vector2(56, 51), Vector2(118, 26), 16, STYLE.MUTED).name = "RosterGuide"
	var meter := _bar(title, Rect2(161, 47, 139, 11), STYLE.EDGE)
	meter.name = "Meter"
	_bar(meter, Rect2(2, 2, 135, 7), STYLE.MOSS).name = "Fill"
	_build_link(view)
	view.hero_label = view._label("", Vector2(956, 20), Vector2(244, 28), 16, STYLE.INK)
	view.hero_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.unlock_label = view._label("", Vector2(956, 49), Vector2(244, 26), 16, STYLE.MUTED)
	view.unlock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_pool(view)
	_build_candidates(view)
	panel(view, "FooterGuide", Vector2(20, 614), Vector2(1240, 34))
	view.status_label = view._label("", Vector2(32, 617), Vector2(1216, 26), 16)
	view.status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_link_guide(view)
	var tool_size := Vector2(122, 48)
	view._button("BackButton", "返回选人", Vector2(20, 656), tool_size, view._back)
	view._button("BestiaryButton", "棋子图鉴", Vector2(150, 656), tool_size, view._open_bestiary)
	view._button("SavePresetButton", "保存预设", Vector2(280, 656), tool_size, view._save_preset)
	view._button("LoadPresetButton", "载入预设", Vector2(410, 656), tool_size, view._load_preset)
	view._button("DefaultButton", "推荐名单", Vector2(550, 656), tool_size, view._restore_default)
	view._button("GeneralPoolButton", "通用名单", Vector2(680, 656), tool_size, view._choose_starter.bind(false))
	view._button("LeaderPoolButton", "领队名单", Vector2(810, 656), tool_size, view._choose_starter.bind(true))
	view.start_button = view._button("StartButton", "开始远征", Vector2(946, 654), Vector2(314, 52), view._start_run)
	view.start_button.add_theme_font_override("font", STYLE.font_at(32))
	STYLE.button(view.start_button, true)
	view.start_button.add_theme_font_size_override("font_size", 32)
	view.start_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

static func _build_pool(view: Control) -> void:
	var pool := panel(view, "CostColumns", Vector2(20, 98), Vector2(816, 510), STYLE.DRAWER, STYLE.SHEET_EDGE)
	var heading: Label = view._child_label(pool, "", Vector2(20, 8), Vector2(588, 30), 16, STYLE.INK)
	heading.name = "Heading"
	heading.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var action: Label = view._child_label(pool, "点击移出", Vector2(616, 8), Vector2(178, 30), 16, STYLE.MOSS)
	action.name = "Action"
	action.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var cancel := Button.new()
	cancel.name = "CancelSwap"
	cancel.position = Vector2(630, 5)
	cancel.size = Vector2(174, 36)
	cancel.text = "取消替换"
	cancel.pressed.connect(view._cancel_swap)
	STYLE.button(cancel, true)
	pool.add_child(cancel)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 4)
	pool.add_child(rows)
	rows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rows.offset_left = 9
	rows.offset_top = 44
	rows.offset_right = -9
	rows.offset_bottom = -13
	for index in RULES.QUOTAS.size():
		var row := Panel.new()
		row.name = "Cost%d" % (index + 1)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rows.add_child(row)
		var tab := Button.new()
		tab.name = "CostHeader"
		tab.pressed.connect(view._select_cost.bind(index + 1))
		row.add_child(tab)
		tab.anchor_bottom = 1
		tab.offset_top = 4
		tab.offset_bottom = -4
		tab.offset_left = 4
		tab.offset_right = 118
		var paw := TextureRect.new()
		paw.name = "Paw"
		paw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		paw.position = Vector2(12, 0)
		tab.add_child(paw)
		paw.anchor_top = .5
		paw.anchor_bottom = .5
		paw.offset_top = -26
		paw.offset_bottom = -4
		var tier: Label = view._child_label(tab, "", Vector2(38, 0), Vector2(61, 26), 16, STYLE.INK)
		tier.name = "Tier"
		tier.anchor_top = .5
		tier.anchor_bottom = .5
		tier.offset_top = -28
		tier.offset_bottom = -2
		var progress: Label = view._child_label(tab, "", Vector2(5, 0), Vector2(98, 26), 16, STYLE.MUTED)
		progress.name = "Progress"
		progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		progress.anchor_top = .5
		progress.anchor_bottom = .5
		progress.offset_top = 0
		progress.offset_bottom = 26
		var arrow := TextureRect.new()
		arrow.name = "Arrow"
		arrow.texture = STYLE.icon("down", 1, STYLE.LIGHT)
		arrow.rotation = -PI / 2
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.add_child(arrow)
		arrow.anchor_top = .5
		arrow.anchor_bottom = .5
		arrow.position.x = 95
		arrow.offset_top = 5
		arrow.offset_bottom = 16
		view.tabs.append(tab)
		var cards := HBoxContainer.new()
		cards.name = "SelectedCards"
		cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cards.add_theme_constant_override("separation", 5)
		row.add_child(cards)
		cards.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cards.offset_left = 124
		cards.offset_top = 4
		cards.offset_right = -5
		cards.offset_bottom = -4
		view.column_lists.append(cards)

static func _build_candidates(view: Control) -> void:
	var drawer := panel(view, "CompanionDrawer", Vector2(848, 98), Vector2(412, 510), STYLE.DRAWER, STYLE.SHEET_EDGE)
	view._child_label(drawer, "", Vector2(16, 8), Vector2(208, 30), 16, STYLE.INK).name = "Candidates"
	var action: Label = view._child_label(drawer, "", Vector2(225, 8), Vector2(170, 30), 16, STYLE.MOSS)
	action.name = "Action"
	action.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var roster_scroll := ScrollContainer.new()
	roster_scroll.follow_focus = true
	roster_scroll.name = "CandidateScroll"
	roster_scroll.position = Vector2(12, 44)
	roster_scroll.size = Vector2(388, 276)
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	STYLE.scrollbar(roster_scroll)
	drawer.add_child(roster_scroll)
	roster_scroll.anchor_bottom = 1
	roster_scroll.offset_bottom = -190
	view.grid = Control.new()
	view.grid.name = "AnimalGrid"
	roster_scroll.add_child(view.grid)
	var preview := Button.new()
	preview.name = "SynergyButton"
	preview.text = "族群预览"
	preview.pressed.connect(view._show_synergies)
	STYLE.button(preview)
	drawer.add_child(preview)
	preview.anchor_top = 1
	preview.anchor_bottom = 1
	preview.offset_top = -181
	preview.offset_bottom = -143
	preview.offset_left = 12
	preview.offset_right = 400
	var summary_scroll := ScrollContainer.new()
	summary_scroll.name = "SynergyScroll"
	summary_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	summary_scroll.follow_focus = true
	STYLE.scrollbar(summary_scroll)
	drawer.add_child(summary_scroll)
	summary_scroll.anchor_top = 1
	summary_scroll.anchor_bottom = 1
	summary_scroll.offset_top = -137
	summary_scroll.offset_bottom = -13
	summary_scroll.offset_left = 12
	summary_scroll.offset_right = 400
	view.overview = GridContainer.new()
	view.overview.columns = 2
	view.overview.add_theme_constant_override("h_separation", 6)
	view.overview.add_theme_constant_override("v_separation", 4)
	summary_scroll.add_child(view.overview)

static func refresh_headers(view: Control, counts: Array, total: int) -> void:
	var remaining := total - int(view.selected_ids.size())
	var swapping: bool = not view.swap_id.is_empty()
	view.get_node("RosterGuide").text = GameLocale.text("已选") + " %d / %d" % [view.selected_ids.size(), total]
	view.get_node("TitlePaper/Meter/Fill").size.x = roundf(135.0 * view.selected_ids.size() / total)
	var pool := view.get_node("CostColumns")
	pool.get_node("CancelSwap").visible = swapping
	pool.get_node("Action").visible = not swapping
	var heading: String = GameLocale.text("招募池")
	if swapping:
		heading = GameLocale.text("选择左侧一位%d费伙伴，与%s交换。") % [view.current_cost, GameLocale.text(UnitStats.get_template(view.swap_id).name)]
	elif remaining > 0:
		heading += "   ·   " + GameLocale.format("还差%d张", remaining)
	else:
		heading += "   ·   " + GameLocale.text("每张卡会在远征商店中加入9只同名伙伴。")
	pool.get_node("Heading").text = heading
	for index in view.tabs.size():
		var tab: Button = view.tabs[index]
		var selected: bool = view.current_cost == index + 1
		var shortfall: int = RULES.QUOTAS[index] - counts[index]
		tab.get_node("Tier").text = GameLocale.format("%d费", index + 1)
		var progress: Label = tab.get_node("Progress")
		progress.text = "%d / %d" % [counts[index], RULES.QUOTAS[index]]
		progress.add_theme_color_override("font_color", STYLE.LIGHT if selected else STYLE.WARNING if shortfall > 0 else STYLE.MUTED)
		tab.tooltip_text = GameLocale.format("添加%d费伙伴", index + 1)
		tab.accessibility_name = tab.tooltip_text + " " + progress.text
		STYLE.cost_button(tab, index, selected)
		var fill: Color = STYLE.COST_PAPER[index].lerp(STYLE.PAPER, 0.25)
		var edge: Color = STYLE.COST_INK[index].lerp(STYLE.SHEET_EDGE, 0.22)
		var row := tab.get_parent() as Panel
		row.add_theme_stylebox_override("panel", STYLE.surface(fill, edge))
	var drawer := view.get_node("CompanionDrawer")
	drawer.get_node("Candidates").text = GameLocale.text("可选伙伴") + "  ·  " + GameLocale.format("%d费", view.current_cost)
	var full: bool = counts[view.current_cost - 1] == RULES.QUOTAS[view.current_cost - 1]
	var available: bool = view.animal_buttons.keys().any(func(id: String) -> bool:
		return view.selected_ids.count(id) < int(view._collection_copies.get(id, 0)))
	drawer.get_node("Action").text = ("点击替换" if full else "点击加入") if available else "已满"

static func role_mark(parent: Control, at: Vector2, core: bool) -> Panel:
	var surface := panel(parent, "RoleMark", at, Vector2(20, 20))
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.position = Vector2(3, 3)
	icon.size = Vector2(14, 14)
	surface.add_child(icon)
	_set_role(surface, core)
	return surface

static func _set_role(mark: Panel, core: bool) -> void:
	mark.set_meta("core", core)
	var edge := Color("78431c") if core else Color("36586d")
	var fill := Color("ffcd74") if core else Color("d2e5f0")
	mark.add_theme_stylebox_override("panel", STYLE.surface(fill, edge))
	mark.get_node("Icon").texture = STYLE.icon("paw" if core else "leaf", 2, edge)

static func _link_guide(view: Control) -> void:
	var guide := panel(view, "LinkGuide", Vector2(20, 614), Vector2(1240, 34))
	for index in 2:
		role_mark(guide, Vector2(12 + index * 152, 7), index == 0)
		view._child_label(guide, "领队核心" if index == 0 else "扩充位", Vector2(38 + index * 152, 5), Vector2(120, 24), 16)
	var hint: Label = view._child_label(guide, "", Vector2(320, 5), Vector2(900, 24), 16)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	hint.name = "Hint"

static func _build_link(view: Control) -> void:
	var note := Panel.new()
	note.name = "LeaderLink"
	note.position = Vector2(353, 12)
	note.size = Vector2(586, 78)
	note.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	view.add_child(note)
	note.mouse_filter = Control.MOUSE_FILTER_PASS
	view._child_label(note, "", Vector2(4, 9), Vector2(222, 30), 16, STYLE.INK).name = "Team"
	view._child_label(note, "", Vector2(4, 39), Vector2(222, 28), 16, STYLE.MOSS).name = "Species"
	for index in RULES.LINKS.REQUIRED:
		var group := Control.new()
		group.name = "Partner%d" % index
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		group.position = Vector2(232 + 174 * index, 8)
		group.size = Vector2(170, 60)
		note.add_child(group)
		view._child_label(group, "", Vector2(59, 0), Vector2(112, 30), 16, STYLE.INK).name = "Animal"
		view._child_label(group, "", Vector2(59, 28), Vector2(112, 28), 16, STYLE.MUTED).name = "Cost"

static func refresh_link(view: Control) -> void:
	var hero: String = view.character.hero_id
	var note := view.get_node("LeaderLink") as Panel
	var membership: Dictionary = RULES.LINKS.LEADERS.get(hero, {})
	note.visible = not membership.is_empty()
	if not note.visible: return
	STYLE.wood_choice(view.get_node("GeneralPoolButton"), view._pool_source == "general")
	STYLE.wood_choice(view.get_node("LeaderPoolButton"), view._pool_source == "leader")
	STYLE.wood_choice(view.get_node("DefaultButton"), view._pool_source == "recommend")
	var caption := "自选名单"
	if view._pool_source == "general": caption = "通用名单"
	elif view._pool_source in ["leader", "recommend"]: caption = view._recommended_team.get("name", "领队名单")
	note.get_node("Team").text = caption
	var count := RULES.LINKS.count_deployed(hero, view.selected_ids)
	var pool := GameLocale.text("池中 %d/%d") % [count, RULES.LINKS.REQUIRED]
	note.get_node("Species").text = GameLocale.text(membership.name) + " · " + pool
	note.tooltip_text = RULES.LINKS.detail(hero)
	var guide := view.get_node("LinkGuide") as Panel
	var shortcut := GameLocale.text(view.character.character_name) + " · " + GameLocale.text("推荐")
	var recommendation := view.get_node("DefaultButton") as Button
	recommendation.tooltip_text = shortcut + " · " + GameLocale.text(caption)
	recommendation.text = "推荐名单" if GameLocale.uses_wide_layout() else shortcut
	guide.get_node("Hint").text = GameLocale.text("点击左侧伙伴移出，点击右侧伙伴加入。名额已满时可直接换人。" if view.swap_id.is_empty() else view.SYNERGY_PREVIEW_NOTE)
	# Show the two most affordable distinct partners in the draft. A faded
	# portrait identifies a missing partner without presenting it as selected.
	var options := {}
	for entry: Dictionary in RULES.animals():
		if entry.id in view._unlocked_ids and RULES.LINKS.matches(hero, entry.id): options[entry.id] = entry
	var team: Array = view._recommended_team.get("ids", [])
	var selected: Array = team if RULES.LINKS.count_deployed(hero, team) >= RULES.LINKS.REQUIRED else view.selected_ids
	var pair := RULES.link_pair(hero, selected)
	for card: Button in view.board_buttons.values():
		var id: String = card.get_meta("animal_id")
		var mark := card.get_node_or_null("RoleMark") as Panel
		if id not in pair and id not in team:
			if mark: mark.hide()
		else:
			if not mark: mark = role_mark(card, Vector2(2, 2), id in pair)
			elif mark.get_meta("core") != (id in pair): _set_role(mark, id in pair)
			mark.show()
	var partners := pair.duplicate()
	for id in RULES.link_pair(hero, options.keys()):
		if id not in partners: partners.append(id)
	for index in RULES.LINKS.REQUIRED:
		var group := note.get_node("Partner%d" % index) as Control
		group.visible = index < partners.size() and options.has(partners[index])
		if not group.visible: continue
		var animal: Dictionary = options[partners[index]]
		group.modulate.a = 1.0 if animal.id in view.selected_ids else 0.40
		if group.get_meta("animal_id", "") == animal.id: continue
		group.set_meta("animal_id",animal.id)
		var old := group.get_node_or_null("Portrait")
		if old:
			group.remove_child(old)
			old.queue_free()
		portrait(group,animal.id,Vector2(0,3),Vector2(54,54))
		group.get_node("Animal").text = animal.name
		group.get_node("Cost").text = "%d费" % animal.cost

static func locked_stack(view: Control, count: int) -> Control:
	var stack := Control.new()
	stack.name = "LockedStack"
	stack.size = Vector2(186, 66)
	stack.set_meta("locked_count", count)
	stack.tooltip_text = "通过伙伴招募解锁"
	stack.mouse_filter = Control.MOUSE_FILTER_STOP
	panel(stack, "FarCard", Vector2(8, 8), Vector2(178, 58), STYLE.SHEET_EDGE, STYLE.MOSS_EDGE)
	panel(stack, "MiddleCard", Vector2(4, 4), Vector2(178, 58), STYLE.LOCKED, STYLE.SHEET_EDGE)
	var front := panel(stack, "FrontCard", Vector2.ZERO, Vector2(178, 58), STYLE.SOFT, STYLE.SHEET_EDGE)
	var title: Label = view._child_label(front, "未解锁动物", Vector2(6, 4), Vector2(166, 26), 16, STYLE.INK)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var lock := TextureRect.new()
	lock.name = "LockMark"
	lock.texture = STYLE.icon("lock", 1, STYLE.MUTED)
	lock.position = Vector2(38, 36)
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.add_child(lock)
	var amount: Label = view._child_label(front, "共%d种" % count, Vector2(52, 28), Vector2(110, 26), 16, STYLE.MUTED)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return stack

static func animal_card(view: Control, entry: Dictionary, is_candidate: bool) -> Button:
	var card := preload("res://scenes/roster_selector/roster_card.gd").new()
	card.name = entry.id
	card.set_meta("ui_sound", &"")
	card.set_meta("pixel_ui", true)
	card.set_meta("animal_id", String(entry.id))
	card.set_meta("candidate", is_candidate)
	card.set_meta("cost", int(entry.cost))
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.mouse_entered.connect(view._preview_animal.bind(String(entry.id)))
	card.focus_entered.connect(view._preview_animal.bind(String(entry.id)))
	var label: Label
	if is_candidate:
		card.pressed.connect(view._add_candidate.bind(String(entry.id)))
		card.size = Vector2(186, 66)
		var swatch: Color = STYLE.PORTRAIT_PAPER[int(entry.cost) - 1]
		panel(card, "PortraitPaper", Vector2(4, 6), Vector2(52, 54), swatch, swatch.darkened(0.10))
		portrait(card, entry.id, Vector2(4, 6), Vector2(52, 54))
		label = view._child_label(card, entry.name, Vector2(57, 5), Vector2(124, 32), 16)
		view._child_label(card, "", Vector2(57, 36), Vector2(124, 23), 16).name = "Selected"
	else:
		card.pressed.connect(view._return_pool_card.bind(card))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(90, 68)
		var art := portrait(card, entry.id, Vector2.ZERO, Vector2(54, 54))
		art.anchor_left = .5
		art.anchor_right = .5
		art.anchor_bottom = 1
		art.offset_left = -30
		art.offset_right = 30
		art.offset_top = 3
		art.offset_bottom = -23
		# The row's fixed quota determines the actual width of a filled slot.
		var quota: int = RULES.QUOTAS[int(entry.cost) - 1]
		var width := floorf((669 - (quota - 1) * 5) / float(quota))
		label = view._child_label(card, entry.name, Vector2.ZERO, Vector2(width - 6, 21), 16)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.anchor_left = .5
		label.anchor_right = .5
		label.anchor_top = 1
		label.anchor_bottom = 1
		label.offset_top = -24
		label.offset_bottom = -3
		label.offset_left = -floorf((width - 6) * .5)
		label.offset_right = label.offset_left + width - 6
	label.name = "AnimalName"
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if is_candidate: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing", 0)
	view._prepare_card_tooltip(card, entry)
	return card

static func update_card(view: Control, card: Button, id: String) -> int:
	var copies: int = view.selected_ids.count(id)
	var owned := int(view._collection_copies.get(id, 0))
	var available := maxi(0, owned - copies)
	var candidate: bool = card.get_meta("candidate")
	var swapping: bool = not view.swap_id.is_empty()
	var target: bool = not candidate and swapping and card.get_meta("cost") == view.current_cost and view.swap_id != id
	card.set_meta("swap", target or (candidate and id == view.swap_id))
	card.disabled = view._committed or (candidate and available == 0) or (not candidate and swapping and not target)
	card.mouse_default_cursor_shape = Control.CURSOR_ARROW if card.disabled else Control.CURSOR_POINTING_HAND
	STYLE.pool_card(card, id == view.focused_id)
	var ink := STYLE.LOCKED_INK if card.disabled else STYLE.INK
	card.get_node("AnimalName").add_theme_color_override("font_color", ink)
	card.get_node("Portrait").modulate.a = 0.55 if card.disabled else 1.0
	card.accessibility_name = GameLocale.text(card.get_node("AnimalName").text)
	if candidate:
		var mark: Label = card.get_node("Selected")
		mark.text = "已加入" if available == 0 else "剩余%d张" % available
		if id == view.swap_id: mark.text = "取消替换"
		mark.add_theme_color_override("font_color", STYLE.WARNING if id == view.swap_id else STYLE.MOSS if available > 0 else STYLE.MUTED)
	else:
		card.accessibility_name += " · " + GameLocale.text("点击替换" if swapping else "点击移出")
	card.queue_redraw()
	return available

static func candidate_position(slot: int) -> Vector2:
	return Vector2((slot % 2) * 192, floori(slot / 2.0) * 70)

static func refresh_candidates(view: Control) -> void:
	var cards_by_remaining: Array[Array] = []
	for _count in range(PROGRESSION.MAX_COPIES + 1):
		cards_by_remaining.append([])
	# Insertion order follows the catalogue, so cards with equal stock stay in that order.
	for id: String in view.animal_buttons:
		var card: Button = view.animal_buttons[id]
		var remaining := update_card(view, card, id)
		cards_by_remaining[remaining].append(card)
	var slot := 0
	for remaining in range(PROGRESSION.MAX_COPIES, -1, -1):
		for card: Button in cards_by_remaining[remaining]:
			card.position = candidate_position(slot)
			if card.get_index() != slot:
				view.grid.move_child(card, slot)
			slot += 1

static func remove_pool_card(view: Control, card: Button) -> void:
	view.board_buttons.erase(card.get_instance_id())
	card.get_parent().remove_child(card)
	card.queue_free()

static func refresh_columns(view: Control) -> void:
	# One live control per selected copy. Keep existing instances so returning a
	# particular duplicate never silently removes a different displayed card.
	var retained := {}
	for card: Button in view.board_buttons.values():
		var id := String(card.get_meta("animal_id"))
		var group: Array = retained.get_or_add(id, [])
		if group.size() >= view.selected_ids.count(id):
			remove_pool_card(view, card)
			continue
		group.append(card)
		update_card(view, card, id)
	var next_slot := [0, 0, 0, 0, 0]
	for entry: Dictionary in RULES.animals():
		var id := String(entry.id)
		var cost_index := int(entry.cost) - 1
		var column: HBoxContainer = view.column_lists[cost_index]
		var group: Array = retained.get(id, [])
		for copy in maxi(0, view.selected_ids.count(id) - group.size()):
			var card := animal_card(view, entry, false)
			card.name = "%s_%d" % [id, card.get_instance_id()]
			column.add_child(card)
			view.board_buttons[card.get_instance_id()] = card
			group.append(card)
			update_card(view, card, id)
		# Catalogue order groups every species while preserving each live copy.
		for card: Button in group:
			if card.get_index() != next_slot[cost_index]:
				column.move_child(card, next_slot[cost_index])
			next_slot[cost_index] += 1
	var counts := RULES.counts(view.selected_ids)
	for index in 5:
		var column: HBoxContainer = view.column_lists[index]
		for node in column.get_children():
			if node.name.begins_with("Empty"):
				column.remove_child(node)
				node.queue_free()
		for slot in maxi(0, RULES.QUOTAS[index] - counts[index]):
			var empty := Button.new()
			empty.name = "Empty%d" % slot
			empty.text = "+"
			empty.accessibility_name = GameLocale.text("添加%d费伙伴" % (index + 1))
			empty.custom_minimum_size = Vector2(90, 68)
			empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			empty.tooltip_text = empty.accessibility_name
			empty.add_theme_font_size_override("font_size", 32)
			empty.pressed.connect(view._select_cost.bind(index + 1))
			STYLE.empty_slot(empty)
			column.add_child(empty)
