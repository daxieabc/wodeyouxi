extends Control
## A scene-local modal: closing it never commits the operation being previewed.
signal chosen(id: String)
var buttons: Dictionary = {}

func present(title: String, message: String, choices: Array, cancel_caption := "取消") -> void:
	TooltipHandler.popup.hide_popup()
	TooltipHandler.popup_2.hide_popup()
	TooltipHandler.hide_equipment()
	name = "DecisionPanel"
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = MapArt.paper_theme()
	z_index = 150
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("203633b8")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var paper := PanelContainer.new()
	paper.position = Vector2(310, 170)
	paper.size = Vector2(660, 380)
	var style := preload("res://scenes/arena/sidebar_style.gd").style(Color("f3efdf"), Color("6a8c80"), 10)
	style.set_content_margin_all(24)
	paper.add_theme_stylebox_override("panel", style)
	add_child(paper)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	paper.add_child(column)
	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 26)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(heading)
	var body := RichTextLabel.new()
	body.text = GameLocale.text(message)
	body.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.y = 212 if choices.is_empty() else 56
	body.add_theme_font_size_override("normal_font_size", 18)
	body.add_theme_color_override("default_color", Color("304d49"))
	column.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 154
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	scroll.visible = not choices.is_empty()
	var actions := GridContainer.new()
	actions.columns = 2 if choices.size() > 3 else 1
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("h_separation", 12)
	actions.add_theme_constant_override("v_separation", 10)
	scroll.add_child(actions)
	for choice: Dictionary in choices:
		var button := Button.new()
		button.text = choice.text
		button.custom_minimum_size.y = 44
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_choose.bind(str(choice.id)))
		actions.add_child(button)
		buttons[str(choice.id)] = button
	var cancel := Button.new()
	cancel.text = "关闭" if choices.is_empty() else cancel_caption
	cancel.custom_minimum_size.y = 40
	cancel.pressed.connect(_choose.bind("cancel"))
	column.add_child(cancel)
	buttons.cancel = cancel
	paper.grow_horizontal = Control.GROW_DIRECTION_BOTH
	paper.grow_vertical = Control.GROW_DIRECTION_BOTH
	preload("res://scenes/ui/screen_layout.gd").center_fixed_children(self)
	cancel.grab_focus()
	preload("res://scenes/ui/ui_motion.gd").reveal(paper)

func _choose(id: String) -> void:
	hide()
	chosen.emit(id)
	queue_free()

func _input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	var escape: bool = event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE
	if visible and (event.is_action_pressed("pause") or escape) and not event.is_echo():
		get_viewport().set_input_as_handled()
		_choose("cancel")
