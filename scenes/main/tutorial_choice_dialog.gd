extends AcceptDialog
## Explicit opt-in: opening, dismissing or pressing Enter never accepts a choice.
signal choice_selected(enabled: bool)

const STYLE = preload("res://scenes/main/profile_journal_style.gd")
const LAYOUT = preload("res://scenes/ui/localized_layout.gd")

var enable_button: Button
var skip_button: Button
var error_label: Label
var heading: Label


func _ready() -> void:
	borderless = true
	unresizable = true
	transparent_bg = true
	transparent = true
	min_size = Vector2i(680, 308)
	title = "新的旅程"
	dialog_hide_on_ok = false
	theme = STYLE.theme()
	var frame := STYLE.paper(Color("f1eddb"), STYLE.EDGE).duplicate() as StyleBoxTexture
	frame.content_margin_left = 32
	frame.content_margin_right = 32
	frame.content_margin_top = 28
	frame.content_margin_bottom = 28
	theme.set_stylebox("panel", "AcceptDialog", frame)
	get_label().hide()
	# The native confirmation action must never choose for the player. The two
	# buttons below emit their own signal and leave the dialog open while saving.
	get_ok_button().disabled = true
	get_ok_button().hide()
	_build_content()


func show_choice() -> void:
	error_label.hide()
	popup_centered(min_size)
	# Focus an inert heading first so Enter held from Start cannot choose an
	# option. Tab still moves to the explicit actions for keyboard navigation.
	heading.grab_focus()


func show_save_error() -> void:
	error_label.show()


func _build_content() -> void:
	var content := VBoxContainer.new()
	content.name = "TutorialChoiceContent"
	content.custom_minimum_size = Vector2(616, 252)
	content.add_theme_constant_override("separation", 16)
	add_child(content)
	heading = _label("参加新手教学吗？", 30, 56)
	heading.name = "Heading"
	heading.focus_mode = Control.FOCUS_ALL
	content.add_child(heading)
	var description := _label("通过3层教学熟悉招募、布阵和战斗。", 20, 62)
	description.name = "Description"
	description.add_theme_color_override("font_color", STYLE.MUTED)
	content.add_child(description)
	var actions := HBoxContainer.new()
	actions.name = "Choices"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 20)
	content.add_child(actions)
	enable_button = _button("开始教学", "EnableGuide", "primary")
	skip_button = _button("跳过教学", "SkipGuide", "neutral")
	actions.add_child(enable_button)
	actions.add_child(skip_button)
	enable_button.pressed.connect(func(): choice_selected.emit(true))
	skip_button.pressed.connect(func(): choice_selected.emit(false))
	error_label = _label("选择未能保存，请重试。", 18, 30)
	error_label.name = "SaveError"
	error_label.add_theme_color_override("font_color", Color("9c5148"))
	error_label.hide()
	content.add_child(error_label)


func _label(text: String, font_size: int, height: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(616, height)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", STYLE.PIXELS.font_at(font_size))
	label.add_theme_font_size_override("font_size", font_size)
	LAYOUT.bind(label, Vector2(616, height), font_size, 16)
	return label


func _button(text: String, node_name: String, kind: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(270, 56)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	STYLE.button(button, kind)
	LAYOUT.bind(button, Vector2(270, 56), 20, 16)
	return button
