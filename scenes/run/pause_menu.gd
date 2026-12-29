class_name PauseMenu
extends CanvasLayer

signal save_and_quit

const WOOD := preload("res://scenes/collection/observation_style.gd")
const TYPE := preload("res://scenes/ui/pixel_typography.gd")
const MOTION := preload("res://scenes/ui/ui_motion.gd")
const SAVE_INK := Color("486049")
const SAVE_ERROR_INK := Color("944837")

@onready var paper: PanelContainer = %Paper
@onready var status_label: Label = %SaveStatus
@onready var resume_hint: Label = %ResumeHint
@onready var back_to_game_button: Button = %BackToGameButton
@onready var settings_button: Button = %SettingsButton
@onready var save_and_quit_button: Button = %SaveAndQuitButton

var settings_screen: Control


func _ready() -> void:
	var paper_font := FontVariation.new()
	paper_font.base_font = preload(TYPE.PROPORTIONAL_FONT_PATH)
	%Title.add_theme_font_override("font", paper_font)
	%Title.add_theme_font_size_override("font_size", TYPE.PROPORTIONAL_DISPLAY_SIZE)
	status_label.add_theme_font_override("font", paper_font)
	status_label.add_theme_font_size_override("font_size", TYPE.PROPORTIONAL_BODY_SIZE)
	status_label.draw.connect(_draw_save_mark)

	back_to_game_button.pressed.connect(_unpause)
	settings_button.pressed.connect(_open_settings)
	save_and_quit_button.pressed.connect(func(): save_and_quit.emit())
	var actions: Array[Button] = [back_to_game_button, settings_button, save_and_quit_button]
	var selected_face := WOOD.surface("gold")
	for i in actions.size():
		var button := actions[i]
		WOOD.button(button)
		for state in ["hover", "pressed", "hover_pressed", "focus"]:
			button.add_theme_stylebox_override(state, selected_face)
		button.set_meta("pixel_ui", true)
		button.add_theme_font_override("font", paper_font)
		button.add_theme_font_size_override("font_size", TYPE.PROPORTIONAL_TITLE_SIZE)
		button.focus_next = button.get_path_to(actions[(i + 1) % actions.size()])
		button.focus_previous = button.get_path_to(actions[(i + actions.size() - 1) % actions.size()])


func _draw_save_mark() -> void:
	if status_label.text.is_empty() or status_label.get_line_count() != 1:
		return
	var font := status_label.get_theme_font("font")
	var font_size := status_label.get_theme_font_size("font_size")
	var text_width := font.get_string_size(GameLocale.text(status_label.text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2((status_label.size.x - text_width) * 0.5 - 19, status_label.size.y * 0.5).round()
	if at.x < 0:
		return
	var color := status_label.get_theme_color("font_color")
	if status_label.text.contains("失败"):
		status_label.draw_line(at + Vector2(1, -4), at + Vector2(9, 4), color, 2)
		status_label.draw_line(at + Vector2(1, 4), at + Vector2(9, -4), color, 2)
	else:
		status_label.draw_polyline(PackedVector2Array([at, at + Vector2(4, 4), at + Vector2(11, -4)]), color, 2)


func _unhandled_input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	if is_instance_valid(settings_screen): return
	for reference in get_tree().get_nodes_in_group("journey_handbook"):
		if reference.is_open: return
	if event.is_action_pressed("pause"):
		if visible:
			_unpause()
		else:
			_pause()
		get_viewport().set_input_as_handled()


func _open_settings() -> void:
	if is_instance_valid(settings_screen): return
	settings_screen = load("res://scenes/settings/settings.tscn").instantiate()
	settings_screen.embedded = true
	settings_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(settings_screen)
	settings_screen.closed.connect(func(): back_to_game_button.grab_focus(true))


func _pause() -> void:
	UISounds.play(&"confirm")
	TooltipHandler.popup.hide_popup()
	TooltipHandler.popup_2.hide_popup()
	TooltipHandler.hide_equipment()
	show()
	get_tree().paused = true
	MOTION.enter(paper, 0.0, Vector2.ZERO)
	back_to_game_button.grab_focus(true)


func _unpause() -> void:
	UISounds.play(&"back")
	hide()
	get_tree().paused = false


func set_save_status(message: String) -> void:
	status_label.text = message
	status_label.visible = not message.is_empty()
	var ink := SAVE_ERROR_INK if message.contains("失败") else SAVE_INK
	status_label.add_theme_color_override("font_color", ink)
	status_label.queue_redraw()
