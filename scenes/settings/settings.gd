extends Control

signal closed
var embedded := false
var leave_prompt: Control
var _exit_after_save := false

const STYLE = preload("res://scenes/settings/settings_style.gd")
const TEXT_FIT = preload("res://scenes/ui/localized_layout.gd")
const TAB_NAMES := ["声音", "画面", "操作"]
const HEADING_SIZE := Vector2(364, 72)
var draft: Dictionary
var saved: Dictionary
var controls: Dictionary = {}
var navigation: Array[Button] = []
var body: VBoxContainer
var status_label: Label
var save_button: Button
var reset_button: Button
var back_button: Button
var confirmation: ColorRect
var confirmation_label: Label
var keep_button: Button
var revert_button: Button
var confirmation_seconds := 0.0
var _before_display: Dictionary
var _tab := 0
var _capturing := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = STYLE.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	saved = GameSettings.values.duplicate(true)
	draft = saved.duplicate(true)
	_build_interface()
	resized.connect(_fit_layout)
	_fit_layout()
	_show_tab(0)

func _fit_layout() -> void:
	# Layout is measured in whole UI pixels; fonts and controls are never scaled.
	if not is_instance_valid(status_label): return
	var width := minf(1020.0, size.x - 48.0)
	var height := minf(632.0, size.y - 36.0)
	var origin := ((size - Vector2(width, height)) * 0.5).floor()
	var footer_y := origin.y + height - 76.0
	var reading_width := minf(width, 768.0) if _tab == 1 else width
	if _tab == 2 and GameLocale.uses_wide_layout():
		reading_width = minf(1120.0, size.x - 48.0)
	var reading_left := floorf((size.x - reading_width) * 0.5)
	var scroll := get_node("SettingsScroll") as Control
	scroll.position = Vector2(reading_left, origin.y + 145.0)
	var reading_height := footer_y - 31.0 - scroll.position.y
	scroll.size = Vector2(reading_width, reading_height)
	var paper := get_node("SettingsPaper") as Control
	paper.position = scroll.position
	paper.size = scroll.size
	var title := get_node("SettingsTitle") as Control
	title.position = Vector2(floorf((size.x - HEADING_SIZE.x) * 0.5), origin.y)
	var nav := get_node("SettingsNavigation") as Control
	nav.position = origin + Vector2(94, 84)
	nav.size = Vector2(width - 188, 46)
	var rail := get_node("SettingsTabRail") as Control
	rail.position = nav.position - Vector2(25, 7)
	rail.size = nav.size + Vector2(50, 14)
	status_label.position = Vector2(origin.x, footer_y - 28.0)
	status_label.size = Vector2(width, 24)
	var actions := get_node("SettingsActions") as Control
	actions.position = Vector2(origin.x + 74.0, footer_y)
	actions.size = Vector2(width - 148.0, 52)
	var dialog := confirmation.get_child(0) as Control
	dialog.position = ((size - dialog.size) * 0.5).floor()

func _build_interface() -> void:
	add_child(preload("res://scenes/ui/outdoor_backdrop.gd").new(true))
	var paper := Panel.new()
	paper.name = "SettingsPaper"
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_theme_stylebox_override("panel", STYLE.sheet())
	add_child(paper)
	var title := _label_at("游戏设置", Vector2.ZERO, HEADING_SIZE, 48)
	title.name = "SettingsTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_stylebox_override("normal", STYLE.sheet(Vector2(14, 6)))
	TEXT_FIT.bind(title, HEADING_SIZE, 48, 16)
	var rail := Panel.new()
	rail.name = "SettingsTabRail"
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_theme_stylebox_override("panel", STYLE.CAMP.surface("neutral", Color("bead90")))
	add_child(rail)
	var nav := HBoxContainer.new()
	nav.name = "SettingsNavigation"
	nav.add_theme_constant_override("separation", 8)
	add_child(nav)
	for index in TAB_NAMES.size():
		var button := Button.new()
		button.name = ["AudioTab", "DisplayTab", "ControlsTab"][index]
		button.text = TAB_NAMES[index]
		button.custom_minimum_size.y = 46
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		STYLE.tab(button)
		button.pressed.connect(_show_tab.bind(index))
		nav.add_child(button)
		navigation.append(button)
	var scroll := ScrollContainer.new()
	scroll.name = "SettingsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override("margin_right", 4)
	inset.add_theme_constant_override("margin_left", 4)
	scroll.add_child(inset)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 8)
	inset.add_child(body)
	status_label = _label_at("", Vector2.ZERO, Vector2(800, 24), 16, STYLE.CAMP.LIGHT_INK)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	STYLE.help_text(status_label)
	var actions := HBoxContainer.new()
	actions.name = "SettingsActions"
	actions.add_theme_constant_override("separation", 20)
	add_child(actions)
	reset_button = _action(actions, "恢复默认", _reset_defaults)
	save_button = _action(actions, "保存设置", _save)
	back_button = _action(actions, "返回暂停菜单" if embedded else "返回主菜单", _back)
	for action in [reset_button, save_button, back_button]:
		STYLE.wood_button(action)
		TEXT_FIT.bind(action, Vector2(228, 52), 32, 16)
	save_button.add_theme_stylebox_override("hover", STYLE.CAMP.surface("gold"))
	save_button.add_theme_stylebox_override("pressed", save_button.get_theme_stylebox("normal"))
	_build_confirmation()

func _show_tab(index: int) -> void:
	if not _capturing.is_empty():
		status_label.text = "有未保存的修改" if draft != saved else ""
	_capturing = ""
	_tab = index
	_prepare_page(index != 0)
	for i in navigation.size():
		navigation[i].button_pressed = i == index
	match index:
		0:
			_build_audio_page()
		1:
			_option("window_mode", "窗口模式", ["窗口", "无边框全屏", "独占全屏"], [0, 1, 2])
			var sizes := GameSettings.supported_window_sizes()
			if draft.window_size not in sizes:
				sizes.append(draft.window_size)
			var labels: Array[String] = []
			for size: Vector2i in sizes:
				labels.append("%d × %d" % [size.x, size.y])
			_option("window_size", "窗口分辨率", labels, sizes)
			_sync_resolution_choice()
			_toggle("vsync", "垂直同步")
			_option("max_fps", "帧率上限", ["30 FPS", "60 FPS", "120 FPS", "144 FPS", "240 FPS", "不限制"], GameSettings.FRAME_LIMITS)
			var languages: Array[String] = []
			for code: String in GameLocale.LANGUAGES:
				languages.append(GameLocale.language_name(code))
			_option("language", "显示语言", languages, GameLocale.LANGUAGES)
		2:
			_fast_mode_toggle()
			_slider("map_scroll_speed", "地图滚动速度", 0.5, 2.0, 0.1, "x")
			_toggle("reduce_motion", "减少界面动态")
			var bindings := GridContainer.new()
			bindings.columns = 2
			bindings.add_theme_constant_override("h_separation", 60)
			bindings.add_theme_constant_override("v_separation", 4)
			body.add_child(bindings)
			for i in GameSettings.BINDING_ACTIONS.size():
				_binding(GameSettings.BINDING_ACTIONS[i] + "_key", GameSettings.BINDING_TITLES[i], bindings)
	_fit_layout()
	# Keep slider and dropdown hit areas fixed while the new page fades in.
	preload("res://scenes/ui/ui_motion.gd").enter(get_node("SettingsScroll"), 0.0, Vector2.ZERO)

func _prepare_page(use_sheet: bool) -> void:
	get_node("SettingsScroll").scroll_vertical = 0
	body.add_theme_constant_override("separation", 4 if _tab == 2 else 8)
	controls.clear()
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	get_node("SettingsPaper").visible = use_sheet
	var inset := body.get_parent() as MarginContainer
	inset.add_theme_constant_override("margin_left", 30 if use_sheet else 0)
	inset.add_theme_constant_override("margin_right", 30 if use_sheet else 0)
	var vertical_margin := 14 if _tab == 2 else 20 if use_sheet else 0
	inset.add_theme_constant_override("margin_top", vertical_margin)
	inset.add_theme_constant_override("margin_bottom", vertical_margin)

func _build_audio_page() -> void:
	var cards := HBoxContainer.new()
	cards.name = "AudioCards"
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 14)
	body.add_child(cards)
	var left := _audio_card(cards)
	var right := _audio_card(cards)
	_slider("master_volume", "总音量", 0, 100, 1, "%", left)
	_slider("music_volume", "背景音乐", 0, 100, 1, "%", left)
	_slider("sfx_volume", "游戏音效", 0, 100, 1, "%", left)
	_slider("combat_volume", "战斗音效", 0, 100, 1, "%", right)
	_slider("interface_volume", "界面与动物声音", 0, 100, 1, "%", right)
	_slider("ambience_volume", "环境声音", 0, 100, 1, "%", right)

func _audio_card(parent: HBoxContainer) -> VBoxContainer:
	var paper := PanelContainer.new()
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override("panel", STYLE.sheet(Vector2(32, 22)))
	parent.add_child(paper)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	paper.add_child(column)
	return column

func _row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 40
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 16)
	body.add_child(row)
	var label := _label(row, title, 32)
	var label_width := 272 if _tab == 2 else 240
	label.custom_minimum_size.x = label_width
	label.clip_text = true
	TEXT_FIT.bind(label, Vector2(label_width, 40), 32, 16)
	return row

func _slider(key: String, title: String, minimum: float, maximum: float, step: float, suffix: String, column: VBoxContainer = null) -> void:
	var row: HBoxContainer
	var track_parent: Container
	if column:
		var setting := VBoxContainer.new()
		setting.custom_minimum_size.y = 70
		setting.size_flags_vertical = Control.SIZE_EXPAND_FILL
		setting.alignment = BoxContainer.ALIGNMENT_CENTER
		setting.add_theme_constant_override("separation", 3)
		column.add_child(setting)
		row = HBoxContainer.new()
		setting.add_child(row)
		var caption := _label(row, title, 32)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TEXT_FIT.bind(caption, Vector2(350, 40), 32, 16)
		track_parent = setting
	else:
		row = _row(title)
		track_parent = row
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = float(draft[key])
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(240, 28)
	slider.tick_count = 11 if suffix == "%" else 0
	slider.ticks_on_borders = true
	STYLE.slider(slider)
	track_parent.add_child(slider)
	var value := _label(row, _format_value(slider.value, suffix), 24)
	value.custom_minimum_size.x = 64
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slider.value_changed.connect(func(number: float):
		draft[key] = int(number) if suffix == "%" else number
		value.text = _format_value(number, suffix)
		_changed()
	)
	controls[key] = slider

func _format_value(number: float, suffix: String) -> String:
	return "%d%%" % roundi(number) if suffix == "%" else "%.1fx" % number

func _toggle(key: String, title: String) -> void:
	var button := _make_toggle(key, title, bool(draft[key]))
	button.toggled.connect(func(enabled: bool):
		draft[key] = enabled
		_changed()
	)

func _fast_mode_toggle() -> void:
	var button := _make_toggle("fast_mode", "快速模式", draft.battle_speed > 1.0)
	var hint := _label(button.get_parent(), "战斗速度 ×1.5", 24, STYLE.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.custom_minimum_size.x = 554
	TEXT_FIT.bind(hint, Vector2(554, 40), 32, 16)
	button.get_parent().move_child(hint, button.get_index())
	if draft.battle_speed == 2.0:
		hint.text = "调试速度 ×2"
	if GameSettings.battle_speed_locked:
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_ARROW
		hint.text = "战斗中无法调整"
		return
	button.toggled.connect(func(enabled: bool):
		draft.battle_speed = GameSettings.QUICK_BATTLE_SPEED if enabled else 1.0
		hint.text = "战斗速度 ×1.5"
		_changed()
	)

func _make_toggle(key: String, title: String, enabled: bool) -> CheckButton:
	var row := _row(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var button := CheckButton.new()
	button.button_pressed = enabled
	button.accessibility_name = title
	button.custom_minimum_size = Vector2(64, 32)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	STYLE.toggle(button)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.add_child(button)
	controls[key] = button
	return button

func _option(key: String, title: String, labels: Array, values: Array) -> void:
	var row := _row(title)
	var option := OptionButton.new()
	STYLE.CAMP.dropdown(option)
	STYLE.TYPE.apply(option, 24)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.custom_minimum_size.y = 38
	option.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	option.fit_to_longest_item = false
	if key == "language":
		# Both the selected value and the list always use each language's own name.
		option.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		option.get_popup().auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for label: String in labels:
		option.add_item(label)
		option.set_item_metadata(option.item_count-1,values[option.item_count-1])
	option.select(maxi(0, values.find(draft[key])))
	row.add_child(option)
	# Leave space for the dropdown arrow on the 768px display sheet.
	TEXT_FIT.bind(option, Vector2(420, 46), 32, 16)
	option.item_selected.connect(func(index: int):
		draft[key] = option.get_item_metadata(index)
		if key == "language":
			GameLocale.set_language(draft.language)
		if key == "window_mode":
			_sync_resolution_choice()
		_changed()
	)
	controls[key] = option

func _sync_resolution_choice() -> void:
	var option: OptionButton = controls.window_size
	var title := option.get_parent().get_child(0) as Label
	option.clear()
	option.disabled = draft.window_mode != 0
	if option.disabled:
		var native_size := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
		if DisplayServer.get_name() == "headless": native_size = get_window().size
		title.text = "全屏分辨率"
		option.add_item("%d × %d · 屏幕原生" % [native_size.x,native_size.y])
		option.select(0)
	else:
		title.text = "窗口分辨率"
		var sizes := GameSettings.supported_window_sizes()
		if draft.window_size not in sizes: sizes.append(draft.window_size)
		for dimensions: Vector2i in sizes:
			option.add_item("%d × %d" % [dimensions.x,dimensions.y])
			option.set_item_metadata(option.item_count-1,dimensions)
		option.select(maxi(0,sizes.find(draft.window_size)))

func _binding(key: String, title: String, parent: GridContainer) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 44
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := _label(row, title, 32)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The right column contains the longer sell/unequip actions. Keep enough
	# room for their 32px captions and a full keyboard button in both columns.
	var caption_width := 360 if GameLocale.uses_wide_layout() else 288
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.clip_text = true
	label.custom_minimum_size.x = caption_width
	TEXT_FIT.bind(label, Vector2(caption_width, 44), 32, 16)
	var button := Button.new()
	STYLE.TYPE.apply(button, 32)
	button.text = OS.get_keycode_string(int(draft[key]))
	button.custom_minimum_size.x = 124 if GameLocale.uses_wide_layout() else 132
	button.pressed.connect(func():
		if _capturing == key:
			_capturing = ""
			button.text = OS.get_keycode_string(int(draft[key]))
			status_label.text = "有未保存的修改" if draft != saved else ""
		else:
			for action: String in GameSettings.BINDING_ACTIONS:
				controls[action + "_key"].text = OS.get_keycode_string(int(draft[action + "_key"]))
			_capturing = key
			button.text = "取消"
			status_label.text = "等待新按键…"
	)
	row.add_child(button)
	controls[key] = button

func _input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if not _capturing.is_empty():
		get_viewport().set_input_as_handled()
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed or not GameSettings.valid_binding(key):
			status_label.text = "请使用单个字母、数字、功能键、空格、Tab或Esc。"
			return
		for action: String in GameSettings.BINDING_ACTIONS:
			var other := action + "_key"
			if other != _capturing and key == int(draft[other]):
				status_label.text = "按键已占用，请换一个。"
				return
		draft[_capturing] = key
		controls[_capturing].text = OS.get_keycode_string(key)
		_capturing = ""
		_changed()
	elif event.keycode == KEY_ESCAPE or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if confirmation.visible:
			_revert_display()
		else:
			_back()

func _changed() -> void:
	GameSettings.preview_audio(draft)
	status_label.text = "有未保存的修改" if draft != saved else ""

func _reset_defaults() -> void:
	draft = GameSettings.sanitize(GameSettings.defaults())
	GameLocale.set_language(draft.language)
	GameSettings.preview_audio(draft)
	_show_tab(_tab)
	status_label.text = "已恢复默认值，尚未保存"

func _save() -> void:
	_capturing = ""
	draft = GameSettings.sanitize(draft)
	_before_display = saved.duplicate(true)
	var display_changed := GameSettings.display_changed(saved, draft)
	GameSettings.apply_values(draft, display_changed)
	draft = GameSettings.values.duplicate(true)
	if display_changed:
		confirmation_seconds = 15.0
		confirmation.visible = true
		_update_confirmation_text()
		keep_button.grab_focus()
	else:
		_commit()

func _commit() -> void:
	var error := GameSettings.save_values(draft)
	confirmation.hide()
	confirmation_seconds = 0.0
	if error == OK:
		UISounds.play(&"save")
		saved = GameSettings.values.duplicate(true)
		draft = saved.duplicate(true)
		status_label.text = "设置已保存。"
		if _exit_after_save: _close_settings()
	else:
		_exit_after_save = false
		GameSettings.apply_values(saved, true)
		draft = saved.duplicate(true)
		_show_tab(_tab)
		UISounds.play(&"error")
		status_label.text = "保存失败，已恢复之前的设置。"

func _back() -> void:
	if confirmation.visible:
		_revert_display()
		return
	if is_instance_valid(leave_prompt): return
	if draft != saved:
		leave_prompt = preload("res://scenes/ui/decision_panel.gd").new()
		add_child(leave_prompt)
		leave_prompt.present("保存设置后离开？", "有未保存的修改", [
			{"id":"save", "text":"保存并返回"}, {"id":"discard", "text":"放弃修改并返回"}], "继续调整")
		STYLE.restyle_dialog(leave_prompt)
		leave_prompt.chosen.connect(func(choice: String):
			if choice == "save":
				_exit_after_save = true
				_save()
			elif choice == "discard": _close_settings())
		return
	_close_settings()

func _close_settings() -> void:
	UISounds.play(&"back")
	GameSettings.preview_audio(saved)
	GameLocale.set_language(saved.language)
	if embedded:
		closed.emit()
		queue_free()
	else:
		get_tree().change_scene_to_file("res://scenes/main/main.tscn")

func _build_confirmation() -> void:
	confirmation = ColorRect.new()
	confirmation.color = Color(0.10, 0.18, 0.15, 0.6)
	add_child(confirmation)
	confirmation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.position = Vector2(344, 240)
	panel.size = Vector2(592, 248)
	panel.add_theme_stylebox_override("panel", STYLE.sheet(Vector2(26, 24)))
	confirmation.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	panel.add_child(column)
	var heading := _label(column, "保留新的显示设置？", 30)
	TEXT_FIT.bind(heading, Vector2(540, 44), 32, 16)
	confirmation_label = _label(column, "", 20)
	confirmation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirmation_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	keep_button = _action(row, "保留设置", _commit)
	revert_button = _action(row, "恢复之前", _revert_display)
	STYLE.wood_button(keep_button, true)
	STYLE.wood_button(revert_button)
	for button in [keep_button, revert_button]:
		TEXT_FIT.bind(button, Vector2(264, 44), 32, 16)
	confirmation.hide()

func _process(delta: float) -> void:
	if not confirmation or not confirmation.visible:
		return
	# Embedded settings may open while combat is at 2× speed; this is real time.
	confirmation_seconds -= delta / maxf(Engine.time_scale, 0.01)
	_update_confirmation_text()
	if confirmation_seconds <= 0.0:
		_revert_display()

func _update_confirmation_text() -> void:
	confirmation_label.text = "%d秒内未确认将自动恢复原设置。" % ceili(confirmation_seconds)

func _revert_display() -> void:
	_exit_after_save = false
	confirmation.hide()
	confirmation_seconds = 0.0
	GameSettings.apply_values(_before_display, true)
	draft = GameSettings.values.duplicate(true)
	_show_tab(_tab)
	status_label.text = "已恢复之前的显示设置。"

func _exit_tree() -> void:
	if is_instance_valid(GameSettings):
		if confirmation and confirmation.visible:
			GameSettings.apply_values(_before_display, true)
		GameSettings.preview_audio(saved)
		GameLocale.set_language(saved.language)

func _action(parent: Node, title: String, callback: Callable) -> Button:
	var button := Button.new()
	STYLE.TYPE.apply(button)
	button.text = title
	button.custom_minimum_size.y = 44
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _label(parent: Node, text: String, font_size := 16, color := STYLE.INK) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	STYLE.TYPE.apply(label, font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _label_at(text: String, at: Vector2, dimensions: Vector2, font_size: int, color := STYLE.INK) -> Label:
	var label := _label(self, text, font_size, color)
	label.position = at
	label.size = dimensions
	return label
