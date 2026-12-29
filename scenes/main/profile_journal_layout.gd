extends RefCounted
## The left page lists profiles. The right page shows the highlighted profile.
const STYLE = preload("res://scenes/main/profile_journal_style.gd")
const BACKDROP = preload("res://assets/ui/profiles/camp_archive_background.png")
const JOURNAL = preload("res://assets/ui/profiles/camp_archive_journal.png")
const SLOT_ORIGIN := Vector2(228, 178)
const SLOT_SIZE := Vector2(344, 72)
const SLOT_GAP := 13
const SLOT_LIST_SIZE := Vector2(360, 242)
const STAT_ORIGIN := Vector2(642, 194)
const STAT_SIZE := Vector2(344, 66)
const ACTION_ROW := Rect2(210, 586, 796, 54)
const ACTION_GAP := 20.0

static func build(view: Control) -> void:
	view.theme = STYLE.theme()
	var backdrop := TextureRect.new()
	backdrop.name = "CampBackdrop"
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.texture = BACKDROP
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var outside := Control.new()
	view.add_child(outside)
	outside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outside.gui_input.connect(view._outside_input)
	view.panel = Panel.new()
	view.panel.name = "BookShelf"
	view.panel.position = Vector2(32, 22)
	view.panel.size = Vector2(1216, 676)
	view.panel.mouse_filter = Control.MOUSE_FILTER_STOP
	view.panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	view.add_child(view.panel)

	STYLE.artwork(view.panel, "JournalArtwork", JOURNAL, Vector2(147, 86), Vector2(922, 486))
	var emblem := STYLE.PIXELS.icon("paw", STYLE.INK, 3)
	STYLE.artwork(view.panel, "JournalEmblem", emblem, Vector2(10, 28), emblem.get_size())
	var title: Label = view._label(view.panel, "冒险档案", Vector2(57, 20), Vector2(340, 48), 32)
	title.name = "JournalTitle"

	_build_index(view)
	_details(view)
	view.status = view._label(view.panel, "", Vector2(228, 439), Vector2(344, 52), 16)
	# Enlarge the note around its center using the native bitmap font.
	view.status.pivot_offset = view.status.size * 0.5
	view.status.scale = Vector2.ONE * 1.125
	view.status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	view.status.add_theme_constant_override("line_spacing", 2)

	var action_size := Vector2((ACTION_ROW.size.x - 3.0 * ACTION_GAP) / 4.0, ACTION_ROW.size.y)
	var step := Vector2(action_size.x + ACTION_GAP, 0)
	view.new_button = view._button("CreateProfile", "新建档案", ACTION_ROW.position, view._create_profile, "neutral", action_size)
	view.use_button = view._button("UseProfile", "选择档案", ACTION_ROW.position + step, view._use_profile, "primary", action_size)
	view.delete_button = view._button("Delete", "删除档案", ACTION_ROW.position + step * 2, view._delete, "delete", action_size)
	view.back_button = view._button("BackToMain", "返回主页面", ACTION_ROW.position + step * 3, view._close, "return", action_size)

static func _build_index(view: Control) -> void:
	var list := ScrollContainer.new()
	list.name = "ProfileList"
	list.position = SLOT_ORIGIN
	list.size = SLOT_LIST_SIZE
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.follow_focus = true
	list.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	view.panel.add_child(list)
	view.profile_list = list
	STYLE.archive_scrollbar(list)

	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rows.add_theme_constant_override("separation", SLOT_GAP)
	list.add_child(rows)
	var group := ButtonGroup.new()
	for slot in view.SLOTS.COUNT:
		_index(view, rows, slot, group)

static func _index(view: Control, rows: VBoxContainer, slot: int, group: ButtonGroup) -> void:
	var card := Button.new()
	card.name = "Slot%d" % (slot + 1)
	card.custom_minimum_size = SLOT_SIZE
	card.toggle_mode = true
	card.button_group = group
	STYLE.index_button(card)
	card.pressed.connect(view._select.bind(slot))
	card.focus_entered.connect(view._select.bind(slot))
	card.gui_input.connect(view._book_input.bind(slot))
	rows.add_child(card)
	view.cards.append(card)

	var paw := STYLE.PIXELS.icon("paw", Color("626e51"), 3)
	STYLE.artwork(card, "ProfileEmblem", paw, Vector2(17, 19), paw.get_size())
	var title: Label = view._label(card, "", Vector2(66, 5), Vector2(132, 62), 32)
	title.name = "ProfileTitle"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_constant_override("line_spacing", 2)

	var active: Label = view._label(card, "当前档案", Vector2(204, 20), Vector2(128, 32), 16)
	active.name = "ActiveMark"
	active.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	active.add_theme_color_override("font_color", Color("fff7e4"))
	active.add_theme_stylebox_override("normal", STYLE.badge_style(Color("586c43"), Color("465636")))

static func _details(view: Control) -> void:
	var captions := ["动物解锁", "最高难度", "远征币"]
	var ids := ["Collection", "Difficulty", "Coins"]
	var icons := ["paw", "mountain", "coin"]
	for index in captions.size() + 1:
		var rule := ColorRect.new()
		rule.position = STAT_ORIGIN + Vector2(0, index * STAT_SIZE.y)
		rule.size = Vector2(STAT_SIZE.x, 1)
		rule.color = Color("aa9f88")
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.panel.add_child(rule)

	for index in captions.size():
		var row := Control.new()
		row.name = ids[index] + "Row"
		row.position = STAT_ORIGIN + Vector2(0, index * STAT_SIZE.y)
		row.size = STAT_SIZE
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.panel.add_child(row)

		var tint := Color("947956") if icons[index] == "coin" else STYLE.ARCHIVE_MUTED
		var icon := STYLE.PIXELS.icon(icons[index], tint, 3)
		STYLE.artwork(row, "MetricIcon", icon, Vector2(7, 16), icon.get_size())
		var caption: Label = view._label(row, captions[index], Vector2(48, 2), Vector2(133, 62), 32)
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.add_theme_constant_override("line_spacing", 2)
		var value: Label = view._label(row, "", Vector2(186, 2), Vector2(154, 62), 32)
		value.name = ids[index]
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		view.detail_values[ids[index]] = value

static func refresh_detail(view: Control) -> void:
	var info: Dictionary = view.summaries[view.selected_slot]
	if not info.occupied or info.error != OK:
		for value: Label in view.detail_values.values():
			value.text = "—"
		return
	view.detail_values["Collection"].text = "%d / %d" % [info.unlocked_count, view.SLOTS.HERO.total_animals()]
	view.detail_values["Difficulty"].text = "N%d" % info.difficulty
	view.detail_values["Coins"].text = str(info.coins)
