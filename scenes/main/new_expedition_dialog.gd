extends AcceptDialog
## A painted expedition note with explicit return and confirmation actions.
const LAYOUT = preload("res://scenes/ui/localized_layout.gd")
const TICKET = preload("res://scenes/main/expedition_ticket_layout.gd")
const STYLE = preload("res://scenes/main/profile_journal_style.gd")
const ACTION_SIZE := Vector2(180, 48)
var profile_name: Label
var content: Control
var return_button: Button
var new_game_button: Button

func _ready() -> void:
	borderless = true
	unresizable = true
	transparent_bg = true
	transparent = true
	min_size = TICKET.WINDOW_SIZE
	title = "新游戏"
	theme = STYLE.theme()
	theme.set_stylebox("panel", "AcceptDialog", TICKET.frame())
	theme.set_constant("buttons_separation", "AcceptDialog", 0)
	get_label().hide()
	get_ok_button().disabled = true
	get_ok_button().hide()
	TICKET.build(self)

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 14)
	content.add_child(actions)
	actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	actions.offset_top = -ACTION_SIZE.y
	return_button = _action_button("返回", false)
	new_game_button = _action_button("新游戏", true)
	actions.add_child(return_button)
	actions.add_child(new_game_button)
	return_button.pressed.connect(func():
		hide()
		canceled.emit()
	)
	new_game_button.pressed.connect(func():
		hide()
		confirmed.emit()
	)

func show_for_profile(display_name: String) -> void:
	profile_name.text = display_name
	popup_centered(min_size)
	# Do not let an Enter carried over from the menu confirm replacement.
	return_button.grab_focus()

func _action_button(caption: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = ACTION_SIZE
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	STYLE.archive_button(button, "primary" if primary else "neutral")
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_focus_color", Color("ffdfab") if primary else Color("78442e"))
	LAYOUT.bind(button, ACTION_SIZE, 32, 16)
	return button
