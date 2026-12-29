extends Control
## Profile management only. Expeditions start and resume from the main menu.

signal closed
signal profile_created
signal creation_canceled
signal profile_renamed
const SLOTS = preload("res://custom_nodes/save_slots.gd")
const STYLE = preload("res://scenes/main/profile_journal_style.gd")
const JOURNAL = preload("res://scenes/main/profile_journal_layout.gd")
const LAYOUT = preload("res://scenes/ui/localized_layout.gd")
var cards: Array[Button] = []
var summaries: Array[Dictionary] = []
var selected_slot := 0
var new_button: Button
var delete_button: Button
var use_button: Button
var back_button: Button
var status: Label
var confirmation: ConfirmationDialog
var name_dialog: ConfirmationDialog
var name_input: LineEdit
var name_hint: Label
var pending_create_slot := -1
var pending_rename_slot := -1
var pending_slot := -1
var panel: Panel
var profile_list: ScrollContainer
var detail_values: Dictionary = {}

func _ready() -> void:
	name = "SaveSlots"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	selected_slot = SLOTS.selected()
	JOURNAL.build(self)
	preload("res://scenes/ui/screen_layout.gd").center_fixed_children(self)
	_build_confirmation()
	_build_name_dialog()
	_refresh()
	Events.profile_changed.connect(_refresh)
	cards[selected_slot].grab_focus()

func _build_confirmation() -> void:
	confirmation = ConfirmationDialog.new()
	confirmation.name = "ConfirmSlotAction"
	confirmation.title = "确认存档操作"
	confirmation.ok_button_text = "删除档案"
	confirmation.cancel_button_text = "取消"
	confirmation.min_size = Vector2i(740, 236)
	confirmation.dialog_autowrap = true
	confirmation.theme = theme.duplicate()
	confirmation.theme.set_stylebox("panel", "AcceptDialog", theme.get_stylebox("panel", "Panel").duplicate())
	confirmation.get_label().add_theme_font_size_override("font_size", 18)
	confirmation.get_label().add_theme_constant_override("line_spacing", 6)
	confirmation.get_ok_button().add_theme_font_size_override("font_size", 18)
	confirmation.get_cancel_button().add_theme_font_size_override("font_size", 18)
	confirmation.confirmed.connect(_confirmed)
	confirmation.canceled.connect(func(): pending_slot = -1)
	add_child(confirmation)

func _build_name_dialog() -> void:
	name_dialog = ConfirmationDialog.new()
	name_dialog.name = "NameNewProfile"
	name_dialog.title = "新建档案"
	name_dialog.ok_button_text = "创建档案"
	name_dialog.cancel_button_text = "取消"
	name_dialog.borderless = true
	name_dialog.min_size = Vector2i(580, 208)
	name_dialog.dialog_hide_on_ok = false
	name_dialog.theme = confirmation.theme.duplicate()
	var page := STYLE.paper(Color("f1e9d6"), STYLE.EDGE).duplicate() as StyleBoxTexture
	page.content_margin_left = 24
	page.content_margin_right = 24
	page.content_margin_top = 16
	page.content_margin_bottom = 16
	name_dialog.theme.set_stylebox("panel", "AcceptDialog", page)
	name_dialog.theme.set_constant("buttons_separation", "AcceptDialog", 12)
	name_dialog.theme.set_constant("buttons_min_width", "AcceptDialog", 174)
	name_dialog.theme.set_constant("buttons_min_height", "AcceptDialog", 44)
	var accept := name_dialog.get_ok_button()
	var cancel := name_dialog.get_cancel_button()
	STYLE.archive_button(accept, "primary")
	STYLE.archive_button(cancel, "neutral")
	for button: Button in [accept, cancel]:
		button.add_theme_font_size_override("font_size", 16)
		button.add_theme_font_override("font", STYLE.PIXELS.font_at(16))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size = Vector2(520, 120)
	name_dialog.add_child(column)
	var name_caption := Label.new()
	name_caption.text = "档案名称（最多12个字符）"
	name_caption.custom_minimum_size.y = 30
	name_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_caption.add_theme_font_size_override("font_size", 16)
	name_caption.add_theme_color_override("font_color", STYLE.INK)
	column.add_child(name_caption)
	name_input = LineEdit.new()
	name_input.name = "ProfileName"
	name_input.max_length = SLOTS.PROFILES.MAX_NAME_LENGTH
	name_input.custom_minimum_size = Vector2(520, 46)
	name_input.add_theme_font_size_override("font_size", 16)
	name_input.add_theme_stylebox_override("normal", _paper_style(Color("e7e2d3"), STYLE.EDGE))
	name_input.add_theme_stylebox_override("focus", _paper_style(Color.TRANSPARENT, Color("636b55")))
	name_input.add_theme_color_override("font_color", STYLE.INK)
	name_input.add_theme_color_override("caret_color", STYLE.INK)
	column.add_child(name_input)
	name_hint = Label.new()
	name_hint.custom_minimum_size.y = 24
	name_hint.add_theme_font_size_override("font_size", 16)
	name_hint.add_theme_color_override("font_color", Color("895d4d"))
	column.add_child(name_hint)
	name_input.text_changed.connect(_name_changed)
	name_input.text_submitted.connect(func(_value: String): _confirm_name())
	name_dialog.confirmed.connect(_confirm_name)
	name_dialog.canceled.connect(func():
		var creating := pending_create_slot >= 0
		pending_create_slot = -1
		pending_rename_slot = -1
		if creating:
			creation_canceled.emit()
			new_button.grab_focus()
		else:
			cards[selected_slot].grab_focus()
	)
	add_child(name_dialog)

func _name_changed(value: String) -> void:
	var error := SLOTS.PROFILES.name_error(value)
	name_dialog.get_ok_button().disabled = not error.is_empty()
	name_hint.text = error if not value.is_empty() else ""

func _modal_open() -> bool:
	return confirmation.visible or name_dialog.visible

func _refresh() -> void:
	summaries.clear()
	for slot in SLOTS.COUNT:
		var info := SLOTS.profile_summary(slot)
		summaries.append(info)
		var title_label: Label = cards[slot].get_node("ProfileTitle")
		title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED if info.occupied else Node.AUTO_TRANSLATE_MODE_ALWAYS
		title_label.text = info.name if info.occupied else "空白档案"
		cards[slot].get_node("ProfileEmblem").modulate = Color.WHITE if info.occupied else Color(1, 1, 1, 0.38)
		cards[slot].get_node("ActiveMark").visible = info.occupied and slot == SLOTS.selected()
	_select(selected_slot)

func _select(slot: int) -> void:
	if _modal_open() or slot < 0 or slot >= SLOTS.COUNT: return
	selected_slot = slot
	for index in cards.size():
		cards[index].set_pressed_no_signal(index == slot)
	use_button.disabled = not summaries[slot].occupied or summaries[slot].error != OK
	new_button.disabled = false
	delete_button.disabled = not summaries[slot].occupied
	status.text = "档案读取失败，请重试。" if summaries[slot].error != OK else ""
	status.add_theme_color_override("font_color", Color("8f4a3b") if summaries[slot].error != OK else STYLE.ARCHIVE_MUTED)
	JOURNAL.refresh_detail(self)
	_trap_focus()
	profile_list.ensure_control_visible.call_deferred(cards[slot])

func _create_profile() -> void:
	if _modal_open(): return
	var empty_slot := -1
	var read_failed := false
	for offset in SLOTS.COUNT:
		var slot := (selected_slot + offset) % SLOTS.COUNT
		var info := SLOTS.profile_summary(slot)
		if info.error != OK:
			read_failed = true
			continue
		if not info.occupied:
			empty_slot = slot
			break
	if empty_slot < 0:
		status.text = "档案读取失败，请重试。" if read_failed else "档案已满，请先删除一个档案。"
		status.add_theme_color_override("font_color", Color("8f4a3b") if read_failed else STYLE.ARCHIVE_MUTED)
		return
	_select(empty_slot)
	pending_rename_slot = -1
	pending_create_slot = selected_slot
	name_dialog.title = "新建档案"
	name_dialog.ok_button_text = "创建档案"
	name_input.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_input.clear()
	_name_changed("")
	name_dialog.popup_centered()
	name_input.grab_focus()

func _book_input(event: InputEvent, slot: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
		cards[slot].accept_event()
		_rename_profile(slot)

func _rename_profile(slot: int) -> void:
	if _modal_open() or slot < 0 or slot >= SLOTS.COUNT: return
	var info := SLOTS.profile_summary(slot)
	if not info.occupied or info.error != OK: return
	_select(slot)
	pending_create_slot = -1
	pending_rename_slot = slot
	name_dialog.title = "修改档案名字"
	name_dialog.ok_button_text = "保存名字"
	name_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_input.text = info.name
	_name_changed(name_input.text)
	name_dialog.popup_centered()
	name_input.grab_focus()
	name_input.select_all()

func _confirm_name() -> void:
	if pending_rename_slot < 0:
		_confirm_create_profile()
		return
	if not name_dialog.visible: return
	_name_changed(name_input.text)
	if name_dialog.get_ok_button().disabled: return
	if SLOTS.rename_profile(pending_rename_slot, name_input.text) != OK:
		name_hint.text = "改名失败，请重试。"
		return
	pending_rename_slot = -1
	name_dialog.hide()
	_refresh()
	cards[selected_slot].grab_focus()
	profile_renamed.emit()

func _confirm_create_profile() -> void:
	if not name_dialog.visible or pending_create_slot < 0: return
	_name_changed(name_input.text)
	if name_dialog.get_ok_button().disabled: return
	if SLOTS.create_profile(pending_create_slot, name_input.text) != OK:
		name_hint.text = "档案创建失败，请重试。"
		return
	selected_slot = pending_create_slot
	pending_create_slot = -1
	name_dialog.hide()
	_refresh()
	if _activate():
		_close()
		profile_created.emit()

func _activate() -> bool:
	if SLOTS.select(selected_slot) == OK: return true
	status.text = "档案切换失败，请重试。"
	return false

func _delete() -> void:
	if _modal_open() or not SLOTS.profile_summary(selected_slot).occupied: return
	pending_slot = selected_slot
	confirmation.dialog_text = "删除档案 %d？\n本档案的远征、远征币、动物收藏和难度将全部清除。\n其他档案不受影响，此操作无法撤销。" % (pending_slot + 1)
	confirmation.popup_centered()

func _confirmed() -> void:
	var slot := pending_slot
	pending_slot = -1
	confirmation.hide()
	if slot < 0: return
	var error := SLOTS.delete_profile(slot)
	_refresh()
	if error != OK: status.text = "删除失败，请重试。"
	cards[selected_slot].grab_focus()

func _close() -> void:
	if _modal_open() or is_queued_for_deletion(): return
	closed.emit()
	queue_free()

func _use_profile() -> void:
	if _modal_open(): return
	var info := SLOTS.profile_summary(selected_slot)
	if not info.occupied or info.error != OK: return
	if _activate(): _close()

func _outside_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		_close()

func _input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	if event.is_action_pressed("pause") and not event.is_echo() and not _modal_open():
		get_viewport().set_input_as_handled()

func _trap_focus() -> void:
	var controls: Array[Control] = []
	for card in cards: controls.append(card)
	for button in [new_button, use_button, delete_button, back_button]:
		if not button.disabled: controls.append(button)
	for index in controls.size():
		var control := controls[index]
		var previous := control.get_path_to(controls[posmod(index - 1, controls.size())])
		var following := control.get_path_to(controls[(index + 1) % controls.size()])
		control.focus_previous = previous
		control.focus_next = following
		control.focus_neighbor_left = previous
		control.focus_neighbor_top = previous
		control.focus_neighbor_right = following
		control.focus_neighbor_bottom = following

func _label(parent: Node, value: String, at: Vector2, bounds: Vector2, font_size: int, fit := true) -> Label:
	var label := Label.new()
	label.text = value
	label.position = at
	label.size = bounds
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", STYLE.PIXELS.font_at(font_size))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", STYLE.INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	if fit: LAYOUT.bind(label, bounds, font_size, 14)
	return label

func _button(id: String, value: String, at: Vector2, action: Callable, kind := "neutral", bounds := Vector2(248, 54)) -> Button:
	var button := Button.new()
	button.name = id
	button.text = value
	button.position = at
	button.size = bounds
	STYLE.archive_button(button, kind)
	button.pressed.connect(action)
	panel.add_child(button)
	LAYOUT.bind(button, bounds, 32)
	return button

func _paper_style(fill: Color, border: Color) -> StyleBoxTexture:
	return STYLE.paper(fill, border)
