extends Control
## Draft-only overlay shared by recommendations and the eight named presets.
signal applied(ids: Array[String], caption: String)
const STYLE = preload("res://scenes/roster_selector/roster_style.gd")
const RULES = preload("res://scenes/roster_selector/roster_rules.gd")
const TEAMS = preload("res://scenes/roster_selector/roster_recommendations.gd")
const LINKS = preload("res://data/roster/leader_links.gd")
const DETAILS = preload("res://scenes/roster_selector/roster_recommendation_details.gd")
const PRESET_PREVIEW = preload("res://scenes/roster_selector/roster_preset_preview.gd")
const PRESET_DETAIL_X := 276
var mode := "recommend"
var hero_id := "warrior"
var draft: Array[String] = []
var selected := -1
var locked_group := false
var visible_teams: Array = []
var content: Control
var footer: Label
var name_input: LineEdit
var action: Button
var paper: Panel
var overwrite_armed := false
var team_scroll: ScrollContainer
var team_detail: Control
var team_buttons: Array[Button] = []

func _ready() -> void:
	name = "RosterLibrary"
	z_index = 100
	theme = STYLE.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = STYLE.SHADE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper = Panel.new()
	paper.position = Vector2(100, 52)
	paper.size = Vector2(1080, 616)
	paper.add_theme_stylebox_override("panel", STYLE.surface())
	add_child(paper)
	_label(paper, "十人口推荐阵容" if mode == "recommend" else "保存预设" if mode == "save" else "载入预设", Vector2(28, 16), Vector2(880, 44), 28)
	_button(paper, "Close", "关闭", Vector2(932, 18), Vector2(120, 38), queue_free)
	content = Control.new()
	content.position = Vector2(28, 72)
	content.size = Vector2(1024, 462)
	paper.add_child(content)
	footer = _label(paper, "", Vector2(28, 556), Vector2(756, 42), 16)
	footer.name = "Status"
	footer.add_theme_color_override("font_color", STYLE.WARNING)
	if mode == "save":
		_label(paper, "预设名称", Vector2(304, 72), Vector2(108, 42), 16)
		name_input = LineEdit.new()
		name_input.name = "PresetName"
		name_input.position = Vector2(420, 72)
		name_input.size = Vector2(632, 42)
		name_input.max_length = 24
		name_input.add_theme_font_override("font", STYLE.font_at(16))
		name_input.add_theme_font_size_override("font_size", 16)
		name_input.add_theme_stylebox_override("normal", STYLE.text_surface())
		name_input.add_theme_stylebox_override("read_only", STYLE.text_surface(STYLE.DRAWER, STYLE.EDGE))
		name_input.add_theme_stylebox_override("focus", STYLE.outline())
		name_input.add_theme_color_override("font_color", STYLE.INK)
		name_input.add_theme_color_override("caret_color", STYLE.INK)
		paper.add_child(name_input)
	action = _button(paper, "Apply", "采用并补齐招募池" if mode == "recommend" else "保存到此位置" if mode == "save" else "载入此预设", Vector2(808, 554), Vector2(244, 42), _apply)
	if mode == "save":
		name_input.text_changed.connect(func(_value: String):
			overwrite_armed = false
			action.text = "保存到此位置"
			footer.text = ""
			_update_action())
	if mode == "recommend": _show_teams()
	else: _show_slots()
	GameLocale.language_changed.connect(_language_changed)
	preload("res://scenes/ui/screen_layout.gd").center_fixed_children(self)
	preload("res://scenes/ui/ui_motion.gd").enter(paper)
	_trap_focus()
	paper.get_node("Close").grab_focus()

func _clear() -> void:
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()

func _show_teams() -> void:
	_clear()
	visible_teams.clear()
	team_buttons.clear()
	var group_counts := [0, 0]
	var available := RULES.PROGRESSION.get_unlocked_ids()
	for team: Dictionary in TEAMS.teams():
		var locked := not TEAMS.missing_ids(team, available).is_empty()
		group_counts[int(locked)] += 1
		if locked == locked_group: visible_teams.append(team)
	for index in 2:
		var caption := "%s · %d" % ["已解锁阵容" if index == 0 else "待解锁阵容", group_counts[index]]
		var tab := _button(content, "Group%d" % index, caption, Vector2(index * 236, 0), Vector2(224, 40), _group.bind(index == 1))
		STYLE.wood_choice(tab, locked_group == (index == 1))
	team_scroll = ScrollContainer.new()
	team_scroll.name = "TeamScroll"
	team_scroll.position = Vector2(0, 58)
	team_scroll.size = Vector2(224, 404)
	team_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	team_scroll.follow_focus = true
	content.add_child(team_scroll)
	STYLE.scrollbar(team_scroll)
	var list := VBoxContainer.new()
	list.name = "TeamList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	team_scroll.add_child(list)
	for index in visible_teams.size():
		var team: Dictionary = visible_teams[index]
		if selected < 0 and LINKS.LEADERS.get(hero_id, {}).get("team", "") == team.id:
			selected = index
		var row := _button(list, "Team%d" % index, "", Vector2.ZERO, Vector2(208, 68), _select_team.bind(index))
		row.custom_minimum_size = Vector2(208, 68)
		row.tooltip_text = team.name
		_label(row, team.name, Vector2(14, 7), Vector2(180, 28), 18)
		var unlocked: int = team.ids.size() - TEAMS.missing_ids(team, available).size()
		var status := _label(row, "已解锁 %d/%d" % [unlocked, team.ids.size()], Vector2(14, 38), Vector2(180, 23), 14)
		status.add_theme_color_override("font_color", STYLE.MUTED)
		team_buttons.append(row)
	team_detail = Control.new()
	team_detail.name = "TeamDetail"
	team_detail.position = Vector2(244, 54)
	team_detail.size = Vector2(780, 408)
	content.add_child(team_detail)
	selected = -1 if visible_teams.is_empty() else clampi(selected, 0, visible_teams.size() - 1)
	_refresh_team_detail()

func _refresh_team_detail() -> void:
	for child in team_detail.get_children():
		team_detail.remove_child(child)
		child.queue_free()
	for index in team_buttons.size():
		STYLE.wood_choice(team_buttons[index], index == selected)
	if selected < 0:
		var empty := _label(team_detail, "所有推荐阵容均已解锁。" if locked_group else "暂无已解锁阵容", Vector2(0, 156), Vector2(768, 44), 24)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		DETAILS.build(self, team_detail, visible_teams[selected])
	footer.text = ""
	footer.add_theme_color_override("font_color", STYLE.WARNING)
	_update_action()
	_trap_focus()

func _group(locked: bool) -> void:
	locked_group = locked
	selected = -1
	_show_teams()
	content.get_node("Group%d" % int(locked)).grab_focus()

func _select_team(index: int) -> void:
	selected = index
	_refresh_team_detail()
	team_buttons[index].grab_focus()

func _language_changed(_locale: String) -> void:
	if mode == "recommend" and is_instance_valid(team_detail): _refresh_team_detail()

func _show_slots() -> void:
	_clear()
	var slots := RULES.list_presets()
	footer.text = ""
	if selected >= slots.size():
		selected = -1
	if mode == "save":
		name_input.editable = selected >= 0
		name_input.focus_mode = Control.FOCUS_ALL if name_input.editable else Control.FOCUS_NONE
		if not name_input.editable:
			name_input.text = ""
	if slots.is_empty():
		footer.text = "预设文件无法读取，请保留文件后重试。"
		_update_action()
		return
	if mode == "load" and selected < 0:
		# Preview the first usable slot without applying it. An invalid saved
		# slot still deserves a preview if none can be loaded.
		for index in slots.size():
			if slots[index].is_empty(): continue
			if selected < 0: selected = index
			if not RULES.load_named_preset(index, hero_id).is_empty():
				selected = index
				break
	var has_saved := false
	for index in slots.size():
		var entry: Dictionary = slots[index]
		has_saved = has_saved or not entry.is_empty()
		_preset_slot(index, entry)
	var entry: Dictionary = slots[selected] if selected >= 0 else {}
	if mode == "save":
		_show_preset_preview(entry.get("candidate_ids", draft), "当前招募池" if entry.is_empty() else "此位置已保存的招募池")
	elif entry.is_empty():
		var prompt := _label(content, "未选中预设" if has_saved else "还没有保存的预设", Vector2(PRESET_DETAIL_X, 0), Vector2(PRESET_PREVIEW.WIDTH, 440), 16)
		prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		prompt.add_theme_color_override("font_color", STYLE.MUTED)
	else:
		var usable := RULES.load_named_preset(selected, hero_id)
		_show_preset_preview(usable.get("candidate_ids", entry.candidate_ids), entry.name)
		if usable.is_empty():
			footer.text = "含未解锁或无效动物，无法载入。"
	_update_action()

func _preset_slot(index: int, entry: Dictionary) -> void:
	var empty := entry.is_empty()
	var row := _button(content, "Slot%d" % index, "", Vector2(0, index * 56), Vector2(252, 48), _select_slot.bind(index))
	STYLE.wood_choice(row, index == selected)
	row.disabled = mode == "load" and empty
	if row.disabled:
		row.add_theme_stylebox_override("disabled", row.get_theme_stylebox("normal"))
	if empty and index != selected:
		row.self_modulate.a = 0.52 if row.disabled else 0.78
	var number := _label(row, "%02d" % (index + 1), Vector2(14, 0), Vector2(34, 48), 16)
	number.add_theme_color_override("font_color", STYLE.MUTED)
	var title := _label(row, "空位置" if empty else entry.name, Vector2(58, 0), Vector2(178, 48), 16)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if empty:
		title.add_theme_color_override("font_color", STYLE.MUTED)
	else:
		title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.tooltip_text = entry.name

func _show_preset_preview(ids: Array, caption: String) -> void:
	var saving := mode == "save"
	var heading := _label(content, caption, Vector2(PRESET_DETAIL_X, 47 if saving else 0), Vector2(PRESET_PREVIEW.WIDTH, 34 if saving else 44), 16 if saving else 24)
	heading.name = "PresetHeading"
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not saving:
		heading.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var hidden := PRESET_PREVIEW.build(self, content, ids, Vector2(PRESET_DETAIL_X, 86 if saving else 56))
	if hidden > 0:
		footer.text = "%d张伙伴无法预览。" % hidden

func _select_slot(index: int) -> void:
	var slots := RULES.list_presets()
	if index < 0 or index >= slots.size():
		_show_slots()
		return
	selected = index
	overwrite_armed = false
	if mode == "save":
		name_input.text = slots[index].get("name", "")
		action.text = "保存到此位置"
	_show_slots()
	if mode == "save": name_input.grab_focus()
	else: content.get_node("Slot%d" % index).grab_focus()

func _update_action() -> void:
	action.disabled = selected < 0
	if mode == "recommend":
		action.disabled = action.disabled or locked_group or visible_teams.is_empty()
		if not action.disabled and TEAMS.draft_for(visible_teams[selected]).is_empty():
			action.disabled = true
			footer.text = "收藏不足，无法补齐招募池。"
	elif mode == "save": action.disabled = action.disabled or name_input.text.strip_edges().is_empty()
	elif not action.disabled: action.disabled = RULES.load_named_preset(selected, hero_id).is_empty()
	_trap_focus()

func _apply() -> void:
	if action.disabled: return
	if mode == "recommend":
		var ids := TEAMS.draft_for(visible_teams[selected])
		if ids.is_empty():
			_show_teams()
			footer.text = "收藏已变化，请重新选择阵容。"
			return
		applied.emit(ids, visible_teams[selected].name)
	elif mode == "save":
		var slots := RULES.list_presets()
		if selected >= slots.size():
			_show_slots()
			return
		if not slots[selected].is_empty() and not overwrite_armed:
			overwrite_armed = true
			action.text = "确认覆盖此预设"
			footer.text = "原预设将被覆盖。"
			return
		if RULES.save_named_preset(draft, hero_id, selected, name_input.text) != OK:
			footer.text = "保存失败，请检查名单与文件。"
			return
		applied.emit(draft, "预设已保存")
	else:
		var data := RULES.load_named_preset(selected, hero_id)
		if data.is_empty():
			_show_slots()
			return
		applied.emit(data.candidate_ids, data.name)
	queue_free()

func _input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	if event.is_action_pressed("pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		queue_free()

func _trap_focus() -> void:
	var controls: Array[Control] = []
	for node in find_children("*", "Control", true, false):
		if node.focus_mode == Control.FOCUS_ALL and (not node is BaseButton or not node.disabled): controls.append(node)
	for index in controls.size():
		var next := controls[index].get_path_to(controls[(index + 1) % controls.size()])
		var previous := controls[index].get_path_to(controls[posmod(index - 1, controls.size())])
		controls[index].focus_next = next
		controls[index].focus_previous = previous
		for direction in ["left", "top"]: controls[index].set("focus_neighbor_" + direction, previous)
		for direction in ["right", "bottom"]: controls[index].set("focus_neighbor_" + direction, next)

func _label(parent: Node, value: String, at: Vector2, dimensions: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = value
	label.position = at
	label.size = dimensions
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_font_override("font", STYLE.font_at(font_size))
	label.add_theme_color_override("font_color", STYLE.INK)
	parent.add_child(label)
	preload("res://scenes/ui/localized_layout.gd").bind(label, dimensions, font_size, 12)
	return label

func _button(parent: Node, node_name: String, value: String, at: Vector2, dimensions: Vector2, callback: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = value
	button.position = at
	button.size = dimensions
	button.add_theme_font_size_override("font_size", 16)
	STYLE.button(button)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.clip_text = true
	button.pressed.connect(callback)
	parent.add_child(button)
	preload("res://scenes/ui/localized_layout.gd").bind(button, dimensions, 16)
	return button

