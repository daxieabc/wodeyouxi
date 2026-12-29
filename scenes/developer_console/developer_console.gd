extends CanvasLayer
## Debug-only overlay. The shipping build also omits this autoload and its commands.

const COMMANDS := preload("res://custom_nodes/developer_commands.gd")
const FONT := preload("res://assets/font/game_font.tres")
const MAX_LOG_LINES := 200
const MAX_HISTORY := 50

var input_line: LineEdit
var output: RichTextLabel
var panel: PanelContainer
var blocker: Control
var _title: Label
var _hint: Label
var _open := false
var _paused_before := false
var _opened_scene: WeakRef
var _focus_before: WeakRef
var _log: Array[Dictionary] = []
var _history: Array[String] = []
var _history_index := 0
var _history_draft := ""
var _completion_candidates: Array[String] = []
var _completion_index := -1
var _completion_text := ""

func _ready() -> void:
	if not OS.is_debug_build():
		hide()
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 1000
	hide()
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	GameLocale.language_changed.connect(_refresh_language)
	_refresh_language()
	_layout()

func _process(_delta: float) -> void:
	if _open and (get_tree().current_scene != _scene_at_open() or not get_tree().paused):
		# A replacement scene owns its pause state. Never undo it from a stale overlay.
		_finish_close(false, false)

static func is_toggle_event(event: InputEvent) -> bool:
	if not OS.is_debug_build() or not event is InputEventKey:
		return false
	var key := event as InputEventKey
	return key.pressed and not key.echo and key.ctrl_pressed and key.shift_pressed \
		and not key.alt_pressed and not key.meta_pressed \
		and (key.keycode == KEY_F10 or key.physical_keycode == KEY_F10)

func _input(event: InputEvent) -> void:
	if is_toggle_event(event):
		get_viewport().set_input_as_handled()
		if _open:
			close_console()
		else:
			open_console()
	elif _open and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		# Let the platform cancel an active IME composition before dismissing its editor.
		if input_line.has_ime_text():
			return
		get_viewport().set_input_as_handled()
		close_console()

func _unhandled_input(_event: InputEvent) -> void:
	if _open:
		get_viewport().set_input_as_handled()

func is_open() -> bool:
	return _open

func open_console() -> void:
	if not OS.is_debug_build() or _open:
		return
	var tree := get_tree()
	_paused_before = tree.paused
	var scene := tree.current_scene
	_opened_scene = weakref(scene) if scene else null
	var focused := get_viewport().gui_get_focus_owner()
	_focus_before = weakref(focused) if focused else null
	if scene:
		scene.tree_exiting.connect(_on_scene_exiting, CONNECT_ONE_SHOT)
	_cancel_active_interactions()
	_open = true
	tree.paused = true
	show()
	_layout()
	_reset_navigation()
	input_line.grab_focus()
	input_line.edit()
	input_line.caret_column = input_line.text.length()
	if _log.is_empty():
		_append_log("输入 help 查看命令。属性修改自动保存至当前远征；add_coins 和 unlock_all 自动保存至当前档案。")

func close_console() -> void:
	if not _open:
		return
	var same_scene := get_tree().current_scene == _scene_at_open()
	_finish_close(same_scene, same_scene)

func submit_line(line: String) -> Dictionary:
	var command := line.strip_edges()
	if command.is_empty():
		return {"ok": true, "text": ""}
	if _history.is_empty() or _history.back() != command:
		_history.append(command)
		if _history.size() > MAX_HISTORY:
			_history.pop_front()
	input_line.clear()
	_reset_navigation()
	_append_log("> " + command, false)
	var scene := get_tree().current_scene
	var context: Node = scene if scene is Run else null
	var result: Dictionary = COMMANDS.execute(command, context)
	if result.get("profile_changed", false): Events.profile_changed.emit()
	match str(result.get("action", "")):
		"clear":
			_log.clear()
			_render_log()
		"close":
			close_console()
		_:
			var message := str(result.get("text", ""))
			if not message.is_empty():
				_append_log(message)
	if _open and not get_tree().paused:
		# Defeat and other official transitions may release pause themselves.
		_finish_close(false, false)
	return result

func _cancel_active_interactions() -> void:
	# Snapshot the group: cancellation removes members and may queue proxies for free.
	for target: Node in get_tree().get_nodes_in_group("dragging"):
		if not is_instance_valid(target):
			continue
		if target.is_in_group("equipment_drag") and target.has_method("cancel"):
			target.cancel()
		elif target is Unit or target is BenchItem:
			var drag := target.get_node_or_null("DragAndDrop") as DragAndDrop
			if drag and drag.dragging:
				drag._cancel_dragging()
	TooltipHandler.popup.hide_popup()
	TooltipHandler.popup_2.hide_popup()
	TooltipHandler.hide_equipment()

func _scene_at_open() -> Node:
	return _opened_scene.get_ref() as Node if _opened_scene else null

func _on_scene_exiting() -> void:
	if not _open:
		return
	var current := get_tree().current_scene
	# SceneTree clears current_scene before removing it during change_scene_to_file.
	# Release our pause here, before any new scene can establish its own pause.
	_finish_close(current == null or current == _scene_at_open(), false)

func _finish_close(restore_pause: bool, restore_focus: bool) -> void:
	_open = false
	hide()
	input_line.release_focus()
	var scene := _scene_at_open()
	if scene and scene.tree_exiting.is_connected(_on_scene_exiting):
		scene.tree_exiting.disconnect(_on_scene_exiting)
	_opened_scene = null
	if restore_pause:
		get_tree().paused = _paused_before
	var previous := _focus_before.get_ref() as Control if _focus_before else null
	_focus_before = null
	if restore_focus and is_instance_valid(previous) and previous.is_inside_tree() \
		and previous.is_visible_in_tree() and previous.focus_mode != Control.FOCUS_NONE:
		previous.grab_focus()

func _build_ui() -> void:
	blocker = Control.new()
	blocker.name = "ConsoleMouseBlocker"
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(blocker)
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			input_line.grab_focus()
			input_line.edit()
		blocker.accept_event())
	panel = PanelContainer.new()
	panel.name = "ConsolePanel"
	panel.theme = Theme.new()
	panel.theme.default_font = FONT
	panel.theme.default_font_size = 16
	panel.add_theme_stylebox_override("panel", _style(Color("eeeeda"), Color("6b9b8a"), 3, 14))
	blocker.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	column.add_child(header)
	_title = Label.new()
	_title.name = "ConsoleTitle"
	_title.add_theme_color_override("font_color", Color("294f49"))
	_title.add_theme_font_size_override("font_size", 20)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close_hint := Label.new()
	close_hint.text = "Esc / Ctrl+Shift+F10"
	close_hint.add_theme_color_override("font_color", Color("547567"))
	header.add_child(close_hint)
	output = RichTextLabel.new()
	output.name = "ConsoleOutput"
	output.bbcode_enabled = false
	output.selection_enabled = true
	output.context_menu_enabled = true
	output.scroll_following = true
	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	output.add_theme_color_override("default_color", Color("253c36"))
	output.add_theme_color_override("selection_color", Color("97c8b2"))
	output.add_theme_stylebox_override("normal", _style(Color("f9faed"), Color("b7cbbb"), 1, 8))
	output.add_theme_constant_override("line_separation", 3)
	output.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	column.add_child(output)
	input_line = LineEdit.new()
	input_line.name = "ConsoleInput"
	input_line.custom_minimum_size.y = 36
	input_line.max_length = 512
	input_line.keep_editing_on_text_submit = true
	input_line.add_theme_color_override("font_color", Color("203f35"))
	input_line.add_theme_color_override("font_placeholder_color", Color("748b78"))
	input_line.add_theme_color_override("caret_color", Color("23735d"))
	input_line.add_theme_color_override("selection_color", Color("98cbb4"))
	input_line.add_theme_stylebox_override("normal", _style(Color("ffffff"), Color("a4bdad"), 1, 8))
	input_line.add_theme_stylebox_override("focus", _style(Color("f7fff7"), Color("538f77"), 2, 8))
	input_line.text_submitted.connect(func(text: String): submit_line(text))
	input_line.gui_input.connect(_on_line_input)
	input_line.text_changed.connect(_on_text_changed)
	column.add_child(input_line)
	_hint = Label.new()
	_hint.name = "ConsoleHint"
	_hint.add_theme_color_override("font_color", Color("537162"))
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_hint)

func _style(fill: Color, border: Color, width: int, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding
	box.content_margin_bottom = padding
	return box

func _layout() -> void:
	if not is_instance_valid(panel):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	panel.position = Vector2(12, 12)
	panel.size = Vector2(maxf(280, viewport_size.x - 24), minf(400, viewport_size.y * 0.5))

func _on_line_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or input_line.has_ime_text():
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	match event.keycode:
		KEY_UP:
			_browse_history(-1)
		KEY_DOWN:
			_browse_history(1)
		KEY_TAB:
			_complete(-1 if event.shift_pressed else 1)
		_:
			return
	input_line.accept_event()

func _on_text_changed(_text: String) -> void:
	_completion_candidates.clear()
	_completion_index = -1
	_completion_text = ""
	_show_default_hint()

func _reset_navigation() -> void:
	_history_index = _history.size()
	_history_draft = ""
	_on_text_changed("")

func _browse_history(direction: int) -> void:
	if _history.is_empty():
		return
	if _history_index == _history.size():
		_history_draft = input_line.text
	_history_index = clampi(_history_index + direction, 0, _history.size())
	input_line.text = _history_draft if _history_index == _history.size() else _history[_history_index]
	input_line.caret_column = input_line.text.length()
	_on_text_changed(input_line.text)

func _complete(direction: int) -> void:
	if _completion_candidates.is_empty() or input_line.text != _completion_text:
		_completion_candidates = COMMANDS.suggestions(input_line.text)
		_completion_index = -1 if direction > 0 else 0
	if _completion_candidates.is_empty():
		_hint.text = GameLocale.text("没有匹配的命令；输入 help 查看帮助。")
		return
	_completion_index = wrapi(_completion_index + direction, 0, _completion_candidates.size())
	_completion_text = _completion_candidates[_completion_index]
	input_line.text = _completion_text
	input_line.caret_column = input_line.text.length()
	_hint.text = GameLocale.text("建议：") + "  ·  ".join(_completion_candidates)

func _append_log(message: String, translate := true) -> void:
	for line: String in message.split("\n"):
		_log.append({"text": line, "translate": translate})
	while _log.size() > MAX_LOG_LINES:
		_log.pop_front()
	_render_log()

func _render_log() -> void:
	var lines := PackedStringArray()
	for entry: Dictionary in _log:
		lines.append(GameLocale.text(entry.text) if entry.translate else str(entry.text))
	output.text = "\n".join(lines)

func _show_default_hint() -> void:
	_hint.text = GameLocale.text("Enter 执行  ·  ↑↓ 历史  ·  Tab 补全  ·  help 帮助")

func _refresh_language(_language := "") -> void:
	_title.text = GameLocale.text("开发者控制台")
	input_line.placeholder_text = GameLocale.text("输入命令，例如：get gold")
	_show_default_hint()
	_render_log()
